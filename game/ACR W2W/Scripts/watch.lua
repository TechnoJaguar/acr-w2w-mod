-- A stopwatch, for the log: when the picture stands still for a moment, was it this mod, and which part of it? And what had just happened.
-- After a standstill the game's clock is one picture late, while the car's physics has driven on: for that one picture nothing fits together, so it is left out.
local W = { log = print, LONG = 0.1, PART = 0.02, STEP = 0.05 }
local parts, did, over, began, usual, told, missed, left, wait = {}, {}, nil, 0, nil, -100, 0, false, nil
local function ms(s) return string.format("%d ms", math.floor(s * 1000 + 0.5)) end
local function list(t, n) local s = {}; for i = 1, math.min(n, #t) do s[i] = t[i] end; if #t > n then s[#s + 1] = "and " .. #t - n .. " more" end; return table.concat(s, ", ") end
local function say(t, s) if t - told < 1 and t >= told then missed = missed + 1; return end; W.log(s .. (missed > 0 and string.format(" (%d more like this not told)", missed) or "")); told = t; missed = 0 end
function W.did(what) if #did < 40 then did[#did + 1] = what end end -- in this picture: only told when the next one is late
function W.took(what, s) if s >= W.PART then parts[#parts + 1] = what .. " " .. ms(s) end end
function W.time(what, f, ...) local t = os.clock(); local r = table.pack(f(...)); W.took(what, os.clock() - t); return table.unpack(r, 1, r.n) end -- one call into the game, timed: gives what it gives, and fails when it fails
-- At the start of every picture. t: the PC's clock, now: the game's, racing: on the stage and not paused. True: leave this picture out
function W.start(t, now, racing)
    local out = over and t - over; began = t; parts = {}
    if wait then local w = wait; wait = nil; if racing then say(t, string.format("the game stood still for %s, outside of this mod; its clock went on by %s, and by %s one picture later; just before: %s", ms(w[1]), ms(w[2]), ms(now - w[3]), w[4])) end end
    local late = false; if out and out >= 0 and out < 20 then
        late = racing and out > W.LONG and out > 3 * (usual or 0.02) and not left
        if late then wait = { out, now - (W.now or now), now, #did > 0 and list(did, 8) or "nothing of ours" } end; if out < 1 and not late then usual = (usual or out) + (out - (usual or out)) * 0.05 end
    end
    W.now = now; did = {}; left = late; return late
end
function W.stop(t, racing) -- and at its end
    if racing and t - began >= W.STEP then say(t, string.format("the mod took %s for one picture: %s", ms(t - began), #parts > 0 and list(parts, 8) or "no part of it alone took long") .. (#did > 0 and "; in it: " .. list(did, 8) or "")) end; over = t
end
return W
