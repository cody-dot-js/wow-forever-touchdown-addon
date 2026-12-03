-- Runs the full add-on on a fake game API and checks what a player sees:
-- the tooltip of a destination and the countdown box.

local H = dofile("tests/helpers.lua")
local Fake = dofile("tests/fake_game.lua")
local eq = H.eq

local IRONFORGE, MENETHIL, CAMP = "Ironforge, Dun Morogh", "Menethil Harbor, Wetlands", "New Camp"

--- Runs one case in a fresh game: installs the fake, loads the add-on with
--- two estimates (Stormwind to Ironforge 240 s, Ironforge to Menethil
--- 100 s), and logs in at Stormwind. `options.before` runs before the login.
local function Case(name, options, body)
  options = options or {}
  Fake.Install(options)
  local ok, message = xpcall(function()
    local ns = H.Load(H.TocFiles())
    local Key = ns.Core.Key
    for key in pairs(ns.Data) do ns.Data[key] = nil end
    ns.Data[Key(2, 6)], ns.Data[Key(6, 7)] = 240, 100
    if options.before then options.before(Key) end
    Fake.Event("PLAYER_LOGIN")
    body(Key)
  end, debug.traceback)
  Fake.Uninstall()
  if not ok then error(name .. ": " .. message, 0) end
end

Case("the tooltip of a destination shows the time of the flight", nil, function()
  Fake.Open()
  eq(Fake.Hover(IRONFORGE), "Flight time: |cffffffff≈4:00|r", "a direct flight")
  eq(Fake.Hover(MENETHIL), "Flight time: |cffffffff≈5:40|r", "a flight of two hops")
  eq(Fake.Hover(IRONFORGE), "Flight time: |cffffffff≈4:00|r", "the direct flight again")
end)

Case("a flight point with no flight or no time keeps its tooltip", {
  -- A measured time is not a reason to show a flight that you cannot take.
  before = function(Key) TouchdownDB = { times = { [Key(2, 4)] = 80, [Key(2, 2)] = 80 } } end,
}, function()
  Fake.Open()
  eq(Fake.Hover("Stormwind, Elwynn"), "", "the flight point where you are")
  eq(Fake.Hover("Sentinel Hill, Westfall"), "", "a flight point that you cannot reach")
  eq(Fake.Hover(CAMP), "", "a flight with no estimate")
end)

Case("other tooltips keep their lines", nil, function()
  eq(Fake.Tooltip(IRONFORGE), "", "a tooltip before the flight map opened")
  Fake.Open()
  eq(Fake.Tooltip("Hearthstone"), "", "a tooltip that is not a flight point")
  Fake.Close()
  eq(Fake.Tooltip(IRONFORGE), "", "a tooltip after the flight map closed")
end)

Case("a tooltip with a text that the client hides keeps its lines", nil, function()
  Fake.Open()
  Fake.secret = IRONFORGE
  eq(Fake.Hover(IRONFORGE), "", "a secret first line")
  Fake.secret = nil
  eq(Fake.Hover(IRONFORGE), "Flight time: |cffffffff≈4:00|r", "the same line when the client shows it")
end)

Case("the box counts down in flight and goes away on landing", nil, function()
  Fake.Open()
  eq(Fake.Countdown(), "", "box on the flight map")
  Fake.Take(IRONFORGE)
  eq(Fake.Countdown(), IRONFORGE .. "  ≈4:00", "at takeoff")
  Fake.Advance(10)
  eq(Fake.Countdown(), IRONFORGE .. "  ≈3:50", "after 10 s")
  Fake.Advance(170)
  eq(Fake.Countdown(), IRONFORGE .. "  ≈1:00", "after 180 s")
  Fake.Advance(80)
  eq(Fake.Countdown(), IRONFORGE .. "  ≈0:00", "a flight longer than its estimate")
  Fake.Land()
  eq(Fake.Countdown(), "", "after the landing")
  eq(Fake.Box().shown, false, "the box is shown after the landing")
end)

