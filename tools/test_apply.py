"""How many clicks applying makes: none when the campaign already has the presets.

usage: python -m unittest discover -s tools -p "test_*.py"
"""

import unittest

from mock_test import load_mod, new_game

GROUPS = ["apply_player", "apply_enemies", "apply_neutrals"]  # the ones with default presets


class ApplyTest(unittest.TestCase):
    def setUp(self):
        self.start()

    def start(self, **kw):
        self.lua = new_game(**kw)
        self.g = self.lua.globals()

    def clicks(self):
        return self.g["__take_clicks"]().split()

    def load(self):
        self.g["__first_tick"]()
        return self.clicks()

    def reload(self):
        self.g["__reload"]()
        load_mod(self.lua)
        return self.load()

    def set_all_presets(self):
        for key, text in {
            "apply_player/armies_speed": "Fastest",
            "apply_player/heroes_camera": "Off",
            "apply_enemies/armies_speed": "Fastest",
            "apply_enemies/heroes_camera": "Off",
            "apply_neutrals/armies_camera": "Off",
            "apply_neutrals/heroes_camera": "Off",
        }.items():
            self.g["__set"](key, text)

    def test_first_load_sets_everything(self):
        self.assertEqual(len(self.load()), 3 + 6)
        self.assertEqual(self.g["__get"]("apply_player/armies_speed"), "Fastest")
        self.assertEqual(self.g["__get"]("apply_neutrals/heroes_camera"), "Off")

    def test_matching_values_are_not_clicked(self):
        self.set_all_presets()
        self.assertEqual(self.load(), GROUPS)

    def test_only_the_different_value_is_clicked(self):
        self.set_all_presets()
        self.g["__set"]("apply_enemies/heroes_camera", "High")
        self.assertEqual(self.load(), ["apply_player", "apply_enemies", "option0", "apply_neutrals"])
        self.assertEqual(self.g["__get"]("apply_enemies/heroes_camera"), "Off")

    def test_reload_is_silent(self):
        self.load()
        self.assertEqual(self.reload(), [])
        self.assertEqual(self.reload(), [])

    def test_hand_change_is_reverted_on_next_load(self):
        self.load()
        self.g["__player_sets"]("apply_enemies", "heroes_camera", "High")
        self.assertEqual(self.g["__get"]("apply_enemies/heroes_camera"), "High")
        self.assertEqual(self.reload(), ["apply_player", "apply_enemies", "option0", "apply_neutrals"])
        self.assertEqual(self.g["__get"]("apply_enemies/heroes_camera"), "Off")
        self.assertEqual(self.reload(), [])

    def test_changed_preset_is_applied(self):
        self.g["__enable_mct"]()
        self.g["__set_mct"]("apply_mode", "every_load")
        self.g["__set_mct"]("player_armies_speed", "fast")
        self.assertEqual(self.load(), ["apply_player", "option1"])
        self.g["__set_mct"]("player_armies_speed", "fastest")
        self.assertEqual(self.reload(), ["apply_player", "option2"])
        self.g["__fire"]("MctFinalized", "")  # finalized without changing our presets
        self.assertEqual(self.clicks(), [])

    def test_apply_button_always_checks_the_panel(self):
        self.load()
        self.g["__set"]("apply_player/heroes_camera", "Low")  # changed without us noticing
        self.g["__fire"]("ComponentLClickUp", "camera_presets_apply_button")
        self.assertEqual(self.g["__get"]("apply_player/heroes_camera"), "Off")

    def test_placeholder_values_are_not_trusted(self):
        # Hidden clicks ignored: the panel keeps showing "Off" placeholders, which isn't a match.
        self.start(hidden_ok=False)
        self.load()
        self.assertEqual(self.g["__get"]("apply_player/heroes_camera"), "Off")
        self.assertEqual(self.g["__get"]("apply_neutrals/armies_camera"), "Off")
        self.assertEqual(self.reload(), [])


if __name__ == "__main__":
    unittest.main()
