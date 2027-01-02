"""Verify historical Dragoon armor cell placement and private ownership."""

import unittest

from spawn_population_tests import ROOT, _seed_rows, load_yaml


class DragoonArmorSpawnTests(unittest.TestCase):
    def test_drachen_crates_use_local_cave_cells_and_private_aurum_scope(self):
        import math

        expected = (
            ("northern_thanalan", "Armet", 173, (2687, 3072), (25, 5), 281.845, "", 0),
            ("mor_dhona", "Greaves", 190, (1280, 1344), (19, 18), 25.050, "", 0),
            ("ughamaro_mines", "Gauntlets", 137, (542, 3488), (5, 3), -14.383, "", 0),
            (
                "the_aurum_vale_245",
                "Breeches",
                245,
                (1328, -768),
                (6, 4),
                163.310,
                "AurumVale",
                1,
            ),
        )
        for (
            directory,
            piece,
            zone,
            offset,
            cell,
            ground_y,
            private_area,
            area_level,
        ) in expected:
            with self.subTest(piece=piece):
                name = f"Drg0j4_{piece}"
                spawns = load_yaml(ROOT / f"data/zones/{directory}/spawns.yaml")[
                    "spawns"
                ]
                matches = [spawn for spawn in spawns if spawn["unique_id"] == name]
                self.assertEqual(len(matches), 1)
                spawn = matches[0]
                self.assertEqual(
                    (spawn["actor_class_id"], spawn["zone_id"]), (1200164, zone)
                )
                self.assertEqual(spawn["quest_gate"], {"quest_id": 111324})
                self.assertEqual(
                    (spawn["private_area_name"], spawn["private_area_level"]),
                    (private_area, area_level),
                )
                self.assertEqual(
                    (
                        math.floor((spawn["position_x"] + offset[0]) / 100),
                        math.floor((spawn["position_z"] + offset[1]) / 100),
                    ),
                    cell,
                )
                self.assertAlmostEqual(spawn["position_y"], ground_y, places=3)
                rows = [
                    row for row in _seed_rows("actor_spawn_locations") if row[2] == name
                ]
                self.assertEqual(len(rows), 1)
                self.assertEqual(rows[0][0], spawn["id"])


if __name__ == "__main__":
    unittest.main()
