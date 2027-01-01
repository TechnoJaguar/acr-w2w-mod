-- Drives a winding road at rally speed, sends it over a bad line and measures how far the shown car is from the real one, and how smooth it is.
package.path = arg[1] .. "/?.lua;" .. package.path; local M = require("motion"); math.randomseed(7); local bad = 0
local function truth(t) -- speed 60..130 km/h, bends of all kinds
    local n = math.floor(t * 1000); local a, b, k = truth_t[n], truth_t[n + 1], t * 1000 - n; local r = {}; for q, v in pairs(a) do r[q] = v + (b[q] - v) * k end; r.t = t; r.seq = n; return r end
truth_t = {}; do local x, y, yaw, v = 0, 0, 0, 2500; for n = 0, 62000 do local t = n / 1000; local a = 700 * math.sin(t * 0.9); v = v + a / 1000; local yr = 45 * math.sin(t * 1.3) * math.sin(t * 0.37); yaw = yaw + yr / 1000; local r = math.rad(yaw); local vx, vy = v * math.cos(r), v * math.sin(r); x = x + vx / 1000; y = y + vy / 1000
    truth_t[n] = { t = t, x = x, y = y, z = 200 * math.sin(t), pitch = 0, yaw = yaw, roll = 0, vx = vx, vy = vy, vz = 200 * math.cos(t), ax = a * math.cos(r) - v * math.rad(yr) * math.sin(r), ay = a * math.sin(r) + v * math.rad(yr) * math.cos(r), yr = yr, steer = 0, seq = n } end end
local function run(name, delay, jitter, loss, most, jerk, gaps, every) -- gaps: every 4 s nothing arrives for this long; every: only each so manieth news is passed on, as the host does for cars far away
    local q, o, sum, worst, n, step = {}, M.new(), 0, 0, 0, 0; local prev, seen = nil, 0
    for i = 0, 3600 do local s = truth(i / 60); if i % (every or 1) == 0 and math.random() >= loss and not (gaps and s.t % 4 < gaps) then q[#q + 1] = { at = s.t + delay + math.random() * jitter, s = s } end end
    local newest = -1
    for f = 60, 3500 do local now = f / 60 + 0.004; for _, p in ipairs(q) do if not p.done and p.at <= now then p.done = true; if p.s.seq > newest then newest = p.s.seq; M.push(o, p.s, now) end end end
        local c = M.at(o, now); local r = truth(now); if c then local e = math.sqrt((c.x - r.x) ^ 2 + (c.y - r.y) ^ 2); sum = sum + e; n = n + 1; worst = math.max(worst, e)
            if prev then local dx, dy = (c.x - prev.x) - (r.x - prev.rx), (c.y - prev.y) - (r.y - prev.ry); step = math.max(step, math.sqrt(dx * dx + dy * dy)) end; prev = { x = c.x, y = c.y, rx = r.x, ry = r.y } else prev = nil end end
    local good = sum / n <= most and step <= jerk; if not good then bad = bad + 1 end
    print(string.format("%s %-26s off by %.1f cm on average, %.1f at worst; biggest jump in one picture %.1f cm", good and "ok  " or "FAIL", name, sum / n, worst, step))
end
run("same house (5 ms)", 0.005, 0.003, 0, 2, 2); run("good internet (30 ms)", 0.03, 0.01, 0.005, 10, 8); run("usual internet (60 ms)", 0.06, 0.02, 0.02, 25, 15); run("bad internet (110 ms)", 0.11, 0.05, 0.05, 80, 40); run("dropouts of 0.4 s", 0.06, 0.02, 0.02, 60, 60, 0.4); run("150 m away, half the news", 0.06, 0.02, 0.02, 25, 15, nil, 2); run("400 m away, a quarter", 0.06, 0.02, 0.02, 30, 15, nil, 4)
do local o = M.new(); local a = truth(1); M.push(o, a, 1); M.at(o, 1); assert(M.at(o, 4.5) == nil, "a silent car goes away"); M.push(o, setmetatable({ seq = 9e6, t = 5, yaw = a.yaw + 359 }, { __index = a }), 5); assert(M.at(o, 5), "and comes back") end
do local o = M.new(); local a = setmetatable({ yaw = 179, yr = 0, vx = 0, vy = 0, vz = 0, ax = 0, ay = 0, t = 1 }, { __index = truth(1) }); M.push(o, a, 1); M.at(o, 1); M.push(o, setmetatable({ seq = 9e6, yaw = -179, t = 1.01 }, { __index = a }), 1.01); local y = M.at(o, 1.03).yaw; assert(y < -178 and y > -182, "turns the short way round: " .. y) end
do -- Beside each other: both PCs have a physics clock that runs unevenly against their pictures. What counts is how the other car moves as seen from yours
    local function shake(mend) local e, mine, q, o, last = { 0, 0 }, {}, {}, M.new(), {}; local rnd = { 0, 0 }; local list = {}
        for f = 60, 2400 do local now = f / 60
            for i = 1, 2 do rnd[i] = rnd[i] * 0.7 + (math.random() - 0.5) * 0.008; local r = truth(now + rnd[i]); local l = last[i]; if l and mend then e[i] = M.beat(e[i], r.x - l.x, r.y - l.y, (r.vx + l.vx) / 2, (r.vy + l.vy) / 2, 1 / 60) end; last[i] = r; mine[i] = r end
            local s = {}; for k, v in pairs(mine[2]) do s[k] = v end; s.x = s.x - s.vx * e[2]; s.y = s.y - s.vy * e[2]; s.yaw = s.yaw - s.yr * e[2]; s.t = now; s.seq = f; q[#q + 1] = { at = now + 0.03 + math.random() * 0.01, s = s }
            for _, p in ipairs(q) do if not p.done and p.at <= now then p.done = true; M.push(o, p.s, now + e[1]) end end
            local c = M.at(o, now + e[1]); if c and f > 120 then local x, y = c.x - mine[1].x, c.y - mine[1].y; local a, b = list[#list - 1], list[#list]; list[#list + 1] = { x, y, shake = a and math.sqrt((x - 2 * b[1] + a[1]) ^ 2 + (y - 2 * b[2] + a[2]) ^ 2) or 0 } end end
        local t = {}; for _, v in ipairs(list) do t[#t + 1] = v.shake end; table.sort(t); return t[math.floor(#t / 2)], t[math.floor(#t * 0.99)] end
    local a, b = shake(false); local c, d = shake(true); local good = c < 1 and d < 3 and c < a / 5; if not good then bad = bad + 1 end
    print(string.format("%s beside each other: shakes %.1f cm per picture (at worst %.1f); without the beat %.1f (%.1f)", good and "ok  " or "FAIL", c, d, a, b))
    assert(M.beat(0.01, 0, 0, 0, 0, 0.5) < 0.003, "a car that stands has the time of the picture"); assert(math.abs(M.beat(0, 5000, 0, 2000, 0, 0.016)) < 1e-9, "a restart is no beat")
end
os.exit(bad == 0 and 0 or 1)
