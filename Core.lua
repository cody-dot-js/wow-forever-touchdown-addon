-- Touchdown: the pure core.
--
-- Each function here gives the same result for the same arguments. No function
-- reads the game API, a frame, or saved state, so tests/core_test.lua can call
-- them without the game. Touchdown.lua holds all effects.

local _, ns = ...

local Core = {}
ns.Core = Core

local floor, format = math.floor, string.format

-- The shortest and the longest flight that the add-on believes, in seconds.
local MIN, MAX = 5, 3600

--- The key of the flight between two flight points, by their IDs.
function Core.Key(from, to)
  return from * 65536 + to
end

--- Seconds as "m:ss".
function Core.Clock(seconds)
  if type(seconds) ~= "number" or seconds < 0 then seconds = 0 end
  seconds = floor(seconds)
  return format("%d:%02d", floor(seconds / 60), seconds % 60)
end

local function Known(seconds)
  return type(seconds) == "number" and seconds > 0
end

--- The time of a flight, in seconds, and true if the time is a measured one.
--- `key` is the flight from start to end. `hops` holds the keys of the
--- `count` direct flights on its route. `learned` holds measured times and
--- `data` holds estimates, each by key. A measured time for the full flight
--- wins. If not, the result is the sum of the hops, and an estimate. Returns
--- nil if a hop has no time.
function Core.Time(key, hops, count, learned, data)
  local seconds = learned[key]
  if Known(seconds) then return seconds, true end
  if count < 1 then return nil end
  local sum = 0
  for i = 1, count do
    local hop = hops[i]
    seconds = learned[hop]
    if not Known(seconds) then seconds = data[hop] end
    if not Known(seconds) then return nil end
    sum = sum + seconds
  end
  return sum, false
end

local function Mark(exact)
  -- The game font draws "~" at the top of the line, as an accent. "≈"
  -- sits at the middle of the digits.
  return exact and "" or "≈"
end

--- The tooltip line for a flight: "Flight time: 3:17". An estimate has "≈".
function Core.Line(seconds, exact)
  return "Flight time: |cffffffff" .. Mark(exact) .. Core.Clock(seconds) .. "|r"
end

--- The text in flight, `elapsed` seconds after the start: the destination
--- and the time that remains. With no `total`, the time so far: "+0:42".
function Core.Countdown(name, total, elapsed, exact)
  if not Known(total) then return name .. "  +" .. Core.Clock(elapsed) end
  return name .. "  " .. Mark(exact) .. Core.Clock(total - elapsed)
end

--- The time to keep for a flight that took `elapsed` seconds, or nil for a
--- time that cannot be a flight.
function Core.Learn(elapsed)
  if type(elapsed) ~= "number" or elapsed < MIN or elapsed > MAX then return nil end
  return floor(elapsed + 0.5)
end

--- The seconds already flown of the saved flight `saved`, at the clock time
--- `now`, or nil if `saved` is not a flight that can still be in the air.
function Core.Resume(saved, now)
  if type(saved) ~= "table" or type(saved.name) ~= "string" or type(saved.at) ~= "number" then return nil end
  if saved.total ~= nil and not Known(saved.total) then return nil end
  local flown = now - saved.at
  if flown < 0 or flown > (saved.total or MAX) + 60 then return nil end
  return flown
end
