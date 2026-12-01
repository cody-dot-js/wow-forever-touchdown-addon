-- Checks the generated Data.lua: each entry is a flight between two
-- different flight points, with a time that a flight can have.

local H = dofile("tests/helpers.lua")
local eq = H.eq
local ns = H.Load({ "Data.lua", "Core.lua" })
local Data, Key = ns.Data, ns.Core.Key

local count = 0
for key, seconds in pairs(Data) do
  count = count + 1
  local from, to = math.floor(key / 65536), key % 65536
  local what = "flight " .. tostring(key)
  assert(type(key) == "number" and key % 1 == 0, what .. ": the key is not a whole number")
  assert(from > 0 and to > 0 and from ~= to, what .. ": not two different flight points")
  eq(Key(from, to), key, what .. ": key from its flight points")
  assert(type(seconds) == "number" and seconds % 1 == 0, what .. ": the time is not a whole number")
  assert(seconds >= 5 and seconds <= 3600, what .. ": a time of " .. seconds .. " s")
end
assert(count >= 200, "only " .. count .. " flights")

-- Stormwind (2) and Ironforge (6): a flight of some minutes, each way.
for _, key in ipairs({ Key(2, 6), Key(6, 2) }) do
  local seconds = Data[key]
  assert(seconds and seconds > 120 and seconds < 360, "Stormwind and Ironforge: " .. tostring(seconds) .. " s")
end
