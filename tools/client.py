"""What the WoW: Forever client says about zones, areas and the ground they cover (stdlib only).

Tables and terrain come from wago.tools' mirror of the client files at one build, and are cached under tools/.cache.
Walkable ground comes from the walking maps in a Shortest Path Forever checkout.
"""

import csv
import io
import os
import re
import struct
import subprocess
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CACHE = ROOT / "tools" / ".cache"
SHORTEST_PATH = Path(os.environ.get("SHORTEST_PATH", ROOT.parent / "shortest-path-forever"))
PRODUCT = "wowf"
USER_AGENT = "terrain-tool/1.0"
ATTEMPTS = 8
DOWNLOADS = 4  # at once; the mirror answers 429 to many more

TILE = 1600 / 3  # yards; a map is 64 x 64 terrain tiles of 16 x 16 chunks, and a chunk names its area
CHUNK = TILE / 16
CAPITAL = 0x100  # AreaTable.Flags_0
FACTIONS = {2: "Alliance", 4: "Horde"}  # AreaTable.FactionGroupMask
ALTERAC_VALLEY = 1459
BLOCKED, GROUND, WATER, LAYERED = "0", "1", "2", "3"  # tools/ground.lua


def installed_build(wow):
    """The Forever build installed under `wow`, the folder holding .build.info."""
    header, *rows = (Path(wow) / ".build.info").read_text().splitlines()
    names = [name.split("!")[0] for name in header.split("|")]
    for row in rows:
        entry = dict(zip(names, row.split("|"), strict=True))
        if entry["Product"] == PRODUCT:
            return entry["Version"]
    raise ValueError(f"{wow} has no {PRODUCT} install")


def download(url):
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    for attempt in range(1, ATTEMPTS + 1):
        try:
            with urllib.request.urlopen(request, timeout=120) as response:
                return response.read()
        except OSError as error:
            permanent = isinstance(error, urllib.error.HTTPError) and error.code != 429 and error.code < 500
            if permanent or attempt == ATTEMPTS:
                raise
            wait = error.headers.get("Retry-After", "") if isinstance(error, urllib.error.HTTPError) else ""
            time.sleep(int(wait) if wait.isdigit() else min(2**attempt, 30))


def cached(path, url):
    if not path.exists():
        data = download(url)
        if len(data) < 8 or data.lstrip().startswith(b"<"):
            raise ValueError(f"Expected data from {url}")
        path.parent.mkdir(parents=True, exist_ok=True)
        partial = path.with_suffix(path.suffix + ".part")
        partial.write_bytes(data)
        partial.replace(path)
    return path.read_bytes()


def table(name, build):
    data = cached(CACHE / build / f"{name}.csv", f"https://wago.tools/db2/{name}/csv?build={build}")
    return list(csv.DictReader(io.StringIO(data.decode("utf-8-sig"))))


def client_file(file_id, build):
    return cached(CACHE / build / str(file_id), f"https://wago.tools/api/casc/{file_id}?version={build}")


def sections(data):
    at = 0
    while at + 8 <= len(data):
        size = struct.unpack_from("<I", data, at + 4)[0]
        yield data[at : at + 4][::-1], at + 8, size
        at += 8 + size


def terrain_files(wdt):
    """{(row, column): file ID} of every terrain tile a map has."""
    for tag, start, size in sections(wdt):
        if tag == b"MAID":
            ids = struct.unpack_from(f"<{size // 4}I", wdt, start)
            width = len(ids) // 4096
            return {divmod(tile, 64): ids[tile * width] for tile in range(4096) if ids[tile * width]}
    raise ValueError("WDT names no terrain files")


def tile_chunks(row, column, adt):
    """{(i, j): AreaTable ID}, chunk (i, j) covering x in [i, i + 1) and y in [j, j + 1) times CHUNK."""
    chunks = {}
    for tag, start, _ in sections(adt):
        if tag == b"MCNK":
            along_y, along_x = struct.unpack_from("<II", adt, start + 4)
            area = struct.unpack_from("<I", adt, start + 0x34)[0]
            chunks[16 * (32 - row) - along_x - 1, 16 * (32 - column) - along_y - 1] = area
    if len(chunks) != 256:
        raise ValueError(f"terrain tile {row}, {column} has {len(chunks)} chunks")
    return chunks


