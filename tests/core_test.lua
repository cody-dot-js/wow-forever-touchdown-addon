-- Checks the pure functions of Core.lua.

local H = dofile("tests/helpers.lua")
local eq = H.eq
local Core = H.Load({ "Core.lua" }).Core
local Key = Core.Key

-- Key: each pair of flight points has its own key, and the direction counts.
eq(Key(2, 6), 2 * 65536 + 6, "key of 2 -> 6")
assert(Key(2, 6) ~= Key(6, 2), "the two directions have different keys")
assert(Key(1, 65535) ~= Key(2, 0), "keys of different pairs")

-- Clock
eq(Core.Clock(0), "0:00", "0 seconds")
eq(Core.Clock(9), "0:09", "9 seconds")
eq(Core.Clock(60), "1:00", "60 seconds")
eq(Core.Clock(197), "3:17", "197 seconds")
eq(Core.Clock(3599), "59:59", "3599 seconds")
eq(Core.Clock(725.9), "12:05", "a part of a second")
eq(Core.Clock(-3), "0:00", "less than 0")
eq(Core.Clock(nil), "0:00", "no number")

-- Time: (key, hops, count, learned, data) -> seconds, exact
local data = { [Key(2, 6)] = 240, [Key(6, 7)] = 100 }
local function Time(key, hops, learned)
  return Core.Time(key, hops, #hops, learned or {}, data)
end
local seconds, exact = Time(Key(2, 6), { Key(2, 6) })
eq(seconds, 240, "direct flight, from the data")
eq(exact, false, "a time from the data is an estimate")
seconds, exact = Time(Key(2, 7), { Key(2, 6), Key(6, 7) })
eq(seconds, 340, "two hops, from the data")
eq(exact, false, "a sum of hops is an estimate")
seconds, exact = Time(Key(2, 6), { Key(2, 6) }, { [Key(2, 6)] = 200 })
eq(seconds, 200, "direct flight, measured")
eq(exact, true, "a measured time is exact")
seconds, exact = Time(Key(2, 7), { Key(2, 6), Key(6, 7) }, { [Key(2, 6)] = 200 })
eq(seconds, 300, "two hops, one of them measured")
eq(exact, false, "a sum with a measured hop is an estimate")
seconds, exact = Time(Key(2, 7), { Key(2, 6), Key(6, 7) }, { [Key(2, 7)] = 290, [Key(2, 6)] = 200 })
eq(seconds, 290, "the measured time of the full flight wins")
eq(exact, true, "the measured time of the full flight is exact")
eq(Time(Key(2, 9), { Key(2, 6), Key(6, 9) }), nil, "a hop with no time")
eq(Time(Key(2, 9), { Key(2, 6), 0 }), nil, "a hop that the game did not give")
eq(Time(Key(2, 6), {}), nil, "no hops")
eq(Time(Key(2, 6), {}, { [Key(2, 6)] = 200 }), 200, "no hops, but a measured time")
eq(Time(Key(2, 6), { Key(2, 6) }, { [Key(2, 6)] = "200" }), 240, "a measured time that is not a number")
eq(Time(Key(2, 6), { Key(2, 6) }, { [Key(2, 6)] = -4 }), 240, "a measured time below 0")
-- Only the first `count` hops count: the scratch table can hold old hops.
eq(Core.Time(Key(2, 6), { Key(2, 6), Key(6, 7) }, 1, {}, data), 240, "count of 1 with 2 hops in the table")

-- Line
eq(Core.Line(197, true), "Flight time: |cffffffff3:17|r", "a measured time")
eq(Core.Line(197, false), "Flight time: |cffffffff≈3:17|r", "an estimate")

-- Countdown: (name, total, elapsed, exact)
eq(Core.Countdown("Ironforge", 197, 0, true), "Ironforge  3:17", "at the start")
eq(Core.Countdown("Ironforge", 197, 60, true), "Ironforge  2:17", "after a minute")
eq(Core.Countdown("Ironforge", 197, 60, false), "Ironforge  ≈2:17", "an estimate")
eq(Core.Countdown("Ironforge", 197, 197, true), "Ironforge  0:00", "at the end")
eq(Core.Countdown("Ironforge", 197, 230, false), "Ironforge  ≈0:00", "a flight longer than its estimate")
eq(Core.Countdown("Ironforge", nil, 42, false), "Ironforge  +0:42", "no time: the time so far")

-- Learn
eq(Core.Learn(199.6), 200, "rounds up")
eq(Core.Learn(199.4), 199, "rounds down")
eq(Core.Learn(5), 5, "the shortest flight")
eq(Core.Learn(4.9), nil, "too short for a flight")
eq(Core.Learn(3600), 3600, "the longest flight")
eq(Core.Learn(3600.5), nil, "too long for a flight")
eq(Core.Learn("200"), nil, "not a number")

-- Resume: (saved, now) -> seconds already flown
eq(Core.Resume({ name = "Ironforge", total = 240, at = 1000 }, 1060), 60, "a flight of 240 s, 60 s ago")
eq(Core.Resume({ name = "Ironforge", total = 240, at = 1000 }, 1300), 300, "landing can be 60 s late")
eq(Core.Resume({ name = "Ironforge", total = 240, at = 1000 }, 1301), nil, "the flight is over")
eq(Core.Resume({ name = "Ironforge", total = 240, at = 1000 }, 990), nil, "a start in the future")
eq(Core.Resume({ name = "Ironforge", at = 1000 }, 1060), 60, "a flight with no time")
eq(Core.Resume({ name = "Ironforge", at = 1000 }, 4661), nil, "a flight with no time, more than an hour ago")
eq(Core.Resume({ name = "Ironforge", total = "240", at = 1000 }, 1060), nil, "a time that is not a number")
eq(Core.Resume({ total = 240, at = 1000 }, 1060), nil, "no name")
eq(Core.Resume({ name = "Ironforge", total = 240 }, 1060), nil, "no start")
eq(Core.Resume(nil, 1060), nil, "nothing saved")
eq(Core.Resume("junk", 1060), nil, "not a table")
