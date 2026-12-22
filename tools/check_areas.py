#!/usr/bin/env python3
"""Check the shipped area data, with its corrections, against the client build it names.

Every area of every zone needs at least one stop, or an `unusable` reason in Data/Corrections.lua, and every stop has
to be ground inside its own area's terrain that a character can walk to. The stored walking distances have to be the ones
between today's main stops: after correcting one, run tools/gen_areas.py again.
"""

import sys

from client import BLOCKED, ROOT, WATER, lua, reachable, walks, zones


def shipped():
    data = {"zones": {}, "walks": {}, "corrections": []}
    for line in lua("read_areas.lua", cwd=ROOT):
        kind, *fields = line.split("\t")
        if kind == "build":
            data["build"] = fields[0]
        elif kind == "walk":
            zone, start, end, yards = fields
            data["walks"].setdefault(int(zone), {})[start, end] = None if yards == "false" else int(yards)
        elif kind == "correction":
            data["corrections"].append((int(fields[0]), fields[1]))
        else:
            zone, key, stops, unusable = fields
            data["zones"].setdefault(int(zone), {})[key] = {
                "stops": [tuple(map(float, stop.split(","))) for stop in stops.split()],
                "unusable": unusable,
            }
    return data


def unreached_stops(client_zones, data):
    """The (uiMapID, overlay, stop) of every shipped stop that no walk reaches."""
    stops, points = {}, {}
    for zone_id, areas in data["zones"].items():
        zone = client_zones.get(zone_id)
        for key, entry in areas.items() if zone else ():
            for stop in entry["stops"]:
                stops.setdefault(zone.map, []).append((zone_id, key, stop))
                points.setdefault(zone.map, []).append(zone.in_world(*stop))
    answers = reachable(points)
    return {stop for map_id in stops for stop, ok in zip(stops[map_id], answers[map_id], strict=True) if not ok}


def measured_walks(client_zones, data):
    """{uiMapID: {(overlay, overlay): yards or None}} between the main stops of every zone, corrections included."""
    mains = {
        zone_id: {key: entry["stops"][0] for key, entry in areas.items() if entry["stops"] and not entry["unusable"]}
        for zone_id, areas in data["zones"].items()
        if zone_id in client_zones
    }
    rows = walks(
        {
            zone_id: (client_zones[zone_id].map, [client_zones[zone_id].in_world(*stop) for stop in stops.values()])
            for zone_id, stops in mains.items()
        }
    )
    return {
        zone_id: {
            (start, end): yards
            for start, row in zip(stops, rows[zone_id], strict=True)
            for end, yards in zip(stops, row, strict=True)
            if start != end
        }
        for zone_id, stops in mains.items()
    }


def problems(client_zones, data, unreached, measured):
    found = []
    for zone_id, zone in client_zones.items():
        areas = data["zones"].get(zone_id, {})
        for key, area in zone.areas.items():
            label = f"{zone.name}: {area.name} ({zone_id}, {key})"
            entry = areas.get(key)
            if entry is None:
                found.append(f"{label} is missing from the data")
                continue
            if not entry["stops"] and not entry.get("unusable"):
                found.append(f"{label} has no usable stop and is not a listed exception")
            for u, v in entry["stops"]:
                x, y = zone.in_world(u, v)
                if zone.ground.at(*zone.ground.cell(x, y)) in (BLOCKED, WATER):
                    found.append(f"{label} has a stop at {u}, {v} that is not walkable ground")
                elif zone.area_id(x, y) not in area.ids:
                    found.append(f"{label} has a stop at {u}, {v} outside its own terrain")
                elif (zone_id, key, (u, v)) in unreached:
                    found.append(f"{label} has a stop at {u}, {v} that no walk reaches")
    for zone_id, pairs in measured.items():
        stored = data["walks"].get(zone_id, {})
        wrong = sum(pair not in stored or stored[pair] != pairs[pair] for pair in pairs)
        if wrong:
            name = client_zones[zone_id].name
            found.append(f"{name} ({zone_id}) has {wrong} walking distances missing or out of date")
    known = {(zone_id, key) for zone_id, zone in client_zones.items() for key in zone.areas}
    for zone_id, areas in data["zones"].items():
        found += [f"{zone_id}, {key} is not an area of this build" for key in areas if (zone_id, key) not in known]
    found += [
        f"The correction for {zone_id}, {key} names no area of this build"
        for zone_id, key in data["corrections"]
        if (zone_id, key) not in known
    ]
    return found


def verify(client_zones, data, measured):
    """Exit with every problem in the shipped data, or say what was checked."""
    found = problems(client_zones, data, unreached_stops(client_zones, data), measured)
    if found:
        sys.exit("\n".join(found))
    areas = sum(len(zone.areas) for zone in client_zones.values())
    print(f"{areas} areas in {len(client_zones)} zones checked against {data['build']}")


def main():
    data = shipped()
    client_zones = zones(data["build"])
    verify(client_zones, data, measured_walks(client_zones, data))


if __name__ == "__main__":
    main()