@dataclass
class Ground:
    """One map's walking grid."""

    x0: float
    y0: float
    size: float
    rows: list[str]

    def at(self, i, j):
        return self.rows[i][j] if 0 <= i < len(self.rows) and 0 <= j < len(self.rows[0]) else BLOCKED

    def cell(self, x, y):
        return int((x - self.x0) // self.size), int((y - self.y0) // self.size)

    def holds(self, tile):
        """Whether a terrain tile has any ground to walk on."""
        row, column = tile
        i0, j0 = self.cell((31 - row) * TILE + 1, (31 - column) * TILE + 1)
        side = round(TILE / self.size)
        if i0 < 0 or j0 < 0:
            return False
        return any(GROUND in line[j0 : j0 + side] or LAYERED in line[j0 : j0 + side] for line in self.rows[i0 : i0 + side])

    def centre(self, i, j):
        return self.x0 + (i + 0.5) * self.size, self.y0 + (j + 0.5) * self.size


def walking_ground(map_id):
    """The map's walking grid."""
    command = ["luajit", str(ROOT / "tools" / "ground.lua"), str(map_id)]
    result = subprocess.run(command, cwd=SHORTEST_PATH, capture_output=True, text=True, check=True)
    header, *rows = result.stdout.splitlines()
    x0, y0, size, _ = header.split()
    return Ground(float(x0), float(y0), float(size), rows)


def reachable(points_by_map):
    """For each map's world points, whether Shortest Path can walk or swim to them from a flight master there."""

    def ask(entry):
        map_id, points = entry
        command = ["luajit", str(ROOT / "tools" / "reach.lua"), str(map_id)]
        asked = "".join(f"{x} {y}\n" for x, y in points)
        result = subprocess.run(command, cwd=SHORTEST_PATH, input=asked, capture_output=True, text=True, check=True)
        return [line == "1" for line in result.stdout.splitlines()]

    with ThreadPoolExecutor() as pool:
        return dict(zip(points_by_map, pool.map(ask, points_by_map.items()), strict=True))


def walking_build():
    """The client build Shortest Path's walking maps were baked from."""
    builds = set()
    for path in sorted((SHORTEST_PATH / "Nav").glob("Nav*.lua")):
        if re.fullmatch(r"Nav\d+", path.stem):
            builds.add(re.search(r"-- Source: .*?(\d+\.\d+\.\d+\.\d+)", path.read_text())[1])
    return ", ".join(sorted(builds))


@dataclass
class Area:
    ids: list[int]
    name: str
    faction: str | None


@dataclass
class Zone:
    name: str
    map: int
    box: tuple[float, float, float, float]  # min x, min y, max x, max y in yards
    faction: str | None
    chunks: dict = field(repr=False)
    ground: Ground = field(repr=False)
    areas: dict[str, Area] = field(default_factory=dict)  # by overlay, "offsetX:offsetY:width:height"

    def on_map(self, x, y):
        """A world point as fractions of the zone map's width and height."""
        min_x, min_y, max_x, max_y = self.box
        return (max_y - y) / (max_y - min_y), (max_x - x) / (max_x - min_x)

    def in_world(self, u, v):
        min_x, min_y, max_x, max_y = self.box
        return max_x - v * (max_x - min_x), max_y - u * (max_y - min_y)

    def area_id(self, x, y):
        return self.chunks.get((int(x // CHUNK), int(y // CHUNK)))


def zones(build):
    """{uiMapID: Zone} for every zone map with areas."""
    area_table = {int(row["ID"]): row for row in table("AreaTable", build)}
    names = {int(row["ID"]): row["Name_lang"] for row in table("UiMap", build)}
    wdts = {int(row["ID"]): int(row["WdtFileDataID"]) for row in table("Map", build)}
    boxes = {}
    for row in table("UiMapAssignment", build):
        if row["WMODoodadPlacementID"] == "0" and row["WMOGroupID"] == "0":
            boxes.setdefault(int(row["UiMapID"]), []).append(row)
    maps_of_art = {}
    for row in table("UiMapXMapArt", build):
        maps_of_art.setdefault(row["UiMapArtID"], []).append(int(row["UiMapID"]))

    def capital_faction(area_id):
        while area_id:
            row = area_table[area_id]
            if int(row["Flags_0"]) & CAPITAL:
                return FACTIONS.get(int(row["FactionGroupMask"]))
            area_id = int(row["ParentAreaID"])
        return None

    overlays = {}
    for row in table("WorldMapOverlay", build):
        # An overlay without a texture hides no piece of the map: it only labels ground under the cursor.
        if row["TextureWidth"] == "0" or row["TextureHeight"] == "0":
            continue
        for zone in maps_of_art.get(row["UiMapArtID"], []):
            if zone != ALTERAC_VALLEY:
                overlays.setdefault(zone, []).append(row)

    found = {}
    for zone, rows in sorted(overlays.items()):
        (assignment,) = boxes[zone]
        found[zone] = Zone(
            name=names[zone],
            map=int(assignment["MapID"]),
            box=tuple(float(assignment[f"Region_{i}"]) for i in (0, 1, 3, 4)),
            faction=FACTIONS.get(int(area_table[int(assignment["AreaID"])]["FactionGroupMask"])),
            chunks={},
            ground=None,
        )
        for row in rows:
            ids = [int(row[f"AreaID_{i}"]) for i in range(4)]
            # The client has no exploration bit for an area whose AreaBit is 0 or -1, so standing there reveals nothing.
            ids = [area for area in ids if area and int(area_table[area]["AreaBit"]) > 0]
            key = ":".join(row[column] for column in ("OffsetX", "OffsetY", "TextureWidth", "TextureHeight"))
            if not ids or key in found[zone].areas:
                raise ValueError(f"{names[zone]}: overlay {key} is a duplicate or names no area to discover")
            factions = [faction for faction in map(capital_faction, ids) if faction]
            found[zone].areas[key] = Area(
                ids, " / ".join(area_table[area]["AreaName_lang"] for area in ids), factions[0] if factions else None
            )

    map_ids = sorted({zone.map for zone in found.values()})
    chunks = {map_id: {} for map_id in map_ids}
    with ThreadPoolExecutor(DOWNLOADS) as pool:
        ground = dict(zip(map_ids, pool.map(walking_ground, map_ids), strict=True))
        tiles = [
            (map_id, tile, file_id)
            for map_id in map_ids
            for tile, file_id in terrain_files(client_file(wdts[map_id], build)).items()
            if ground[map_id].holds(tile)
            and any(touches(tile, zone.box) for zone in found.values() if zone.map == map_id)
        ]
        files = pool.map(lambda entry: client_file(entry[2], build), tiles)
        for (map_id, tile, _), adt in zip(tiles, files, strict=True):
            chunks[map_id].update(tile_chunks(*tile, adt))
    for zone in found.values():
        zone.chunks, zone.ground = chunks[zone.map], ground[zone.map]
    return found


def touches(tile, box):
    row, column = tile
    min_x, min_y, max_x, max_y = box
    return (
        (32 - row) * TILE > min_x
        and (31 - row) * TILE < max_x
        and (32 - column) * TILE > min_y
        and (31 - column) * TILE < max_y
    )
