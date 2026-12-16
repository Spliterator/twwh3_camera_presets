# Changelog

Release steps:
1. Run `python -m pytest`.
2. With the game closed, run `tools/wh3.py deploy` (builds `dist/camera_presets.pack` and copies it to the
   game's `data` folder). Check it in-game.
3. Bump `version` in `pyproject.toml`; move the Unreleased notes under `## [X.Y.Z] - YYYY-MM-DD`.
4. Commit as `<summary> (X.Y.Z)` and tag: `git tag -a vX.Y.Z -m "vX.Y.Z"`.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
follows [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added
- MIT license and a README for building from source.

## [0.1.2] - 2026-12-14

### Fixed
- If the game ignored the mod's hidden clicks, a preset of "Off" or "Normal" could be reported as applied when it
  wasn't. The mod now checks that the right faction group was selected, and otherwise opens the panel and tries again.

## [0.1.1] - 2026-12-13

### Changed
- Loading a campaign that already has your presets no longer makes a burst of clicking sounds. The mod
  remembers in the savegame which presets it applied, and does nothing if they haven't changed.
- When it does need to check (first load, changed presets, after you've used the camera settings panel, or
  the Apply button), it only clicks the settings that are different, plus one click per faction group.

## [0.1.0] - 2026-11-16

### Added
- Applies your end-turn camera and animation speed presets, per faction group (player, allies, enemies,
  neutrals) and character type (lords, fleets, heroes), when a campaign loads.
- Presets are set in the Mod Configuration Tool and shared by all campaigns. They can be applied on every
  load, once per campaign, or only by button.
- Apply and Save buttons in the game's camera settings panel.
