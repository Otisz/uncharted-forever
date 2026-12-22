"""The check on the shipped area data: python3 -m unittest discover tests"""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "tools"))

from check_areas import problems
from client import CHUNK, Area, Ground, Zone

HILL, LAKE = "0:0:100:100", "100:0:100:100"


def client_zone():
    """Two chunks side by side along y: the hill is dry ground, the lake is water. Four cells to a chunk's side."""
    return Zone(
        name="Testshire",
        map=0,
        box=(0, 0, CHUNK, 2 * CHUNK),
        faction=None,
        level=None,
        chunks={(0, 0): 11, (0, 1): 12},
        ground=Ground(0, 0, CHUNK / 4, ["11112222"] * 4),
        areas={HILL: Area([11], "The Hill", None), LAKE: Area([12], "The Lake", None)},
    )


ON_HILL, IN_LAKE = (0.75, 0.5), (0.25, 0.5)


def shipped(areas=None, corrections=()):
    usual = {HILL: {"stops": [ON_HILL]}, LAKE: {"stops": [], "unusable": "only water"}}
    return {"zones": {1: usual | (areas or {})}, "walks": {}, "corrections": corrections}


class CheckAreas(unittest.TestCase):
    def check(self, data, unreached=(), measured=None):
        return problems({1: client_zone()}, data, set(unreached), measured or {})

    def test_accepts_a_stop_per_area_and_a_listed_exception(self):
        self.assertEqual(self.check(shipped()), [])

    def test_names_an_area_with_no_stop_that_is_not_an_exception(self):
        (problem,) = self.check(shipped(areas={HILL: {"stops": []}}))
        self.assertIn("Testshire: The Hill", problem)
        self.assertIn("no usable stop", problem)

    def test_names_an_area_whose_stop_is_not_walkable(self):
        (problem,) = self.check(shipped(areas={LAKE: {"stops": [IN_LAKE]}}))
        self.assertIn("Testshire: The Lake", problem)
        self.assertIn("not walkable", problem)

    def test_names_an_area_whose_backup_is_in_another_area(self):
        (problem,) = self.check(shipped(areas={LAKE: {"stops": [ON_HILL]}}))
        self.assertIn("Testshire: The Lake", problem)
        self.assertIn("outside", problem)

    def test_names_an_area_with_a_stop_no_walk_reaches(self):
        (problem,) = self.check(shipped(), unreached=[(1, HILL, ON_HILL)])
        self.assertIn("Testshire: The Hill", problem)
        self.assertIn("no walk reaches", problem)

    def test_names_an_area_missing_from_the_data(self):
        data = shipped()
        del data["zones"][1][HILL]
        (problem,) = self.check(data)
        self.assertIn("Testshire: The Hill", problem)

    def test_accepts_walks_as_measured(self):
        walks = {1: {(HILL, LAKE): 120, (LAKE, HILL): None}}
        self.assertEqual(self.check(shipped() | {"walks": walks}, measured=walks), [])

    def test_names_a_walk_that_is_missing_or_was_measured_from_another_stop(self):
        measured = {1: {(HILL, LAKE): 120, (LAKE, HILL): 130}}
        (problem,) = self.check(shipped() | {"walks": {1: {(HILL, LAKE): 95}}}, measured=measured)
        self.assertIn("Testshire", problem)
        self.assertIn("2 walking distances", problem)

    def test_reports_areas_and_corrections_the_client_no_longer_has(self):
        gone = "7:7:7:7"
        found = self.check(shipped(areas={gone: {"stops": [ON_HILL]}}, corrections=[(1, "8:8:8:8")]))
        self.assertEqual(len(found), 2)
        self.assertIn(gone, found[0])
        self.assertIn("8:8:8:8", found[1])


if __name__ == "__main__":
    unittest.main()
