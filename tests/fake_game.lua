-- A small fake of the WoW API, enough to run the add-on outside the game.
-- It is the edge of the test. A test sets what the game would do (open the
-- flight map, start a flight, land) and reads what a player would see: the
-- tooltip of a destination and the countdown box.
--
-- Strict globals are on while the add-on runs: a read or a write of a global
-- that the fake does not define is an error. A frame method that the fake
-- does not know is an error too.

local Fake = {}
Fake.realPrint = print

-- One frame of the game, in seconds. A power of 2, so sums are exact.
local STEP = 1 / 16
local CURRENT, REACHABLE, UNREACHABLE = 0, 1, 2

local methods = {}
function methods:SetScript(what, fn) self.scripts[what] = fn end
function methods:HookScript(what, fn)
  local before = self.scripts[what]
  self.scripts[what] = function(...)
    if before then before(...) end
    fn(...)
  end
end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:SetText(text)
  self.text = text
  Fake.writes = Fake.writes + 1
end
-- A character is 7 wide.
function methods:GetStringWidth() return 7 * #self.text end
function methods:Show() self.shown = true end
function methods:Hide() self.shown = false end
-- A frame is visible if it and each parent are shown.
function methods:IsVisible()
  return self.shown and (not self.parent or self.parent:IsVisible())
end
function methods:SetPoint(point, relativeTo, relativePoint, x, y)
  self.point = { point, relativeTo, relativePoint, x, y }
end
function methods:SetSize(width, height) self.width, self.height = width, height end
function methods:CreateTexture() return Fake.New("Texture", self) end
function methods:CreateFontString() return Fake.New("FontString", self) end
-- Style calls have no result that a test reads.
for _, name in ipairs({ "SetAllPoints", "SetColorTexture" }) do
  methods[name] = function() end
end

