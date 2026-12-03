-- Touchdown: the edges. Core.lua holds the text and the arithmetic.
--
-- On the flight map, the tooltip of a destination gets a line with the time
-- of the flight. In flight, a small box at the top of the screen counts down.
--
-- The game has no API for the time of a flight. Data.lua has an estimate for
-- each direct flight, shown with "≈". When you land, the add-on keeps the
-- time that the flight took, and shows that time from then on.
--
-- The box is the only frame with an OnUpdate script. It is shown from the
-- click on a destination to the landing, so nothing runs at other times.

local _, ns = ...
local Core, Data = ns.Core, ns.Data

local floor = math.floor

local TAG = "|cff66ccffTouchdown|r: "
local Y = -100               -- the box, from the top of the screen
local PAD_X, HEIGHT = 10, 22
local TICK = 0.1             -- seconds between two looks at the flight
local GIVE_UP = 5            -- seconds to wait for a flight that does not start

-- The open flight map: destination name -> slot, slot -> flight point ID,
-- and the ID of the flight point where the player is.
local slots, ids = {}, {}
local here, open
local hops = {}              -- scratch: the keys of the hops of one route
local times                  -- TouchdownDB.times: key -> measured seconds

local box, back, label
-- The flight: destination, time and whether it is a measured one, and the
-- key to keep the measured time with (nil: do not keep it).
local name, total, exact, key
-- `flown`: seconds in the air before the add-on saw the flight (after a
-- reload). `asked` and `start`: game times of the click and of the takeoff.
-- `shown`: the whole second that the text shows.
local flown, asked, start, shown, wait

--- The time of the flight to `slot`, and true if it is a measured one. The
--- game knows the route of the destination under the cursor.
local function Route(slot)
  local to = ids[slot]
  if not (here and to) then return nil end
  local count = GetNumRoutes(slot)
  if type(count) ~= "number" or count > 64 then count = 0 end
  for i = 1, count do
    local a, b = ids[TaxiGetNodeSlot(slot, i, true)], ids[TaxiGetNodeSlot(slot, i, false)]
    hops[i] = a and b and Core.Key(a, b) or 0
  end
  return Core.Time(Core.Key(here, to), hops, count, times, Data)
end

local function ReadMap()
  wipe(slots)
  wipe(ids)
  here = nil
  local nodes = C_TaxiMap.GetAllTaxiNodes(GetTaxiMapID())
  if type(nodes) ~= "table" then return end
  local state = Enum.FlightPathState
  for _, node in ipairs(nodes) do
    ids[node.slotIndex] = node.nodeID
    if node.state == state.Current then
      here = node.nodeID
    elseif node.state == state.Reachable then
      slots[node.name] = node.slotIndex
    end
  end
end

--- Runs when the game shows a tooltip. The first line of the tooltip of a
--- destination is its name.
local function OnTooltip(tooltip)
  if not open then return end
  local first = GameTooltipTextLeft1:GetText()
  -- The client hides some texts in combat ("secret" values). A secret value
  -- as a table key is an error.
  if issecretvalue and issecretvalue(first) then return end
  local slot = slots[first]
  if not slot then return end
  local seconds, sure = Route(slot)
  if not seconds then return end
  tooltip:AddLine(Core.Line(seconds, sure))
  tooltip:Show() -- the tooltip gets its new size
end

--- Starts the wait for a flight that is `seconds` in the air.
local function Watch(seconds)
  flown, asked, start, shown, wait = seconds, GetTime(), nil, nil, TICK
  label:SetText("")
  back:Hide()
  box:Show()
end

--- Runs after the player clicks a destination.
local function OnTake(slot)
  local to = ids[slot]
  name = TaxiNodeName(slot)
  if type(name) ~= "string" then name = "" end
  total, exact = Route(slot)
  key = here and to and Core.Key(here, to) or nil
  Watch(0)
end

local function OnUpdate(self, elapsed)
  wait = wait + elapsed
  if wait < TICK then return end
  wait = 0
  local now = GetTime()
  if UnitOnTaxi("player") then
    if not start then
      start = now - flown
      -- A reload in flight continues from this.
      if flown == 0 then TouchdownDB.flight = { name = name, total = total, exact = exact, at = time() } end
      back:Show()
    end
    local whole = floor(now - start)
    if whole == shown then return end
    shown = whole
    label:SetText(Core.Countdown(name, total, whole, exact))
    self:SetSize(label:GetStringWidth() + 2 * PAD_X, HEIGHT)
  elseif start or now - asked > GIVE_UP then
    -- Landed, or the flight did not start.
    local seconds = start and key and Core.Learn(now - start)
    if seconds then times[key] = seconds end
    TouchdownDB.flight = nil
    self:Hide()
  end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
  if event == "TAXIMAP_OPENED" then
    open = true
    ReadMap()
    return
  elseif event == "TAXIMAP_CLOSED" then
    open = false
    return
  end
  self:UnregisterEvent(event)
  if not (type(C_TaxiMap) == "table" and C_TaxiMap.GetAllTaxiNodes and GetTaxiMapID and GetNumRoutes
      and TaxiGetNodeSlot and TakeTaxiNode and type(GameTooltip) == "table") then
    print(TAG .. "cannot find the flight map of the game. It shows no flight times.")
    return
  end
  if type(TouchdownDB) ~= "table" then TouchdownDB = {} end
  if type(TouchdownDB.times) ~= "table" then TouchdownDB.times = {} end
  times = TouchdownDB.times

  box = CreateFrame("Frame", nil, UIParent)
  box:Hide()
  box:SetPoint("TOP", UIParent, "TOP", 0, Y)
  box:SetSize(1, HEIGHT)
  back = box:CreateTexture(nil, "BACKGROUND")
  back:SetAllPoints(box)
  back:SetColorTexture(0, 0, 0, 0.6)
  label = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  label:SetPoint("CENTER", box, "CENTER", 0, 0)
  box:SetScript("OnUpdate", OnUpdate)

  GameTooltip:HookScript("OnShow", OnTooltip)
  hooksecurefunc("TakeTaxiNode", OnTake)
  -- A flight that the player stops early is not the full flight.
  if TaxiRequestEarlyLanding then
    hooksecurefunc("TaxiRequestEarlyLanding", function() key = nil end)
  end
  self:RegisterEvent("TAXIMAP_OPENED")
  self:RegisterEvent("TAXIMAP_CLOSED")

  -- A reload or a login in flight: continue the countdown.
  local saved = TouchdownDB.flight
  local seconds = Core.Resume(saved, time())
  if seconds then
    name, total, exact, key = saved.name, saved.total, saved.exact == true, nil
    Watch(seconds)
  else
    TouchdownDB.flight = nil
  end
end)
