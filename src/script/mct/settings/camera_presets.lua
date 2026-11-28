-- Camera Presets: MCT options page.
if not get_mct then return end
local defs = camera_presets_defs
if not defs then
    for _, path in ipairs({ "script/camera_presets/defs", "script.camera_presets.defs" }) do
        local ok, res = pcall(require, path)
        if ok and type(res) == "table" then defs = res break end
        local f = io.open("camera_presets_log.txt", "a")
        if f then f:write("[mct] require ", path, " failed: ", tostring(res), "\n") f:close() end
    end
    if not defs then return end
end

local mct = get_mct()
local mod = mct:register_mod(defs.mod_key)
mod:set_title("Camera Presets")
mod:set_author("Kevin")
mod:set_description(
    "Applies these campaign camera-follow and animation-speed settings to the game's camera settings panel " ..
    "automatically, so you don't have to set them for every campaign. " ..
    "\"Unchanged\" leaves that dropdown alone. The camera settings panel also has a Save button (stores the panel's current settings here) and an Apply button."
)

-- Presets are global (shared by all campaigns), not per-campaign: the point is to set them once.
-- This also lets the in-game "Save" button write them from inside a campaign.
local function make_global(opt)
    if opt.set_is_global then opt:set_is_global(true) end
    return opt
end

-- General
local general = mod:add_new_section("a_general", "General")
general:set_option_sort_function("index_sort")

local mode = make_global(mod:add_new_option("apply_mode", "dropdown"))
mode:set_text("Apply automatically")
mode:set_tooltip_text("When to push these settings into the campaign.")
mode:add_dropdown_value("every_load", "Every campaign load", "Also re-applies when you change these settings in a campaign.", false)
mode:add_dropdown_value("new_only", "Once per campaign", "First time a campaign is loaded with this mod; afterwards use the panel button.", false)
mode:add_dropdown_value("manual", "Never (button only)", "Only when you press the button in the camera settings panel.", false)
mode:set_default_value(defs.default_apply_mode)

local debug_opt = make_global(mod:add_new_option("debug_log", "checkbox"))
debug_opt:set_text("Debug log")
debug_opt:set_tooltip_text("Write a detailed log to camera_presets_log.txt in the game folder.")
debug_opt:set_default_value(false)

-- One section per faction group
local sec_letter = { "b", "c", "d", "e" }
for gi, group in ipairs(defs.groups) do
    local section = mod:add_new_section(sec_letter[gi] .. "_" .. group.key, group.label)
    section:set_option_sort_function("index_sort")

    for _, cat in ipairs(defs.categories) do
        for _, kind in ipairs({ "camera", "speed" }) do
            local key = defs.option_key(group.key, cat.key, kind)
            local opt = make_global(mod:add_new_option(key, "dropdown"))
            opt:set_text(group.label .. " " .. cat.label .. ": " .. (kind == "camera" and "camera" or "speed"))
            opt:set_tooltip_text(kind == "camera"
                and "Camera follow when these characters move during the end turn."
                or "Animation speed when these characters move during the end turn.")
            opt:add_dropdown_value("unchanged", "Unchanged", "Leave whatever the campaign has.", false)
            for _, v in ipairs(kind == "camera" and defs.camera_values or defs.speed_values) do
                opt:add_dropdown_value(v.key, v.label, "", false)
            end
            opt:set_default_value(defs.defaults[key] or "unchanged")
        end
    end
end

mod:set_section_sort_function("key_sort")
