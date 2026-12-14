-- Camera Presets (campaign)
--
-- The game has no script API for the end-turn camera settings, so this drives the camera settings
-- panel (hud_campaign > settings_panel > camera_settings) with simulated clicks:
--   1. click a faction-group button (apply_player / apply_allies / ...)
--   2. for each dropdown that doesn't show its configured value yet, click the matching row in its popup list
--   3. read back the dropdown's displayed text to verify
-- Every click makes a sound, and a group's values can't be read without clicking its button. So the presets
-- last applied are remembered in the savegame, and loading a campaign that already has them clicks nothing.
-- If verification fails, it retries with a more invasive strategy (open dropdown first; then open the panel).

local defs = camera_presets_defs
if not defs then
    local errs = {}
    for _, path in ipairs({ "script/camera_presets/defs", "script.camera_presets.defs" }) do
        local ok, res = pcall(require, path)
        if ok and type(res) == "table" then defs = res break end
        table.insert(errs, path .. ": " .. tostring(res))
    end
    if not defs then
        out("[camera_presets] could not load defs, mod disabled: " .. table.concat(errs, " | "))
        local f = io.open("camera_presets_log.txt", "a")
        if f then f:write("could not load defs: ", table.concat(errs, " | "), "\n") f:close() end
        return
    end
end

local LOG_PATH = "camera_presets_log.txt"
local STEP_DELAY = 0.1   -- seconds between UI steps
local SAVED_FLAG = "camera_presets_applied"
local SAVED_PLAN = "camera_presets_applied_plan"   -- plan_signature() this campaign has, or false if unsure
local BUTTON_ID = "camera_presets_apply_button"
local SAVE_BUTTON_ID = "camera_presets_save_button"
local ICON_APPLY = "ui/skins/warhammer3/icon_load.png"
local ICON_SAVE = "ui/skins/warhammer3/icon_quick_save.png"
local ICON_CHECK = "ui/skins/warhammer3/icon_check.png"

local STRATEGIES = {
    { name = "hidden_direct",   open_dropdown = false, open_panel = false },
    { name = "hidden_open_dd",  open_dropdown = true,  open_panel = false },
    { name = "panel_open_dd",   open_dropdown = true,  open_panel = true },
}

local running = false
local debug_enabled = false
local new_strategy_hint = nil   -- remembers the first strategy that worked this session

---------------------------------------------------------------------------
-- logging
---------------------------------------------------------------------------

local function log(fmt, ...)
    local ok, msg = pcall(string.format, fmt, ...)
    if not ok then msg = tostring(fmt) end
    out("[camera_presets] " .. msg)
    if not debug_enabled then return end
    local f = io.open(LOG_PATH, "a")
    if f then
        f:write(os.date("%Y-%m-%d %H:%M:%S "), msg, "\n")
        f:close()
    end
end

---------------------------------------------------------------------------
-- settings
---------------------------------------------------------------------------

local function get_mct_mod()
    if not get_mct then return nil end
    local ok, mod = pcall(function() return get_mct():get_mod_by_key(defs.mod_key) end)
    if ok then return mod end
    return nil
end

local function read_setting(key, fallback)
    local mod = get_mct_mod()
    if mod then
        local ok, val = pcall(function()
            local opt = mod:get_option_by_key(key)
            return opt and opt:get_finalized_setting()
        end)
        if ok and val ~= nil then return val end
    end
    return fallback
end

local function value_def(kind, key)
    for _, v in ipairs(kind == "camera" and defs.camera_values or defs.speed_values) do
        if v.key == key then return v end
    end
end

-- Returns a list of { group, cat, kind, value } for every dropdown that should be changed.
local function build_plan()
    local plan = {}
    for _, group in ipairs(defs.groups) do
        for _, cat in ipairs(defs.categories) do
            for _, kind in ipairs({ "camera", "speed" }) do
                local key = defs.option_key(group.key, cat.key, kind)
                local val = read_setting(key, defs.defaults[key] or "unchanged")
                if val ~= "unchanged" and value_def(kind, val) then
                    table.insert(plan, { group = group, cat = cat, kind = kind, value = val })
                end
            end
        end
    end
    return plan
