"""Run the campaign script against a mocked camera settings panel (LuaJIT via lupa).

usage: mock_test.py [hidden_clicks_work=1] [rows_need_open=0]
"""
import os
import sys

from lupa import luajit21

SRC = os.path.join(os.path.dirname(__file__), "..", "src", "script")

MOCK = r"""
local HIDDEN_OK, NEED_OPEN = ...
out = function(s) print(s) end
local LOC = { off="Off", follow="Cinematic", low="Low", medium="Medium", high="High", veryhigh="Strategic", slow="Normal", normal="Fast", fast="Fastest" }
common = { get_localised_string = function(k) return LOC[k:match("settings_(%w+)$")] or "" end }

-- fake UI
local Uic = {}; Uic.__index = Uic
local function new(id, parent, text)
  local u = setmetatable({ id=id, kids={}, text=text or "", parent=parent, visible=true }, Uic)
  if parent then table.insert(parent.kids, u) end
  return u
end
function Uic:Id() return self.id end
function Uic:ChildCount() return #self.kids end
function Uic:Find(i) if type(i)=="number" then return self.kids[i+1] end for _,k in ipairs(self.kids) do if k.id==i then return k end end end
function Uic:GetStateText() return self.text end
function Uic:Visible() return self.visible end
function Uic:SetImagePath() end
function Uic:SetTooltipText() end
function Uic:Position() return 100, 10 end
function Uic:Width() return 30 end
function Uic:MoveTo() end
function Uic:CreateComponent(id) return new(id, self) end
-- every click (simulated or by the player) makes the game fire ComponentLClickUp
local listeners, clicks = {}, {}
local function fire(ev, context)
  for _, l in ipairs(listeners[ev] or {}) do
    if l.cond == true or l.cond(context) then l.fn(context) end
  end
end
function Uic:SimulateLClick()
  table.insert(clicks, self.id)
  if self.on_click then self.on_click(self) end
  fire("ComponentLClickUp", { string = self.id })
end
UIComponent = function(u) return u end

local root = new("root")
local hud = new("hud_campaign", root)
local sp = new("settings_panel", hud)
local panel = new("camera_settings", sp); panel.visible = false
local menu = new("menu_bar", root); local bg = new("buttongroup", menu)
local open_btn = new("button_settings", bg); open_btn.on_click = function() panel.visible = true end
local close_btn = new("button_close", panel); close_btn.on_click = function() panel.visible = false end
new("button_lock", panel)
local state = { group = "none", vals = {}, open = {} }
local function usable() return HIDDEN_OK or panel.visible end
local bl = new("buttons_list", panel)
for _, g in ipairs({"apply_player","apply_allies","apply_enemies","apply_neutrals","apply_all","apply_current_faction"}) do
  local b = new(g, bl); b.on_click = function() if usable() then state.group = g end end
end
local dl = new("dropdowns_list", panel)
local dds = {}
for _, cat in ipairs({"armies","fleets","heroes"}) do
  local c = new(cat, dl)
  for _, kind in ipairs({"camera","speed"}) do
    local ddkey = cat.."_"..kind
    local dd = new("dropdown_"..ddkey, c)
    local sel = new("dy_selected_txt", dd)
    dds[ddkey] = sel
    local pl = new("popup_list", new("popup_menu", dd))
    new("row_example", pl)
    local opts = kind=="camera" and {"Off","Cinematic","Low","Medium","High","Strategic"} or {"Normal","Fast","Fastest"}
    for i, t in ipairs(opts) do
      local r = new("option"..(i-1), pl); new("row_tx", r, t)
      r.on_click = function()
        if not usable() then return end
        if NEED_OPEN and not state.open[ddkey] then return end
        state.vals[state.group.."/"..ddkey] = t; state.open[ddkey] = false
      end
    end
    dd.on_click = function() state.open[ddkey] = true end
  end
end
-- displayed text follows current group
setmetatable(Uic, Uic)
local base_get = Uic.GetStateText
function Uic:GetStateText()
  if self.id == "dy_selected_txt" then
    for k, s in pairs(dds) do if s == self then
      -- like the game: until a group button is clicked, the panel shows placeholder values
      if state.group == "none" then return k:find("camera") and "Off" or "Normal" end
      return state.vals[state.group.."/"..k] or (k:find("camera") and "Medium" or "Normal")
    end end
  end
  return base_get(self)
end

function find_uicomponent(u, ...)
  if not u then return false end
  for _, id in ipairs({...}) do u = u:Find(id); if not u then return false end end
  return u
end

local queue, first_tick, saved = {}, {}, {}
core = {
  get_ui_root = function() return root end,
  add_listener = function(_, name, ev, cond, fn) listeners[ev] = listeners[ev] or {}; table.insert(listeners[ev], { cond = cond, fn = fn }) end,
}
cm = {
  callback = function(_, f, t) table.insert(queue, f) end,
  add_first_tick_callback = function(_, f) table.insert(first_tick, f) end,
  is_multiplayer = function() return false end,
  is_new_game = function() return true end,
  get_saved_value = function(_, k) return saved[k] end,
  set_saved_value = function(_, k, v) saved[k] = v end,
}
local function drain()
  local n = 0
  while #queue > 0 and n < 10000 do local f = table.remove(queue, 1); f(); n = n + 1 end
  return n
end
-- test helpers (see test_apply.py)
-- A new Lua state per load in the game: listeners, UI selection go; the savegame and camera settings stay.
function __reload() listeners, first_tick, queue, clicks, state.group = {}, {}, {}, {}, "none" end
function __first_tick() for _, f in ipairs(first_tick) do f() end drain() end
function __fire(ev, id) fire(ev, { string = id }) drain() end
function __take_clicks() local c = table.concat(clicks, " "); clicks = {}; return c end
function __get(key) return state.vals[key] end
function __set(key, v) state.vals[key] = v end
function __player_sets(group, key, text)  -- the player changes a dropdown by hand
  panel.visible = true
  bl:Find(group):SimulateLClick()
  for _, row in ipairs(dl:Find(key:match("^%a+")):Find("dropdown_"..key):Find("popup_menu"):Find("popup_list").kids) do
    if row.id ~= "row_example" and row:Find("row_tx").text == text then
      state.open[key] = true; row:SimulateLClick()
    end
  end
  panel.visible = false
  clicks = {}
end

function __run()
  for _, f in ipairs(first_tick) do f() end
  local n = 0
  while #queue > 0 and n < 10000 do local f = table.remove(queue, 1); f(); n = n + 1 end
  local keys = {}
  for k, v in pairs(state.vals) do table.insert(keys, k.." = "..v) end
  table.sort(keys)
  print("--- final panel state ("..n.." callbacks):")
  for _, k in ipairs(keys) do print("  "..k) end
  print("  panel visible: "..tostring(panel.visible)..", saved flag: "..tostring(saved.camera_presets_applied))
end

-- group buttons report a selected state; fleets row hidden like a landlocked faction
function Uic:CurrentState() return (self.id == state.group) and "selected" or "active" end
dl:Find("fleets").visible = false

-- minimal MCT
local mct_opts, registry_saves = { debug_log = { v = false, get_finalized_setting = function(self) return self.v end } }, 0
local mct_mod = { get_option_by_key = function(_, k)
  mct_opts[k] = mct_opts[k] or { v = "unchanged",
    get_finalized_setting = function(self) return self.v end,
    set_finalized_setting = function(self, v) self.v = v end }
  return mct_opts[k] end }
local mct_obj = { get_mod_by_key = function() return mct_mod end,
  get_registry = function() return { save_registry_file = function() registry_saves = registry_saves + 1 end } end }
function __set_mct(k, v) mct_mod:get_option_by_key(k).v = v end
function __enable_mct() get_mct = function() return mct_obj end end

function __run_save()
  -- user tweaks the panel by hand: allies lords camera High, viewing the enemies group
  state.vals["apply_allies/armies_camera"] = "High"
  state.group = "apply_enemies"
  fire("ComponentLClickUp", { string = "camera_presets_save_button" })
  local n = 0
  while #queue > 0 and n < 10000 do local f = table.remove(queue, 1); f(); n = n + 1 end
  local keys = {}
  for k, o in pairs(mct_opts) do if o.v and o.v ~= "unchanged" then table.insert(keys, k.." = "..o.v) end end
  table.sort(keys)
  print("--- MCT after save (registry writes: "..registry_saves..", panel group restored to: "..state.group.."):")
  for _, k in ipairs(keys) do print("  "..k) end
end
"""


def load_mod(lua):
    """Run the campaign script, as the game does on every campaign load."""
    with open(os.path.join(SRC, "campaign/mod/camera_presets.lua"), encoding="utf-8") as f:
        lua.execute(f.read())


def new_game(hidden_ok=True, need_open=False):
    lua = luajit21.LuaRuntime()
    src_root = os.path.abspath(os.path.join(SRC, "..")).replace("\\", "/")
    lua.execute('package.path = ... .. "/?.lua;" .. package.path', src_root)
    lua.execute(MOCK, hidden_ok, need_open)
    load_mod(lua)
    return lua


def main():
    hidden_ok = (sys.argv[1] if len(sys.argv) > 1 else "1") == "1"
    need_open = (sys.argv[2] if len(sys.argv) > 2 else "0") == "1"
    lua = new_game(hidden_ok, need_open)
    os.chdir(os.environ.get("MOCK_CWD", "."))
    lua.execute("__run()")
    if os.environ.get("MOCK_SAVE"):
        lua.execute("__enable_mct(); __run_save()")


if __name__ == "__main__":
    main()
