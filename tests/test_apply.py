"""What the mod clicks and what the camera settings end up as. Every click makes a sound, so none to spare."""

import pytest
from wh3 import ROOT, testing

SCRIPT = ROOT / "src" / "script"
MOD = SCRIPT / "campaign" / "mod" / "camera_presets.lua"
GROUPS = ["apply_player", "apply_enemies", "apply_neutrals"]  # the ones with default presets
# The default presets, in the words of the game's panel.
DEFAULTS = {
    "apply_player/armies_speed": "Fastest",
    "apply_player/heroes_camera": "Off",
    "apply_enemies/armies_speed": "Fastest",
    "apply_enemies/heroes_camera": "Off",
    "apply_neutrals/armies_camera": "Off",
    "apply_neutrals/heroes_camera": "Off",
}


class Game:
    def __init__(self):
        self.lua = testing.new_lua(ROOT / "tests" / "mock_panel.lua")
        self.g = self.lua.globals()
        self.lua.execute(
            'package.path = ... .. "/?.lua;" .. package.path', (ROOT / "src").as_posix()
        )
        testing.run_file(self.lua, MOD)

    def clicks(self):
        return self.g["__take_clicks"]().split()

    def load(self):
        """The campaign has loaded; returns what the mod clicked."""
        self.g["__first_tick"]()
        return self.clicks()

    def reload(self):
        """Save, quit and load again. The game runs the script anew on every load."""
        self.g["__reload"]()
        testing.run_file(self.lua, MOD)
        return self.load()

    def get(self, key):
        return self.g["__get"](key)

    def set(self, key, text):
        self.g["__set"](key, text)

    def click(self, button):
        self.g["__fire"]("ComponentLClickUp", button)

    def use_mct(self, **settings):
        self.g["__enable_mct"]()
        for key, value in settings.items():
            self.g["__set_mct"](key, value)


@pytest.fixture
def game():
    return Game()


def test_first_load_sets_every_default_preset(game):
    assert len(game.load()) == 3 + 6  # three groups, six settings
    assert {key: game.get(key) for key in DEFAULTS} == DEFAULTS


def test_settings_without_a_preset_are_left_alone(game):
    game.set("apply_allies/armies_camera", "High")
    game.load()
    assert game.get("apply_allies/armies_camera") == "High"
    assert game.get("apply_player/armies_camera") is None  # never touched


def test_settings_that_are_already_right_are_not_clicked(game):
    for key, text in DEFAULTS.items():
        game.set(key, text)
    assert game.load() == GROUPS


def test_only_the_setting_that_differs_is_clicked(game):
    for key, text in DEFAULTS.items():
        game.set(key, text)
    game.set("apply_enemies/heroes_camera", "High")
    assert game.load() == ["apply_player", "apply_enemies", "option0", "apply_neutrals"]
    assert game.get("apply_enemies/heroes_camera") == "Off"


def test_loading_again_is_silent(game):
    game.load()
    assert game.reload() == []
    assert game.reload() == []


def test_change_by_hand_is_reverted_on_the_next_load(game):
    game.load()
    game.g["__player_sets"]("apply_enemies", "heroes_camera", "High")
    assert game.get("apply_enemies/heroes_camera") == "High"
    assert game.reload() == ["apply_player", "apply_enemies", "option0", "apply_neutrals"]
    assert game.get("apply_enemies/heroes_camera") == "Off"
    assert game.reload() == []


def test_changed_preset_is_applied_and_an_unchanged_one_is_not(game):
    game.use_mct(apply_mode="every_load", player_armies_speed="fast")
    assert game.load() == ["apply_player", "option1"]
    game.g["__set_mct"]("player_armies_speed", "fastest")
    assert game.reload() == ["apply_player", "option2"]
    game.g["__fire"]("MctFinalized", "")  # closed the settings page without changing ours
    assert game.clicks() == []


def test_once_per_campaign_and_button_only_modes(game):
    game.use_mct(apply_mode="manual", player_armies_speed="fast")
    assert game.load() == []
    game.g["__fire"]("MctFinalized", "")  # changing settings doesn't apply them in this mode either
    assert game.clicks() == []
    game.g["__set_mct"]("apply_mode", "new_only")
    assert game.reload() == ["apply_player", "option1"]
    game.g["__set_mct"]("player_armies_speed", "fastest")
    assert game.reload() == []


def test_apply_button_always_checks_the_panel(game):
    game.load()
    game.set("apply_player/heroes_camera", "Low")  # changed without the mod noticing
    game.click("camera_presets_apply_button")
    assert game.get("apply_player/heroes_camera") == "Off"


def test_works_when_rows_need_an_open_dropdown(game):
    game.g.need_open = True
    game.load()
    assert {key: game.get(key) for key in DEFAULTS} == DEFAULTS


def test_opens_the_panel_when_hidden_clicks_do_nothing(game):
    game.g.hidden_ok = False
    game.load()
    assert {key: game.get(key) for key in DEFAULTS} == DEFAULTS
    assert not game.g["__panel_visible"](), "closed again afterwards"
    assert game.reload() == []


@pytest.mark.xfail(
    strict=True,
    reason="BUG: after clicking a row the mod checks the text but not that the group was selected, "
    "so a placeholder passes for a preset 'Off' and the panel is never opened",
)
def test_placeholder_is_not_taken_for_the_preset(game):
    # With hidden clicks ignored the closed panel keeps showing "Off", whatever the setting is.
    game.g.hidden_ok = False
    game.set("apply_player/heroes_camera", "High")
    game.use_mct(apply_mode="every_load", player_heroes_camera="off")
    game.load()
    assert game.get("apply_player/heroes_camera") == "Off"


def test_save_button_stores_the_panel_in_the_settings(game):
    game.use_mct(apply_mode="manual")
    game.load()
    game.set("apply_allies/armies_camera", "High")
    game.set("apply_player/heroes_speed", "Fastest")
    game.g["__player_sets"]("apply_enemies", "armies_camera", "Strategic")
    game.click("camera_presets_save_button")
    saved = game.g["__get_mct"]
    assert saved("allies_armies_camera") == "high"
    assert saved("player_heroes_speed") == "fastest"
    assert saved("enemies_armies_camera") == "veryhigh"
    assert saved("allies_fleets_camera") == "unchanged"  # this faction has no fleets
    assert game.g["__registry_saves"]() == 1
    assert game.g["__group"]() == "apply_enemies", "back to the group the player was looking at"
