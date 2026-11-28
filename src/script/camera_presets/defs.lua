-- Camera Presets: shared definitions. Loaded with require() from both the MCT settings file
-- and the campaign script (MCT reads settings files before _lib/mod scripts run, so this
-- can't be an auto-loaded global).

local LOC = "campaign_localised_strings_string_"

local defs = {
    mod_key = "camera_presets",

    -- Faction groups, in the order they are applied. `button` is the group button in the
    -- camera settings panel (hud_campaign > settings_panel > camera_settings > buttons_list).
    groups = {
        { key = "player",   button = "apply_player",   label = "Player" },
        { key = "allies",   button = "apply_allies",   label = "Allies" },
        { key = "enemies",  button = "apply_enemies",  label = "Enemies" },
        { key = "neutrals", button = "apply_neutrals", label = "Neutrals" },
    },

    -- Character categories: rows of the panel (dropdowns_list > <key> > dropdown_<key>_camera/_speed).
    -- The game labels armies "Lords" and heroes "Heroes"; fleets only show for factions with navies.
    categories = {
        { key = "armies", label = "Lords" },
        { key = "fleets", label = "Fleets" },
        { key = "heroes", label = "Heroes" },
    },

    -- Dropdown values. Rows are matched by the localised text of `loc`, so row order doesn't matter;
    -- `index` (row optionN) is only a fallback.
    camera_values = {
        { key = "off",      label = "Off",       index = 0, loc = LOC .. "end_turn_camera_settings_off" },
        { key = "follow",   label = "Cinematic", index = 1, loc = LOC .. "end_turn_camera_settings_follow" },
        { key = "low",      label = "Low",       index = 2, loc = LOC .. "end_turn_camera_settings_low" },
        { key = "medium",   label = "Medium",    index = 3, loc = LOC .. "end_turn_camera_settings_medium" },
        { key = "high",     label = "High",      index = 4, loc = LOC .. "end_turn_camera_settings_high" },
        { key = "veryhigh", label = "Strategic", index = 5, loc = LOC .. "end_turn_camera_settings_veryhigh" },
    },
    speed_values = {
        { key = "normal",  label = "Normal",  index = 0, loc = LOC .. "end_turn_speed_settings_slow" },
        { key = "fast",    label = "Fast",    index = 1, loc = LOC .. "end_turn_camera_settings_normal" },
        { key = "fastest", label = "Fastest", index = 2, loc = LOC .. "end_turn_camera_settings_fast" },
    },

    -- Defaults (used when MCT isn't installed, and as MCT defaults).
    -- Anything not listed is "unchanged" (the script leaves that dropdown alone).
    defaults = {
        player_armies_speed    = "fastest",
        enemies_armies_speed   = "fastest",
        player_heroes_camera   = "off",
        enemies_heroes_camera  = "off",
        neutrals_armies_camera = "off",
        neutrals_heroes_camera = "off",
    },

    -- When to apply automatically:
    --   every_load : every time a campaign is loaded (and after MCT settings change)
    --   new_only   : once per campaign (first load), then only via the panel button
    --   manual     : only via the button in the camera settings panel
    default_apply_mode = "every_load",
}

function defs.option_key(group_key, cat_key, kind)
    return group_key .. "_" .. cat_key .. "_" .. kind
end

camera_presets_defs = defs
return defs
