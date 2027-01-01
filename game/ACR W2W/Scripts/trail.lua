-- What the mod is doing right now, in one short line on the disk. When the game crashes, that line is still there, and the next start writes it into the log:
-- it says whether the crash fell into this mod's work at all, and at which step. Nothing in Lua can catch such a crash, and the game's own report doesn't name a mod.
local T = { LONG = 60, FINE = 15 }
local file, on, till = nil, false, 0
local function put(s) if file then file:seek("set", 0); file:write(s:sub(1, T.LONG) .. string.rep(" ", T.LONG - #s) .. "\n"); file:flush() end end
function T.open(path) -- gives the step at which the last game broke off, if it did so within our work
    local f, was = io.open(path, "rb"), nil; if f then was = f:read("l"); f:close(); was = was and was:gsub("%s+$", "") end
    if file then file:close() end; on = false; file = io.open(path, "wb"); put("-"); if was and was ~= "" and was ~= "-" then return was end
end
function T.enter() on = true; put("start of a picture") end -- at the start of every picture, and
function T.leave() on = false; put("-") end -- at its end
function T.car(t) till = t + T.FINE end -- a car is being made: from now on every step is written down, for a few seconds
function T.mark(s) if on and os.clock() < till then put(s) end end
return T
