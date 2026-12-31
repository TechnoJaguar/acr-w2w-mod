-- Where another player's car is right now. What arrives is a little old, so it is driven on from there: with its speed, its acceleration and
-- its turning. When the next news says it was a bit different, the car glides over instead of jumping.
-- And what a hit from your car does to it is shown at once (`M.kick`, contact.lua): their own news about it is still on its way.
local M = { GLIDE = 0.10, AHEAD = 0.30, LONG = 0.50, FADE = 0.50, JUMP = 1500, SKEW = 0.02, WAIT = 0.25, BIG = 120, FELT = 60 } -- after LONG seconds without news the car rolls out within FADE seconds, instead of stopping dead
local function turn(a) return (a + 180) % 360 - 180 end
local KEYS = { "x", "y", "z", "pitch", "yaw", "roll" }

-- s: seq t x y z pitch yaw roll vx vy vz ax ay yr (cm, degrees, seconds); returns a new table for the moment t. With its acceleration and turning up to AHEAD, then on at that speed up to LONG, then it rolls out
function M.ahead(s, t)
    local d = math.max(-0.1, math.min(M.AHEAD, t - s.t)); local h = 0.5 * d * d; local late = math.max(0, t - s.t - M.AHEAD); local even = math.min(M.LONG - M.AHEAD, late); local over = math.max(0, math.min(M.FADE, t - s.t - M.LONG)); local left = 1 - over / M.FADE; local more = even + over * (1 + left) / 2
    local vx, vy = s.vx + s.ax * d, s.vy + s.ay * d; return { x = s.x + s.vx * d + s.ax * h + vx * more, y = s.y + s.vy * d + s.ay * h + vy * more, z = s.z + s.vz * (d + more), pitch = s.pitch, yaw = s.yaw + s.yr * (d + even), roll = s.roll, vx = vx * left, vy = vy * left, vz = s.vz * left, yr = s.yr * left }
end

-- The game's physics has a clock of its own: from one picture to the next your car has driven a few ms more or less than the picture took, at 100 km/h 10 to 40 cm. Your view goes
-- with it, so a car beside you, shown where it is at the time of the picture, seemed to jump to and fro. This tells how far your car is ahead of the picture's time (s): the others
-- are shown at that moment. x, y: how far it went; vx, vy: how fast it was meanwhile (cm/s)
function M.beat(e, x, y, vx, vy, dt)
    local v2 = vx * vx + vy * vy; local d = v2 > 90000 and (x * vx + y * vy) / v2 - dt or 0; if math.abs(d) > 0.03 then d = 0 end; return math.max(-0.03, math.min(0.03, (e + d) * math.exp(-dt / 0.3)))
end

-- side: how far the car is shown beside where it is reckoned to be, so that it never stands in yours. kicks: { t, vx, vy, yr }
function M.new() return { off = { x = 0, y = 0, z = 0, pitch = 0, yaw = 0, roll = 0 }, side = { 0, 0 }, kicks = {}, past = {}, count = 0 } end

function M.kick(o, now, vx, vy, yr) -- your car has just given it this much speed (cm/s, degrees/s)
    local k = o.kicks; local l = k[#k]; if l and now - l[1] < 0.02 then l[2] = l[2] + vx; l[3] = l[3] + vy; l[4] = l[4] + yr elseif #k < 24 then k[#k + 1] = { now, vx, vy, yr } end
end
local function kicked(o, p, now) for _, k in ipairs(o.kicks) do local d = math.max(0, math.min(0.4, now - k[1])); p.x = p.x + k[2] * d; p.y = p.y + k[3] * d; p.yaw = p.yaw + k[4] * d; p.vx = p.vx + k[2]; p.vy = p.vy + k[3]; p.yr = p.yr + k[4] end; return p end

-- Has this news a jump in its speed that no tyre can make? Then they felt a hit. If it is the one shown here already, that one is done with. What the hit was, their PC says itself (contact.lua)
local function felt(o, was, s)
    local d = s.t - was.t; if d <= 0 or d > 0.3 then return end; local x, y = s.vx - was.vx - was.ax * d, s.vy - was.vy - was.ay * d; local far = math.sqrt(x * x + y * y); if far < M.FELT or far < 4000 * d then return end
    for i, k in ipairs(o.kicks) do local size = k[2] * k[2] + k[3] * k[3]; if size > M.FELT ^ 2 and x * k[2] + y * k[3] > 0.35 * size then table.remove(o.kicks, i); return end end
end

function M.push(o, s, now)
    local was = o.last; if was and s.seq == was.seq then return end
    local shown = was and o.shown and M.at(o, now); if was then felt(o, was, s) end
    for i = #o.kicks, 1, -1 do local k = o.kicks[i]; local big = k[2] * k[2] + k[3] * k[3] > M.BIG ^ 2; if s.t > k[1] + (big and M.WAIT + 2 * math.max(0, math.min(0.2, now - s.t)) or M.SKEW) then table.remove(o.kicks, i) end end -- a small push is in the news of that moment; a hit until it is seen there, or never came: on a slow line they hear of it later, and so do you of them
    if shown then -- where it would be shown right now by the old news, against the new
        local p = kicked(o, M.ahead(s, now), now); shown.x = shown.x - o.side[1]; shown.y = shown.y - o.side[2]; local by = math.abs(shown.x - p.x) + math.abs(shown.y - p.y) + math.abs(shown.z - p.z); local far = by > M.JUMP; if by > 450 then o.jumped = now end
        for _, k in ipairs(KEYS) do local d = shown[k] - p[k]; if k == "pitch" or k == "yaw" or k == "roll" then d = turn(d) end; o.off[k] = far and 0 or d end
        o.at = now
    elseif not was or s.t - was.t > 3 then o.jumped = now end -- the first news, or the first after a long silence: not solid for a moment
    o.last = s; local n = o.count % 40 + 1; o.count = n; o.past[n] = s -- where it really was, for the last 0.6 s: contact.lua looks there whether two cars have touched
end

-- the car at this moment, or nil when nothing was heard for too long
function M.at(o, now)
    local s = o.last; if not s or now - s.t > 3 then o.shown = nil; return nil end
    local p = kicked(o, M.ahead(s, now), now); local left = o.at and math.exp(-(now - o.at) / M.GLIDE) or 0
    for _, k in ipairs(KEYS) do p[k] = p[k] + o.off[k] * left end; p.x = p.x + o.side[1]; p.y = p.y + o.side[2]
    p.steer = s.steer; p.v = math.sqrt(p.vx * p.vx + p.vy * p.vy); p.rpm = s.rpm; p.gas = s.gas; p.brake = s.brake; p.lamps = s.lamps;
    o.shown = p; return p
end
return M