end

local function plan_signature(plan)
    local parts = {}
    for _, item in ipairs(plan) do
        table.insert(parts, defs.option_key(item.group.key, item.cat.key, item.kind) .. "=" .. item.value)
    end
    return table.concat(parts, " ")
end

---------------------------------------------------------------------------
-- UI helpers
---------------------------------------------------------------------------

local function panel()
    return find_uicomponent(core:get_ui_root(), "hud_campaign", "settings_panel", "camera_settings")
end

local function dropdown(cat_key, kind)
    local p = panel()
    return p and find_uicomponent(p, "dropdowns_list", cat_key, "dropdown_" .. cat_key .. "_" .. kind)
end

local function normalize(s)
    s = tostring(s or "")
    s = s:gsub("%[%[.-%]%]", "")        -- strip [[col:...]] style markup
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    return s:lower()
end

local function uic_text(uic)
    if not uic then return "" end
    local ok, t = pcall(function() return uic:GetStateText() end)
    return ok and t or ""
end

local function row_text(row)
    local tx = find_uicomponent(row, "row_tx")
    local t = tx and uic_text(tx) or ""
    if t == "" then t = uic_text(row) end
    return t
end

local function target_text(kind, val)
    local v = value_def(kind, val)
    local t = common.get_localised_string(v.loc)
    if t == nil or t == "" then t = v.label end
    return t
end

local function children(uic)
    local list = {}
    if not uic then return list end
    for i = 0, uic:ChildCount() - 1 do
        table.insert(list, UIComponent(uic:Find(i)))
    end
    return list
end

local function selected_text(dd)
    return uic_text(find_uicomponent(dd, "dy_selected_txt"))
end

local function shows_value(dd, kind, val)
    return normalize(selected_text(dd)) == normalize(target_text(kind, val))
end

-- Until a group button is selected the dropdowns show placeholder values ("Off" / "Normal").
local function group_selected(group)
    local btn = find_uicomponent(panel(), "buttons_list", group.button)
    if not btn then return false end
    local ok, st = pcall(function() return btn:CurrentState() end)
    return ok and type(st) == "string" and st:lower():find("selected") ~= nil
end

local function find_row(dd, kind, val)
    local list = find_uicomponent(dd, "popup_menu", "popup_list")
    if not list then return nil, "no popup_list" end
    local want = normalize(target_text(kind, val))
    local rows = {}
    for _, row in ipairs(children(list)) do
        if row:Id() ~= "row_example" then table.insert(rows, row) end
    end
    for _, row in ipairs(rows) do
        if normalize(row_text(row)) == want then return row end
    end
    -- fallback: by position / by "option<N>" id
    local idx = value_def(kind, val).index
    local by_id = find_uicomponent(list, "option" .. idx)
    if by_id then return by_id, "matched by id option" .. idx end
    if rows[idx + 1] then return rows[idx + 1], "matched by position " .. idx end
    local seen = {}
    for _, row in ipairs(rows) do table.insert(seen, row:Id() .. "='" .. row_text(row) .. "'") end
    return nil, "no row matching '" .. want .. "' among: " .. table.concat(seen, ", ")
end

local function dump_tree(uic, depth, max_depth)
    if not uic or depth > max_depth then return end
    local vis = "?"
    pcall(function() vis = uic:Visible() and "V" or "h" end)
    log("%s%s [%s] '%s' (%d children)", string.rep("  ", depth), uic:Id(), vis, uic_text(uic), uic:ChildCount())
    for _, c in ipairs(children(uic)) do dump_tree(c, depth + 1, max_depth) end
end

---------------------------------------------------------------------------
-- step runner
---------------------------------------------------------------------------

local function run_steps(steps, on_done)
    local i = 0
    local function next_step()
        i = i + 1
        if i > #steps then
            on_done()
            return
        end
        local ok, err = pcall(steps[i])
        if not ok then log("step %d error: %s", i, tostring(err)) end
        cm:callback(next_step, STEP_DELAY)
    end
    next_step()