function Fake.New(kind, parent)
  local widget = { kind = kind, parent = parent or false, scripts = {}, events = {}, shown = true, text = "" }
  Fake.widgets[#Fake.widgets + 1] = widget
  return setmetatable(widget, { __index = function(_, key)
    return methods[key] or error("unknown frame method: " .. tostring(key), 2)
  end })
end

local function Slot(name)
  for slot, node in ipairs(Fake.nodes) do
    if node.name == name then return slot end
  end
  error("no flight point with the name " .. name)
end

--- Installs the fake API as globals. Options: `noTaxi` (the client does not
--- have the flight map API), `early` (the client lets a player stop a flight
--- at the next flight point).
function Fake.Install(options)
  options = options or {}
  Fake.widgets, Fake.chat = {}, {}
  Fake.writes = 0       -- calls of SetText
  Fake.ticks = 0        -- frames since the start of the session
  Fake.epoch = 1000000  -- the clock time at the start of the session
  Fake.onTaxi = false   -- the player is in flight
  Fake.broke = false    -- the player cannot pay for a flight
  Fake.open = false     -- the flight map is open
  Fake.hovered = nil    -- the slot under the cursor
  -- The flight points on the flight map, in slot order, and for each
  -- destination slot the hops of its route as { source slot, end slot }.
  Fake.nodes = {
    { nodeID = 2, name = "Stormwind, Elwynn", state = CURRENT },
    { nodeID = 6, name = "Ironforge, Dun Morogh", state = REACHABLE },
    { nodeID = 7, name = "Menethil Harbor, Wetlands", state = REACHABLE },
    { nodeID = 900, name = "New Camp", state = REACHABLE },
    { nodeID = 4, name = "Sentinel Hill, Westfall", state = UNREACHABLE },
  }
  Fake.routes = { [2] = { { 1, 2 } }, [3] = { { 1, 2 }, { 2, 3 } }, [4] = { { 1, 4 } } }

  -- The tooltip of the game. It runs OnShow only when it was hidden.
  local tooltip = Fake.New("GameTooltip")
  tooltip.shown, tooltip.lines = false, {}
  rawset(tooltip, "AddLine", function(self, text) self.lines[#self.lines + 1] = text end)
  rawset(tooltip, "Show", function(self)
    local hidden = not self.shown
    self.shown = true
    if hidden and self.scripts.OnShow then self.scripts.OnShow(self) end
  end)
  Fake.tooltip = tooltip
  Fake.screen = Fake.New("Frame")

  local function Hovered(slot)
    assert(Fake.open, "a route lookup with the flight map closed")
    assert(slot == Fake.hovered, "a route lookup for a slot that is not under the cursor")
    return Fake.routes[slot] or {}
  end

  local globals = {
    UIParent = Fake.screen,
    GameTooltip = tooltip,
    GameTooltipTextLeft1 = { GetText = function() return tooltip.lines[1] end },
    -- The client hides the text `Fake.secret` from add-ons.
    issecretvalue = function(value) return Fake.secret ~= nil and value == Fake.secret end,
    Enum = { FlightPathState = { Current = CURRENT, Reachable = REACHABLE, Unreachable = UNREACHABLE } },
    CreateFrame = function(kind, _, parent) return Fake.New(kind, parent) end,
    hooksecurefunc = function(name, hook)
      local original = assert(rawget(_G, name), "no function to hook: " .. name)
      rawset(_G, name, function(...)
        original(...)
        hook(...)
      end)
    end,
    wipe = function(t)
      for k in pairs(t) do t[k] = nil end
    end,
    print = function(text) Fake.chat[#Fake.chat + 1] = text end,
    GetTime = function() return 5000 + Fake.ticks * STEP end,
    time = function() return Fake.epoch + math.floor(Fake.ticks * STEP) end,
    UnitOnTaxi = function(unit)
      assert(unit == "player")
      return Fake.onTaxi
    end,
  }
  if not options.noTaxi then
    globals.C_TaxiMap = {
      GetAllTaxiNodes = function(mapID)
        assert(mapID == 1415, "the flight points of a wrong map")
        local nodes = {}
        for slot, node in ipairs(Fake.nodes) do
          nodes[slot] = { nodeID = node.nodeID, name = node.name, state = node.state, slotIndex = slot }
        end
        return nodes
      end,
    }
    globals.GetTaxiMapID = function() return 1415 end
    globals.GetNumRoutes = function(slot) return #Hovered(slot) end
    globals.TaxiGetNodeSlot = function(slot, hop, source) return Hovered(slot)[hop][source and 1 or 2] end
    globals.TaxiNodeName = function(slot) return Fake.nodes[slot].name end
    globals.TakeTaxiNode = function(slot) Fake.taken = slot end
  end
  if options.early then
    globals.TaxiRequestEarlyLanding = function() end
  end
  for key, value in pairs(globals) do
    rawset(_G, key, value)
  end
  Fake.globals = globals
  -- Globals the add-on can read as nil, and the saved variable.
  local optional = {
    C_TaxiMap = true, GetTaxiMapID = true, GetNumRoutes = true, TaxiGetNodeSlot = true,
    TakeTaxiNode = true, TaxiRequestEarlyLanding = true, TouchdownDB = true,
  }
  setmetatable(_G, {
    __index = function(_, key)
      if optional[key] then return nil end
      error("read of an undefined global: " .. tostring(key), 2)
    end,
    __newindex = function(_, key, value)
      if key ~= "TouchdownDB" then error("write of an unexpected global: " .. tostring(key), 2) end
      rawset(_G, key, value)
    end,
  })
end

--- Removes the strict mode and the globals of a session, for the next test.
function Fake.Uninstall()
  setmetatable(_G, nil)
  for key in pairs(Fake.globals) do
    rawset(_G, key, nil)
  end
  rawset(_G, "TouchdownDB", nil)
  print = Fake.realPrint
end

--- Sends a game event to each frame that registered it.
function Fake.Event(event)
  for _, widget in ipairs(Fake.widgets) do
    if widget.events[event] and widget.scripts.OnEvent then widget.scripts.OnEvent(widget, event) end
  end
end

--- Lets `seconds` go by: the OnUpdate script of each visible frame runs for
--- each frame of the game.
function Fake.Advance(seconds)
  for _ = 1, seconds / STEP do
    Fake.ticks = Fake.ticks + 1
    for _, widget in ipairs(Fake.widgets) do
      if widget.scripts.OnUpdate and widget:IsVisible() then widget.scripts.OnUpdate(widget, STEP) end
    end
  end
end

function Fake.Open()
  Fake.open = true
  Fake.Event("TAXIMAP_OPENED")
end

function Fake.Close()
  Fake.open, Fake.hovered = false, nil
  Fake.tooltip:Hide()
  Fake.Event("TAXIMAP_CLOSED")
end

--- The game shows a tooltip with the given first line. Returns the lines
--- that the add-on added, as one text.
function Fake.Tooltip(first)
  Fake.tooltip:Hide()
  Fake.tooltip.lines = { first }
  Fake.tooltip:Show()
  return table.concat(Fake.tooltip.lines, " / ", 2)
end

--- The cursor goes to the flight point `name` on the open flight map.
function Fake.Hover(name)
  Fake.hovered = Slot(name)
  return Fake.Tooltip(name)
end

--- The player clicks the destination `name`. The flight map closes and,
--- half a second later, the player is in the air if the player can pay.
function Fake.Take(name)
  Fake.Hover(name)
  TakeTaxiNode(Slot(name))
  Fake.Close()
  Fake.Advance(0.5)
  Fake.onTaxi = not Fake.broke
  Fake.Advance(0.25)
end

function Fake.Land()
  Fake.onTaxi = false
  Fake.Advance(0.25)
end

local function Part(kind)
  for _, widget in ipairs(Fake.widgets) do
    if widget.kind == kind and widget.parent and widget.parent.parent == Fake.screen then return widget end
  end
end

--- The frame of the countdown box, or nil if the add-on made none.
function Fake.Box()
  local label = Part("FontString")
  return label and label.parent
end

--- The countdown that a player sees, or "" for none. The text and its
--- background must agree.
function Fake.Countdown()
  local label, back = Part("FontString"), Part("Texture")
  if not label or not label:IsVisible() then return "" end
  assert(back.shown == (label.text ~= ""), "the background and the text of the box do not agree")
  return label.text
end

return Fake
