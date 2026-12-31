-- The very lines of main.lua that write in the log that your own car was moved: what is a jump, who did it, and that plain driving says nothing.
local f = assert(io.open(arg[1] .. "/main.lua", "rb")); local src = f:read("a"):gsub("\r\n", "\n"); f:close(); local part = assert(src:match("\n(function own%.push.-)\nlocal function my_lamps"), "the part of main.lua about jumps isn't where it was")
local bad = 0; local function is(good, what) print((good and "ok   " or "FAIL ") .. "jump: " .. what); if not good then bad = bad + 1 end end
local said, own, contact, given; function log(s) said[#said + 1] = s end
local function start() said = {}; own = {}; given = 0; contact = { push = function(_, _, x) given = given + x; return "back" end }; assert(load("local own, contact = ...\n" .. part))(own, contact) end
local function car(t, y, v, yaw) return { t = t, x = 0, y = y, z = 0, yaw = yaw or 0, rx = 0, ry = v } end
local function go(a, b, others) own.jump(a, b, 60000, 10000, others or {}, 250) end
local function has(s) return #said == 1 and said[1]:find(s, 1, true) ~= nil end
for _, fps in ipairs({ 200, 60, 21, 5 }) do start(); local v = 6000; local y = 0; for i = 1, 300 do local a = car(i / fps, y, v); y = y + v / fps; go(a, car((i + 1) / fps, y, v)) end; is(#said == 0, "216 km/h at " .. fps .. " pictures a second is no jump") end
start(); local v, y, t = 5000, 0, 0; while v > 0 do local a = car(t, y, v); y = y + v / 21; v = v - 1300 / 21; t = t + 1 / 21; go(a, car(t, y, v)) end; is(#said == 0, "nor is hard braking")
start(); go(car(1, 0, 3000), car(1.05, 700, 3000)); is(#said == 0, "nor is a hitch in which the game catches up")
start(); is(contact.push(nil, car(9, 0, 1500), 300, 400) == "back" and given == 300, "a push still gets to the car"); contact.push(nil, car(9.5, 0, 1500), 10, 0)
said = {}; own.shove = nil; go(car(10, 0, 1500), car(10.05, -900, 0), { { pos = { X = 0, Y = 420 } }, { pos = { X = 0, Y = 100 }, gone = true } })
is(has("leapt, moved by the game: 9.0 m"), "put back 9 m, which nothing told of so far"); is(has("other car was 4.2 m away"), "how near the other was"); is(has("pushed by 18 km/h 1.05 s before"), "the hardest push before it"); is(has("54 to 0 km/h, in 50 ms, at 0.500 km, 2.5 m from the middle"), "how fast and where")
go(car(10.05, -900, 0), car(10.1, 900, 0)); is(#said == 1, "one line a second at most"); go(car(12, 0, 0), car(12.05, 900, 0)); is(#said == 2 and said[2]:find("no push", 1, true) and said[2]:find("no other car", 1, true), "an old push and nobody near")
start(); own.put = { 5, "the mod, by your key for it" }; go(car(5, 0, 0), car(5.05, 900, 0)); is(has("moved by the mod, by your key"), "the mod itself did it"); go(car(6.1, 0, 0), car(6.15, 900, 0)); is(#said == 2 and said[2]:find("by the game", 1, true), "and what comes after it is not the mod's")
start(); go(car(1, 0, 100, 170), car(1.05, 0, 0, -100)); is(has("was turned round"), "turned round on the spot"); start(); go(car(1, 0, 2000), car(1.05, 20, 100)); is(has("stopped dead"), "stopped dead against something")
start(); local a = car(1, 0, 1000); contact.push(nil, a, 0, 100); contact.push(nil, car(1.01, 0, 1000), 0, 100); go(a, car(1.02, 20, 1000)); go(car(1.02, 20, 1000), car(1.04, 42, 1100)); is(#said == 0, "a push isn't told of before the game has taken it"); go(car(1.04, 42, 1100), car(1.06, 65, 1190)); is(has("should get 7.2 km/h that way and got 6.8, it was at 36 km/h"), "what the game made of a push")
contact.push(nil, car(1.1, 0, 1000), 0, 300); for i = 1, 5 do go(car(1.1 + i / 50, i * 20, 1000), car(1.12 + i / 50, i * 20 + 20, 1000)) end; is(#said == 1, "once a second at most"); start(); contact.push(nil, car(1, 0, 1000), 0, 30); for i = 1, 5 do go(car(1 + i / 50, i * 20, 1000), car(1.02 + i / 50, i * 20 + 20, 1000)) end; is(#said == 0, "leaning on each other says nothing")
-- Another car that leaps: said once, whole metres or not (RC3 stumbled over the half ones), and the news still goes in
local leap = assert(src:match("\n(function own%.leap.-)\n%-%- For the log"), "own.leap isn't where it was"); start(); assert(load("local own = ...\n" .. leap))(own)
local function news(seq, t, x) return { seq = seq, t = t, x = x, y = 0, vx = 0, vy = 0, s = x } end
local o = { id = 3, motion = { last = news(1, 1, 0) } }; own.leap(o, news(2, 1.05, 10966.4), 5); is(has("the car of player 3 leapt 110 m, from 0.00 to 0.11 km, 0.1 s after"), "another car leaps, in broken metres")
own.leap(o, news(2, 1.05, 10966.4), 5.1); own.leap(o, news(1, 1, 5000), 7); own.leap(o, news(3, 1.1, 900), 7); is(#said == 1, "once a second, and only for real leaps")
 -- places where the game puts cars back
start(); function ok(b) return b ~= nil end; local function box(x) return { K2_GetComponentLocation = function() return { X = x, Y = 0 } end } end; function FindAllOf(k) return k == "CrowdCharacterRespawnBoxComponent" and { box(5000), box(300) } or nil end; go(car(1, 0, 0), car(1.05, 900, 0)); is(has("CrowdCharacterRespawnBoxComponent 2, nearest 3.0 m; RespawnBoxComponent 0; RespawnPlanes 0"), "how near the crowd's places were")
start(); own.put = { 1, "the mod" }; go(car(1, 0, 0), car(1.05, 900, 0)); is(#said == 1 and not said[1]:find("Crowd", 1, true), "not looked for when the mod did it")
assert(bad == 0, bad .. " failed")
