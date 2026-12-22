#!/usr/bin/env python3
"""Generate Data/Areas.lua, where to walk to discover every area of every zone map, and Data/Walks.lua, how far those
places are from each other on foot.

    WOW="/path/to/World of Warcraft" python3 tools/gen_areas.py

Reads the build installed under $WOW (or --build), its terrain from wago.tools (cached in tools/.cache) and walkable
ground from a Shortest Path Forever checkout ($SHORTEST_PATH, else ../shortest-path-forever). Then runs
tools/check_areas.py's check. Fix a bad stop in Data/Corrections.lua, never in the generated file, and run this again
for the walking distances from it.
"""

import argparse
import math
import os
from collections import deque

from check_areas import measured_walks, shipped, verify
from client import CHUNK, GROUND, LAYERED, ROOT, heights, installed_build, lua, reachable, walking_build, zones

AREAS = ROOT / "Data" / "Areas.lua"
WALKS = ROOT / "Data" / "Walks.lua"
STOPS = 4  # the main stop and its backups
SPARE = 4  # more spots to try at first, for those no walk reaches
APART = 60  # yards between an area's stops
CLEARANCE = 2  # cells of the area's own walkable ground wanted on every side of a stop
DETOUR = 20  # yards farther from the middle a stop may be for each of those cells


def levels():
    return {int(zone_id): int(level) for zone_id, level in map(str.split, lua("levels.lua"))}


def middle(chunks):
    """The centre of the largest connected piece of an area's terrain."""
    left, largest = set(chunks), []
    while left:
        start = min(left)
        left.remove(start)
        piece, queue = [], deque([start])
        while queue:
            i, j = queue.popleft()
            piece.append((i, j))
            for near in ((i + di, j + dj) for di in (-1, 0, 1) for dj in (-1, 0, 1)):
                if near in left:
                    left.remove(near)
                    queue.append(near)
        largest = max(largest, piece, key=len)
    return tuple((sum(axis) / len(largest) + 0.5) * CHUNK for axis in zip(*largest, strict=True))