Case("the box is at the top of the screen, and as wide as its text", nil, function()
  Fake.Open()
  Fake.Take(IRONFORGE)
  local box = Fake.Box()
  eq(box.parent, Fake.screen, "parent of the box")
  eq(box.point[1] .. " " .. box.point[3], "TOP TOP", "anchor")
  eq(box.width, 7 * #(IRONFORGE .. "  ≈4:00") + 20, "width of the box")
end)

Case("a flight teaches its time: the next tooltip and countdown are exact", nil, function(Key)
  Fake.Open()
  Fake.Take(IRONFORGE)
  Fake.Advance(199.75)
  Fake.Land() -- 200 s after takeoff
  eq(TouchdownDB.times[Key(2, 6)], 200, "the saved time of the flight")
  Fake.Open()
  eq(Fake.Hover(IRONFORGE), "Flight time: |cffffffff3:20|r", "tooltip after the flight")
  eq(Fake.Hover(MENETHIL), "Flight time: |cffffffff≈5:00|r", "a route with that flight as a hop")
  Fake.Take(IRONFORGE)
  eq(Fake.Countdown(), IRONFORGE .. "  3:20", "countdown of the same flight")
end)

Case("a flight with no estimate counts up, then has a time", nil, function(Key)
  Fake.Open()
  Fake.Take(CAMP)
  eq(Fake.Countdown(), CAMP .. "  +0:00", "at takeoff")
  Fake.Advance(42)
  eq(Fake.Countdown(), CAMP .. "  +0:42", "after 42 s")
  Fake.Advance(47.75)
  Fake.Land() -- 90 s after takeoff
  eq(TouchdownDB.times[Key(2, 900)], 90, "the saved time of the flight")
  Fake.Open()
  eq(Fake.Hover(CAMP), "Flight time: |cffffffff1:30|r", "tooltip after the flight")
end)

Case("a flight that does not start shows no box and stops the work", nil, function()
  Fake.broke = true
  Fake.Open()
  Fake.Take(IRONFORGE)
  eq(Fake.Countdown(), "", "box after the click")
  eq(Fake.Box().shown, true, "the add-on waits for the takeoff")
  Fake.Advance(6)
  eq(Fake.Box().shown, false, "the add-on waits after 5 s")
  eq(Fake.Countdown(), "", "box after 6 s")
  eq(next(TouchdownDB.times), nil, "saved times")
end)

Case("the add-on does no work that it does not need", nil, function()
  Fake.Advance(5)
  Fake.Open()
  Fake.Advance(5)
  eq(Fake.writes, 0, "text writes with no flight")
  eq(Fake.Box().shown, false, "the box runs with no flight")
  Fake.Take(IRONFORGE)
  local writes = Fake.writes
  Fake.Advance(10)
  eq(Fake.writes - writes, 10, "text writes in 10 s of flight")
end)

Case("a reload in flight continues the countdown and saves no time", {
  before = function()
    TouchdownDB = { times = {}, flight = { name = IRONFORGE, total = 240, exact = false, at = Fake.epoch - 60 } }
    Fake.onTaxi = true
  end,
}, function()
  Fake.Advance(0.25)
  eq(Fake.Countdown(), IRONFORGE .. "  ≈3:00", "60 s after takeoff")
  Fake.Advance(30)
  eq(Fake.Countdown(), IRONFORGE .. "  ≈2:30", "90 s after takeoff")
  Fake.Land()
  eq(Fake.Countdown(), "", "after the landing")
  eq(next(TouchdownDB.times), nil, "saved times")
  eq(TouchdownDB.flight, nil, "the saved flight after the landing")
end)

Case("a flight is saved at takeoff for a reload, with its start time", nil, function()
  Fake.Open()
  Fake.Take(IRONFORGE)
  local saved = TouchdownDB.flight
  eq(saved.name, IRONFORGE, "saved destination")
  eq(saved.total, 240, "saved time")
  eq(saved.exact, false, "saved estimate mark")
  eq(saved.at, Fake.epoch, "saved start")
  Fake.Land()
  eq(TouchdownDB.flight, nil, "the saved flight after the landing")
end)

Case("a saved flight is dropped at a login on the ground", {
  before = function()
    TouchdownDB = { times = {}, flight = { name = IRONFORGE, total = 240, exact = false, at = Fake.epoch - 60 } }
  end,
}, function()
  Fake.Advance(6)
  eq(Fake.Countdown(), "", "box on the ground")
  eq(TouchdownDB.flight, nil, "the saved flight")
  eq(Fake.Box().shown, false, "the box runs on the ground")
end)

Case("a flight that the player stops early saves no time", { early = true }, function()
  Fake.Open()
  Fake.Take(MENETHIL)
  eq(Fake.Countdown(), MENETHIL .. "  ≈5:40", "at takeoff")
  Fake.Advance(100)
  TaxiRequestEarlyLanding()
  Fake.Advance(100)
  Fake.Land()
  eq(next(TouchdownDB.times), nil, "saved times")
end)

Case("bad saved data gives no error and no wrong time", {
  before = function(Key)
    TouchdownDB = { times = { [Key(2, 6)] = "soon" }, flight = "junk" }
  end,
}, function(Key)
  Fake.Open()
  eq(Fake.Hover(IRONFORGE), "Flight time: |cffffffff≈4:00|r", "tooltip with a saved time that is not a number")
  Fake.Take(IRONFORGE)
  Fake.Advance(199.75)
  Fake.Land()
  eq(TouchdownDB.times[Key(2, 6)], 200, "the bad time is replaced")
end)

Case("saved data that is not a table is replaced", {
  before = function() TouchdownDB = "junk" end,
}, function()
  Fake.Open()
  eq(Fake.Hover(IRONFORGE), "Flight time: |cffffffff≈4:00|r", "tooltip")
  eq(type(TouchdownDB.times), "table", "the saved times")
end)

Case("a client with no flight map API gives one chat line and no error", { noTaxi = true }, function()
  eq(#Fake.chat, 1, "chat lines")
  assert(Fake.chat[1]:find("cannot find the flight map", 1, true), "the chat line, got: " .. Fake.chat[1])
  Fake.Advance(1)
  eq(Fake.Box(), nil, "box")
  eq(Fake.Tooltip(IRONFORGE), "", "tooltip")
end)