end

---------------------------------------------------------------------------
-- apply
---------------------------------------------------------------------------

local function attempt(plan, strategy, on_result)
    log("attempt with strategy '%s' (%d settings)", strategy.name, #plan)
    local steps = {}
    local failures = {}
    local panel_was_visible = false

    if strategy.open_panel then
        table.insert(steps, function()
            local p = panel()
            panel_was_visible = p and p:Visible() or false
            if not panel_was_visible then
                local btn = find_uicomponent(core:get_ui_root(), "menu_bar", "buttongroup", "button_settings")
                if btn then btn:SimulateLClick() else log("menu_bar button_settings not found") end
            end
        end)
    end

    -- group the plan by faction group so we click each group button once
    for _, group in ipairs(defs.groups) do
        local items = {}
        for _, item in ipairs(plan) do
            if item.group.key == group.key then table.insert(items, item) end
        end
        if #items > 0 then
            table.insert(steps, function()
                local btn = find_uicomponent(panel(), "buttons_list", group.button)
                if not btn then
                    log("group button %s not found", group.button)
                    return
                end
                btn:SimulateLClick()
            end)
            for _, item in ipairs(items) do
                local label = defs.option_key(item.group.key, item.cat.key, item.kind) .. "=" .. item.value
                -- find the row before opening: dropdown popups can be reparented when opened
                local row_ref = nil
                local already_set = false
                table.insert(steps, function()
                    local dd = dropdown(item.cat.key, item.kind)
                    if not dd then
                        log("%s: dropdown not found", label)
                        return
                    end
                    if not group_selected(item.group) then
                        log("%s: group not shown as selected, can't trust the current value", label)
                    elseif shows_value(dd, item.kind, item.value) then
                        log("%s: already set", label)
                        already_set = true
                        return
                    end
                    local row, note = find_row(dd, item.kind, item.value)
                    if not row then
                        log("%s: %s", label, note)
                        return
                    end
                    if note then log("%s: %s", label, note) end
                    row_ref = row
                    if strategy.open_dropdown then dd:SimulateLClick() end
                end)
                table.insert(steps, function()
                    if row_ref then row_ref:SimulateLClick() end
                end)
                table.insert(steps, function()
                    if already_set then return end
                    local dd = dropdown(item.cat.key, item.kind)
                    local got = dd and selected_text(dd) or "<no dropdown>"
                    local want = target_text(item.kind, item.value)
                    -- "Off" and "Normal" are also the placeholders, so the text only counts if the group is
                    -- selected. With the panel open there is nothing left to fall back to: accept the text.
                    local real = strategy.open_panel or group_selected(item.group)
                    if dd and real and shows_value(dd, item.kind, item.value) then
                        log("%s: ok ('%s')", label, got)
                    else
                        log("%s: FAILED, dropdown shows '%s', wanted '%s', group selected: %s", label, got, want,
                            tostring(group_selected(item.group)))
                        table.insert(failures, label)
                    end
                end)
            end
        end
    end

    if strategy.open_panel then
        table.insert(steps, function()
            if not panel_was_visible then
                local close = find_uicomponent(panel(), "button_close")
                if close then close:SimulateLClick() end
            end
        end)
    end

    run_steps(steps, function() on_result(failures) end)
end

-- check_panel: look at the panel even if this campaign is known to have these presets already
local function apply(reason, check_panel)
    if running then
        log("apply (%s) ignored: already running", reason)
        return
    end
    if cm:is_multiplayer() then return end
    debug_enabled = read_setting("debug_log", false)
    if not panel() then
        log("apply (%s): camera settings panel not found", reason)
        return
    end

    local plan = build_plan()
    log("=== apply (%s): %d dropdowns to set", reason, #plan)
    if #plan == 0 then return end
    local signature = plan_signature(plan)
    if not check_panel and cm:get_saved_value(SAVED_PLAN) == signature then
        log("=== this campaign already has these presets, nothing to do")
        return
    end
    if debug_enabled then dump_tree(panel(), 0, 6) end

    running = true
    cm:set_saved_value(SAVED_PLAN, false)
    local order = {}
    if new_strategy_hint then table.insert(order, new_strategy_hint) end
    for _, s in ipairs(STRATEGIES) do
        if s ~= new_strategy_hint then table.insert(order, s) end
    end

    local n = 0
    local function try_next()
        n = n + 1
        local strategy = order[n]
        if not strategy then
            log("=== all strategies failed; please send camera_presets_log.txt")
            running = false
            return
        end
        attempt(plan, strategy, function(failures)
            if #failures == 0 then
                log("=== done with strategy '%s'", strategy.name)
                new_strategy_hint = strategy
                cm:set_saved_value(SAVED_FLAG, true)
                cm:set_saved_value(SAVED_PLAN, signature)
                running = false
            else
                log("strategy '%s': %d failed", strategy.name, #failures)
                try_next()
            end
        end)
    end
    try_next()
end

---------------------------------------------------------------------------
-- save: read the panel's current values into MCT
---------------------------------------------------------------------------

local function value_from_text(kind, text)
    local want = normalize(text)
    if want == "" then return nil end
    for _, v in ipairs(kind == "camera" and defs.camera_values or defs.speed_values) do
        if normalize(target_text(kind, v.key)) == want then return v.key end
    end
end

-- Category rows the current faction doesn't have (e.g. fleets for landlocked factions) are hidden/empty.
local function category_available(cat_key, kind)
    local p = panel()
    local cat = p and find_uicomponent(p, "dropdowns_list", cat_key)
    if not cat or not cat:Visible() then return false end
    local list = find_uicomponent(cat, "dropdown_" .. cat_key .. "_" .. kind, "popup_menu", "popup_list")
    if not list then return false end
    for _, row in ipairs(children(list)) do
        if row:Id() ~= "row_example" then return true end
    end
    return false
end

local function selected_group_button()
    local list = find_uicomponent(panel(), "buttons_list")
    for _, c in ipairs(children(list)) do
        local ok, st = pcall(function() return c:CurrentState() end)
        if ok and type(st) == "string" and st:lower():find("selected") then return c end
    end
end

local function flash_button(id, icon, original_icon)
    local btn = find_uicomponent(panel(), id)
    if not btn then return end
    btn:SetImagePath(icon)
    cm:callback(function()
        local b = find_uicomponent(panel(), id)
        if b then b:SetImagePath(original_icon) end
    end, 1.5)
end

local function save()
    if running then
        log("save ignored: busy")
        return
    end
    debug_enabled = read_setting("debug_log", false)
    local mod = get_mct_mod()
    if not mod then
        log("save: MCT not available, nothing to save to")
        return
    end
    if not panel() then return end

    running = true
    log("=== save: reading panel")
    local original = selected_group_button()
    local captured = {}
    local steps = {}

    for _, group in ipairs(defs.groups) do
        table.insert(steps, function()
            local btn = find_uicomponent(panel(), "buttons_list", group.button)
            if btn then btn:SimulateLClick() end
        end)
        table.insert(steps, function()
            for _, cat in ipairs(defs.categories) do
                for _, kind in ipairs({ "camera", "speed" }) do
                    local key = defs.option_key(group.key, cat.key, kind)
                    if category_available(cat.key, kind) then
                        local text = selected_text(dropdown(cat.key, kind))
                        local val = value_from_text(kind, text)
                        if val then
                            captured[key] = val
                        else
                            log("%s: couldn't map '%s', leaving MCT value alone", key, text)
                        end
                    end
                end
            end
        end)
    end

    if original then
        table.insert(steps, function() original:SimulateLClick() end)
    end

    run_steps(steps, function()
        local changed = 0
        for key, val in pairs(captured) do
            local opt = mod:get_option_by_key(key)
            if opt and opt:get_finalized_setting() ~= val then
                log("%s: %s -> %s", key, tostring(opt:get_finalized_setting()), val)
                opt:set_finalized_setting(val)
                changed = changed + 1
            end
        end
        if changed > 0 then
            local ok, err = pcall(function() get_mct():get_registry():save_registry_file() end)
            if not ok then log("save: writing MCT registry failed: %s", tostring(err)) end
        end
        log("=== save done: %d setting(s) changed", changed)
        flash_button(SAVE_BUTTON_ID, ICON_CHECK, ICON_SAVE)
        running = false
    end)
end

---------------------------------------------------------------------------
-- buttons in the camera settings panel
---------------------------------------------------------------------------

local function add_panel_button(p, id, icon, tooltip, x, y, on_click)
    if find_uicomponent(p, id) then return find_uicomponent(p, id) end
    local btn = UIComponent(p:CreateComponent(id, "ui/templates/round_small_button"))
    btn:SetImagePath(icon)
    btn:SetTooltipText(tooltip, true)
    btn:MoveTo(x - btn:Width(), y)
    core:add_listener(
        "camera_presets_" .. id,
        "ComponentLClickUp",
        function(context) return context.string == id end,
        on_click,
        true
    )
    return btn
end

local function create_buttons()
    local p = panel()
    if not p then
        log("create_buttons: panel not found")
        return
    end

    -- to the left of the lock button: [save] [apply] [lock]
    local lock = find_uicomponent(p, "button_lock")
    local px, py = p:Position()
    local x, y = px + 60, py + 40
    if lock then x, y = lock:Position() end

    local apply_btn = add_panel_button(p, BUTTON_ID, ICON_APPLY,
        "Apply Camera Presets||Apply your saved camera presets to this campaign.",
        x - 6, y, function() apply("button", true) end)
    local ax = apply_btn:Position()
    add_panel_button(p, SAVE_BUTTON_ID, ICON_SAVE,
        "Save as Camera Presets||Save the current settings for every faction group as your presets, " ..
        "used for all campaigns (stored in Mod Configuration Tool).",
        ax - 6, y, function() save() end)
end

---------------------------------------------------------------------------
-- triggers
---------------------------------------------------------------------------

local function should_auto_apply()
    local mode = read_setting("apply_mode", defs.default_apply_mode)
    if mode == "every_load" then return true end
    if mode == "new_only" then return not cm:get_saved_value(SAVED_FLAG) end
    return false
end

cm:add_first_tick_callback(function()
    debug_enabled = read_setting("debug_log", false)
    log("first tick (new game: %s, mct: %s)", tostring(cm:is_new_game()), tostring(get_mct_mod() ~= nil))
    create_buttons()
    if should_auto_apply() then
        cm:callback(function() apply("load") end, 2)
    end
end)

-- New campaigns: the intro cutscene can still be running at first tick; apply again after it.
core:add_listener(
    "camera_presets_intro",
    "ScriptEventIntroCutsceneFinished",
    true,
    function()
        if read_setting("apply_mode", defs.default_apply_mode) ~= "manual" then
            cm:callback(function() apply("intro finished", true) end, 1)
        end
    end,
    false
)

-- The player may be changing settings by hand: check the panel again on the next load.
-- Any click while the panel is open counts; at worst that costs a few group button clicks later.
core:add_listener(
    "camera_presets_hand_change",
    "ComponentLClickUp",
    function()
        if running or not cm:get_saved_value(SAVED_PLAN) then return false end
        local p = panel()
        return p and p:Visible() or false
    end,
    function()
        log("click while the camera settings panel is open: will check it on the next load")
        cm:set_saved_value(SAVED_PLAN, false)
    end,
    true
)

-- Settings changed in MCT mid-campaign
core:add_listener(
    "camera_presets_mct",
    "MctFinalized",
    true,
    function()
        if read_setting("apply_mode", defs.default_apply_mode) == "every_load" then
            cm:callback(function() apply("mct changed") end, 0.5)
        end
    end,
    true
)