def candidates(zone, chunks, limit):
    """An area's possible stops on its zone's map: walkable ground on its own terrain, the nearest to its middle first.

    Clear ground around a spot is worth a short detour, so that a stop is not on a ledge or the area's edge. A spot with
    another surface above or below it is never used: the client may name the building or cave there instead.
    """
    chunks = [chunk for chunk in chunks if zone.shows((chunk[0] + 0.5) * CHUNK, (chunk[1] + 0.5) * CHUNK)]
    if not chunks:
        return []
    ground = zone.ground
    own = {}
    for i, j in chunks:
        first, last = ground.cell(i * CHUNK, j * CHUNK), ground.cell((i + 1) * CHUNK, (j + 1) * CHUNK)
        for cell in ((a, b) for a in range(first[0], last[0] + 1) for b in range(first[1], last[1] + 1)):
            x, y = ground.centre(*cell)
            if ground.at(*cell) in (GROUND, LAYERED) and (x // CHUNK, y // CHUNK) == (i, j):
                own[cell] = ground.at(*cell)

    def clearance(cell):
        for ring in range(1, CLEARANCE + 1):
            around = range(-ring, ring + 1)
            if any((cell[0] + di, cell[1] + dj) not in own for di in around for dj in around):
                return ring - 1
        return CLEARANCE

    centre, areas = middle(chunks), {zone.area_id((i + 0.5) * CHUNK, (j + 0.5) * CHUNK) for i, j in chunks}
    spots = []
    for cell, value in own.items():
        # Judge the spot the data file will hold: rounding can carry one across the area's border.
        stop = tuple(round(share, 4) for share in zone.on_map(*ground.centre(*cell)))
        spot = zone.in_world(*stop)
        if value == GROUND and zone.shows(*spot) and ground.cell(*spot) == cell and zone.area_id(*spot) in areas:
            spots.append((math.dist(spot, centre) - DETOUR * clearance(cell), cell, spot, stop))
    chosen = []
    for *_, spot, stop in sorted(spots):
        if len(chosen) == limit:
            break
        if all(math.dist(spot, other) >= APART for other, _ in chosen):
            chosen.append((spot, stop))
    return [stop for _, stop in chosen]


def place(client_zones):
    """{(uiMapID, overlay): the area's stops}, main stop first, all of them within reach on foot."""
    chunks = {}
    for zone_id, zone in client_zones.items():
        for chunk, area_id in zone.chunks.items():
            chunks.setdefault((zone_id, area_id), []).append(chunk)
    stops = {}
    # Most areas have enough spots within reach near their middle; only the others get every spot tried.
    for limit in (STOPS + SPARE, math.inf):
        spots, points = {}, {}
        for zone_id, zone in client_zones.items():
            for key, area in zone.areas.items():
                if len(stops.get((zone_id, key), ())) < STOPS:
                    own = [chunk for area_id in area.ids for chunk in chunks.get((zone_id, area_id), [])]
                    spots[zone_id, key] = candidates(zone, own, limit)
                    points.setdefault(zone.map, []).extend(zone.in_world(*stop) for stop in spots[zone_id, key])
        answers = {map_id: iter(found) for map_id, found in reachable(points).items()}
        for (zone_id, key), found in spots.items():
            answer = answers[client_zones[zone_id].map]
            stops[zone_id, key] = [stop for stop, ok in zip(found, answer) if ok][:STOPS]
    return stops


def with_heights(client_zones, stops):
    """The same stops with the height of the ground at each."""
    points = {}
    for (zone_id, _), spots in stops.items():
        zone = client_zones[zone_id]
        points.setdefault(zone.map, []).extend(zone.in_world(*spot) for spot in spots)
    answers = {map_id: iter(found) for map_id, found in heights(points).items()}
    return {
        (zone_id, key): [(*spot, float(next(answers[client_zones[zone_id].map]))) for spot in spots]
        for (zone_id, key), spots in stops.items()
    }


def render(client_zones, build):
    stops = with_heights(client_zones, place(client_zones))
    known = levels()
    lines = [
        "-- Generated by tools/gen_areas.py; do not edit. Hand corrections go in Data/Corrections.lua.",
        f"-- Client build {build}, checked against Shortest Path Forever's walking maps of {walking_build()}.",
        "-- ns.Zones[uiMapID].areas is keyed by map overlay, \"offsetX:offsetY:width:height\".",
        "-- size: the map's width and height in yards.",
        "-- level: the zone's minimum level, absent where none is known. faction: who owns the zone or the capital.",
        "-- ids: AreaTable IDs, for the name. stops: the main stop first, then backups, as { x, y } on the",
        "-- zone's map and the height of the ground there in yards.",
        "local _, ns = ...",
        "",
        f'ns.AreaBuild = "{build}"',
        "",
        "-- stylua: ignore",
        "ns.Zones = {",
    ]
    for zone_id, zone in sorted(client_zones.items()):
        lines.append(f"\t[{zone_id}] = {{ -- {zone.name}")
        min_x, min_y, max_x, max_y = zone.box
        lines.append(f"\t\tsize = {{ {max_y - min_y:.1f}, {max_x - min_x:.1f} }},")
        level = known.get(zone_id, zone.level)
        if level:
            lines.append(f"\t\tlevel = {level},")
        if zone.faction:
            lines.append(f'\t\tfaction = "{zone.faction}",')
        lines.append("\t\tareas = {")
        for key, area in sorted(zone.areas.items(), key=lambda item: item[1].ids):
            spots = ", ".join("{{ {:.4f}, {:.4f}, {:.1f} }}".format(*stop) for stop in stops[zone_id, key])
            faction = f' faction = "{area.faction}",' if area.faction else ""
            ids = ", ".join(map(str, area.ids))
            stops_text = f"{{ {spots} }}" if spots else "{}"
            lines.append(f'\t\t\t["{key}"] = {{ ids = {{ {ids} }},{faction} stops = {stops_text} }}, -- {area.name}')
        lines += ["\t\t},", "\t},"]
    return "\n".join([*lines, "}", ""])


def render_walks(client_zones, measured):
    lines = [
        "-- Generated by tools/gen_areas.py; do not edit.",
        f"-- Yards on foot between main stops, by Shortest Path Forever's walking maps of {walking_build()}.",
        "-- ns.Walks[uiMapID][n][m] is the walk from areas[n] to areas[m], false where there is none.",
        "local _, ns = ...",
        "",
        "-- stylua: ignore",
        "ns.Walks = {",
    ]
    for zone_id, pairs in sorted(measured.items()):
        keys = sorted({start for start, _ in pairs})
        if not keys:
            continue
        lines.append(f"\t[{zone_id}] = {{ -- {client_zones[zone_id].name}")
        lines.append("\t\tareas = { " + ", ".join(f'"{key}"' for key in keys) + " },")
        for start in keys:
            row = (0 if start == end else pairs[start, end] for end in keys)
            lines.append("\t\t{ " + ", ".join("false" if yards is None else str(yards) for yards in row) + " },")
        lines.append("\t},")
    return "\n".join([*lines, "}", ""])


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--build", help="a client build to use instead of the one installed under $WOW")
    args = parser.parse_args()
    if not args.build and "WOW" not in os.environ:
        parser.error("set WOW to the folder holding .build.info, or pass --build")
    build = args.build or installed_build(os.environ["WOW"])
    client_zones = zones(build)
    AREAS.write_text(render(client_zones, build))
    measured = measured_walks(client_zones, shipped())
    WALKS.write_text(render_walks(client_zones, measured))
    verify(client_zones, shipped(), measured)


if __name__ == "__main__":
    main()
