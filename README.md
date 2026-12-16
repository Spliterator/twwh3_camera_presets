# Camera Presets

A Total War: Warhammer III mod. It applies your end-turn camera and animation speed presets to every
campaign, so you don't have to set them again each time.

- Presets per faction group (player, allies, enemies, neutrals) and character type (lords, fleets, heroes),
  applied on every load, once per campaign, or only by button.
- Apply and Save buttons in the game's camera settings panel.
- The presets are changed in the Mod Configuration Tool and shared by all campaigns.
- Multiplayer and resolutions other than 2560x1440 haven't been tried.

The game has no script API for these settings, so the mod clicks the camera settings panel for you.

## Build and install

The mod is built from source on Windows. You need:

- Total War: Warhammer III
- Python 3.13 or later
- [twwh3_tools](https://github.com/KevinDieu/twwh3_tools), the tools my mods share, cloned next to this
  repo

```powershell
git clone https://github.com/KevinDieu/twwh3_tools
git clone https://github.com/KevinDieu/twwh3_camera_presets
cd twwh3_camera_presets
python -m venv .venv
.venv\Scripts\activate
pip install zstandard pillow lupa pytest
$env:TWWH3_DIR = "C:\Program Files (x86)\Steam\steamapps\common\Total War WARHAMMER III"  # your game folder
python tools/wh3.py deploy
```

`deploy` builds `dist/camera_presets.pack` and copies it into the game's `data` folder. Quit the game first,
then enable the mod in the launcher. `deploy --build-only` only builds the pack.

## Development

`python -m pytest` runs the mod's script against a fake game.

## License

[MIT](LICENSE). Total War: Warhammer III and its content belong to their owners; this is an unofficial
fan mod.
