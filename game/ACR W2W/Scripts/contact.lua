-- Your car against the others'. The game can't let them touch by itself (their bodies are kept in the sky), so it is worked out here as physics does it: two outlines of the real size,
-- one impulse where they meet, with the true weights, friction along the side, and a turn when the hit is off the middle. Every PC does its own car's half, at the same moment; what
-- the other half does to them is shown at once (motion.lua) and replaced by their own news. src/Contact.cs has the same sums for the test drivers.
local M, W = require("motion"), require("watch")
local C = { BOUNCE = 0.15, RUB = 0.4, NEAR = 1100, HIGH = 110, ROUND = 0.8, APART = 100, PULL = 3, TURN = false, ASK = 2.17, SPREAD = 0.15, STROKE = 25 } -- TURN: may the car be turned by hand? All PCs need the same. ROUND: how easily a car turns, against a box of its size. SPREAD: a hard touch reaches the car over this long, s, and not at a stroke; STROKE: what it may get at once, cm/s in one picture (8 g for the motion seat)
local CUT_X, CUT_Y = 28, 36 -- the corners of a car are no corners
local PLAIN = { x = 88, y = 217, m = 1150 }
local function ok(o) return o ~= nil and o:IsValid() end
local function clamp(v, a, b) return v < a and a or v > b and b or v end

-- ---------------------------------------------------------------- the sums; bodies: { x, y, yaw (degrees), vx, vy, w (rad/s), b = { x, y = half sizes, m = kg } }
local function reach(b, a) a = math.abs(a); local s = math.sqrt(math.max(0, 1 - a * a)); return math.max(a * b.x + s * (b.y - CUT_Y), a * (b.x - CUT_X) + s * b.y) end -- a: cosine between the direction and the car's own X
local AXES = { { 1, 0 }, { 0, 1 }, { 0.789, 0.614 }, { -0.789, 0.614 } } -- of the sides, the ends and the cut corners
-- how deep (less than 0: how far apart, at least), and the way from A to B. Of all ways out it is the one they came in by: the shortest in time.
-- Ways that are nearly as short count too, a little: otherwise two PCs that see a corner a centimetre differently would work out two quite different hits
local NX, NY, TIME = {}, {}, {}
function C.meet(A, B)
    local dx, dy = B.x - A.x, B.y - A.y; local ca, sa, cb, sb = math.cos(math.rad(A.yaw)), math.sin(math.rad(A.yaw)), math.cos(math.rad(B.yaw)), math.sin(math.rad(B.yaw)); local best, deep, nx, ny = 1e9, nil, 0, 0
    for i = 1, 8 do local q = AXES[(i - 1) % 4 + 1]; local c, s = ca, sa; if i > 4 then c, s = cb, sb end; local ax, ay = q[1] * c - q[2] * s, q[1] * s + q[2] * c; local d = dx * ax + dy * ay; if d < 0 then ax, ay, d = -ax, -ay, -d end
        local over = reach(A.b, ax * ca + ay * sa) + reach(B.b, ax * cb + ay * sb) - d; if over <= 0 then if not deep or deep > 0 or over < deep then deep, nx, ny = over, ax, ay end
        elseif not deep or deep > 0 then local close = (A.vx - B.vx) * ax + (A.vy - B.vy) * ay; local t = over / (200 + math.max(0, close)); NX[i] = ax; NY[i] = ay; TIME[i] = t; deep = over; if t < best then best = t end end end
    if deep <= 0 then return deep, nx, ny end; nx, ny = 0, 0; for i = 1, 8 do local w = 1 - (TIME[i] - best) / (best * 0.25 + 0.012); if w > 0 then nx = nx + NX[i] * w; ny = ny + NY[i] * w end end
    local l = math.sqrt(nx * nx + ny * ny); if l < 0.01 then nx, ny, l = 1, 0, 1 end; nx = nx / l; ny = ny / l; return reach(A.b, nx * ca + ny * sa) + reach(B.b, nx * cb + ny * sb) - dx * nx - dy * ny, nx, ny
end
local PX, PY, QX, QY = {}, {}, {}, {}
local CORNER = { { 1, 1, 0, 1 }, { 1, 1, 1, 0 }, { -1, 1, 1, 0 }, { -1, 1, 0, 1 }, { -1, -1, 0, 1 }, { -1, -1, 1, 0 }, { 1, -1, 1, 0 }, { 1, -1, 0, 1 } } -- all the way round
-- the middle of what two outlines share. sx, sy: B moved by so much
function C.spot(A, B, sx, sy)
    local n = 8; local c, s = math.cos(math.rad(A.yaw)), math.sin(math.rad(A.yaw)); for i = 1, 8 do local k = CORNER[i]; local x, y = k[1] * (A.b.x - k[3] * CUT_X), k[2] * (A.b.y - k[4] * CUT_Y); PX[i] = x * c - y * s; PY[i] = x * s + y * c end
    local bx, by = B.x - A.x + sx, B.y - A.y + sy; c, s = math.cos(math.rad(B.yaw)), math.sin(math.rad(B.yaw))
    for i = 1, 8 do local q = AXES[(i - 1) % 4 + 1]; local f = i > 4 and -1 or 1; local ax, ay = f * (q[1] * c - q[2] * s), f * (q[1] * s + q[2] * c)
        local h = reach(B.b, ax * c + ay * s) + bx * ax + by * ay; local m = 0; local x1, y1 = PX[n], PY[n]; local d1 = n > 0 and x1 * ax + y1 * ay - h or 0
        for j = 1, n do local x2, y2 = PX[j], PY[j]; local d2 = x2 * ax + y2 * ay - h; if (d1 <= 0) ~= (d2 <= 0) then local t = d1 / (d1 - d2); m = m + 1; QX[m] = x1 + (x2 - x1) * t; QY[m] = y1 + (y2 - y1) * t end; if d2 <= 0 then m = m + 1; QX[m] = x2; QY[m] = y2 end; x1, y1, d1 = x2, y2, d2 end
        for j = 1, m do PX[j] = QX[j]; PY[j] = QY[j] end; n = m; if n == 0 then return end end
    local area, gx, gy = 0, 0, 0; for j = 1, n do local k = j % n + 1; local a = PX[j] * PY[k] - PX[k] * PY[j]; area = area + a; gx = gx + (PX[j] + PX[k]) * a; gy = gy + (PY[j] + PY[k]) * a end
    if math.abs(area) < 1 then gx, gy = 0, 0; for j = 1, n do gx = gx + PX[j]; gy = gy + PY[j] end; return A.x + gx / n, A.y + gy / n end; return A.x + gx / (3 * area), A.y + gy / (3 * area)
end
local function lazy(b) if not b.lazy then b.lazy = 12 / (b.m * C.ROUND * 4 * (b.x * b.x + b.y * b.y)) end; return b.lazy end -- 1 / how hard it is to turn, 1/(kg cm2)
-- One hit at the point x, y, along n (from A to B). apart: at least so fast they must part, cm/s. Gives the change for A and for B, and how hard: the speed they met with
function C.hit(A, B, x, y, nx, ny, apart)
    local ax, ay, bx, by = x - A.x, y - A.y, x - B.x, y - B.y; local ia, ib = C.TURN and lazy(A.b) or 0, C.TURN and lazy(B.b) or 0; local ma, mb = 1 / A.b.m, 1 / B.b.m
    local rx, ry = B.vx - B.w * by - A.vx + A.w * ay, B.vy + B.w * bx - A.vy - A.w * ax; local vn = rx * nx + ry * ny; local want = math.max(vn < -100 and -C.BOUNCE * vn or 0, apart or 0); if vn >= want then return end
    local an, bn = ax * ny - ay * nx, bx * ny - by * nx; local j = (want - vn) / (ma + mb + an * an * ia + bn * bn * ib)
    local tx, ty = -ny, nx; local vt = rx * tx + ry * ty; vt = vt > 0 and math.max(0, vt - 40) or math.min(0, vt + 40); -- what is reckoned is never exact: two cars side by side must not drag each other on
    local at, bt = ax * ty - ay * tx, bx * ty - by * tx; local most = C.RUB * j; local f = clamp(-vt / (ma + mb + at * at * ia + bt * bt * ib), -most, most)
    local jx, jy = nx * j + tx * f, ny * j + ty * f; return { -jx * ma, -jy * ma, -(ax * jy - ay * jx) * ia, jx * mb, jy * mb, (bx * jy - by * jx) * ib }, -vn
end

-- ---------------------------------------------------------------- the same hit on both PCs
-- Your car has your half of a hit at once. But the other PC sees the two cars a little differently, and may see another hit, or none. So of every two players the one with the lower number is the
-- referee, whoever hosts. The other one tells which hits it saw (ASK), and the referee answers: that's how it was (YES, with how hard), or there was none (NO). What yours was more or less than that
-- your car gets afterwards; after a NO nothing is taken back. Who saw nothing is hit only when the two cars, by what both have told of themselves, really were that close.
-- A hit is told from its first moment on (the referee says SAW until it is sure). Who hears of one before having had it takes it over at once: the news that brings it also has their new speed in it,
-- and with that your own PC would work out a hit that is much too weak.
-- A hit goes along with the car's place for half a second, again and again, so a lost packet doesn't matter. In all the text: who for whom this isn't solid (a bit each), how many hits, and for each
-- the other's number, its own number, what it says, the number it answers, how many ms ago, and what it did to the sender's car, in KG kg cm/s. Pushing and leaning is not a hit: that stays as it is.
local H = { OPEN = 50, LAST = 0.05, SPAN = 0.2, NEAR = 0.15, TELL = 0.5, WAIT = 0.3, LEAST = 8, GAP = 15, KG = 200, M = 1150, ASK = 1, YES = 2, NO = 3, SAW = 4 }; C.H = H; C.me = 0
local mine, count = {}, 0; local number = math.random(0, 255) -- where your car was; a new game begins with another number than the last one did
local function keep(A, t) local l = mine[count]; if l and t >= l.t and t - l.t < 0.01 then return end; if l and t < l.t then mine = {}; count = 0 end; count = count % 64 + 1; local p = mine[count] or {}; mine[count] = p; p.t = t; p.x = A.x; p.y = A.y; p.yaw = A.yaw; p.vx = A.vx; p.vy = A.vy end
local function was_at(list, t, b, r) -- where a car was at that moment, driven on from the last it told before. Nothing when that is too long ago
    local best; for _, p in pairs(list) do if p.t <= t and (not best or p.t > best.t) then best = p end end; if not best or t - best.t > 0.25 then return end; local d = t - best.t; r.x = best.x + best.vx * d; r.y = best.y + best.vy * d; r.yaw = best.yaw; r.vx = best.vx; r.vy = best.vy; r.b = b; return r
end
local P, Q = {}, {}
function C.truth(o, t, b, theirs) -- were they that close? And how fast did they close in
    if not was_at(mine, t - 0.03, b, P) or not was_at(o.past, t - 0.03, theirs, Q) or math.abs(P.x - Q.x) + math.abs(P.y - Q.y) > 1500 then return false end
    local deep, nx, ny = C.meet(P, Q); local rx, ry = P.vx - Q.vx, P.vy - Q.vy; return -deep < H.GAP + math.max(0, rx * nx + ry * ny) * 0.08, math.sqrt(rx * rx + ry * ry)
end
local function log_hit(k, t, x, y) -- x, y: what your car got, kg cm/s. A hit is all that comes within SPAN: cars that touch again at once are still in the same one
    local h = k.open; local size = x * x + y * y; if h and (t < h.t or t > h.t + H.SPAN) then k.open = nil; h = nil end
    if h then h.x = h.x + x; h.y = h.y + y; if size > (H.LEAST * 2 * H.M) ^ 2 then h.till = math.max(h.till, math.min(t + H.LAST, h.t + H.SPAN)); if h.what then h.said = t end; if h.ask then h.ask.done = false end end; return end
    if size > (H.OPEN * H.M) ^ 2 then number = (number + 1) % 256; h = { n = number, t = t, till = t + H.LAST, x = x, y = y, of = 0, said = t }; k.open = h; k.hits[#k.hits + 1] = h; return end
    k.small[#k.small + 1] = { t, x, y }
end
local function add(k, h) k.hits[#k.hits + 1] = h; if not k.open or h.t > k.open.t + H.SPAN then k.open = h end end
local function next_number() number = (number + 1) % 256; return number end
local function got(k, t) local x, y = 0, 0; for _, s in ipairs(k.small) do if math.abs(s[1] - t) < 0.12 then x = x + s[2]; y = y + s[3] end end; return x, y end
local function like(k, t, x, y, free) -- your own hit that is the same as this one of theirs
    local best; for _, h in ipairs(k.hits) do if h.what ~= H.NO and not (free and h.of ~= 0) and not h.fixed and math.abs(h.t - t) < H.NEAR and h.x * x + h.y * y < 0 and (not best or math.abs(h.t - t) < math.abs(best.t - t)) then best = h end end; return best
end
local function fit(x, y, fast, ma, mb) -- no harder than two cars can hit that met so fast
    local most = (fast * 1.35 + 80) / (1 / ma + 1 / mb); local l = math.sqrt(x * x + y * y); if l > most then return x * most / l, y * most / l end; return x, y
end
-- Everything between you and one other: hears what they say, answers, and puts your car right. Gives what your car gets, and where from, when it is a hit you didn't have
function C.agree(o, k, id, b, theirs, now, calm)
    local s = o.last; local dx, dy, new = 0, 0, nil; local judge = C.me < id
    for i = #k.hits, 1, -1 do local h = k.hits[i]; if now - h.t > 1.5 or now < h.t - 1 then table.remove(k.hits, i) end end; for i = #k.small, 1, -1 do local t = k.small[i][1]; if now - t > 1 or now < t - 1 then table.remove(k.small, i) end end; for i = #k.asks, 1, -1 do local t = k.asks[i].t; if now - t > 1.5 or now < t - 1 then table.remove(k.asks, i) end end
    if k.heard ~= s.seq then k.heard = s.seq; local w = s.touch; local many = w and #w >= 2 and math.min(4, w:byte(2) & 7) or 0; k.theirs = w and #w >= 2 and C.me < 13 and (w:byte(1) | w:byte(2) >> 3 << 8) >> C.me & 1 == 1 or false
        for i = 0, many - 1 do if #w < 12 + i * 10 then break end; local who, n, what, of, ago, x, y = string.unpack("<BBBBI2i2i2", w, 3 + i * 10); if who == C.me and what == (judge and H.ASK or what) and (judge or what == H.YES or what == H.NO or what == H.SAW) then
            local t = s.t - ago / 1000; local seen; for _, a in ipairs(k.asks) do if a.n == n and math.abs(a.t - t) < 0.5 then seen = true; if a.x ~= x * H.KG or a.y ~= y * H.KG or a.what ~= what then a.x = x * H.KG; a.y = y * H.KG
                    if a.what == what and a.took then local h, fx, fy = a.took, fit(-a.x, -a.y, a.fast, b.m, theirs.m); local ex, ey = fx - a.fx, fy - a.fy; a.fx = fx; a.fy = fy; h.x = h.x + ex; h.y = h.y + ey; dx = dx + ex / b.m; dy = dy + ey / b.m elseif not judge then a.done = false end; a.what = what end end end; --[[ it went on ]] if not seen and now - t < 1.2 and #k.asks < 8 then k.asks[#k.asks + 1] = { n = n, what = what, of = of, t = t, x = x * H.KG, y = y * H.KG } end end end end
    if #k.asks == 0 and #k.hits == 0 then return 0, 0 end; local function close(h) return now >= h.till or now < h.t end
    for _, a in ipairs(k.asks) do if not a.done then
        local h = a.hit or like(k, a.t, a.x, a.y, judge); if h and not close(h) or not h and a.what == H.SAW and calm then -- it is still going on here
        elseif a.what == H.SAW and h then a.done = true
        elseif judge then local sx, sy = got(k, a.t); local size = a.x * a.x + a.y * a.y
            if h then h.of = a.n; h.what = H.YES; h.said = now; a.done = true
            elseif not calm and not k.ghost and sx * a.x + sy * a.y < -0.2 * size then a.done = true; add(k, { n = next_number(), t = a.t, till = a.t, x = sx, y = sy, of = a.n, what = H.YES, said = now })
            else local yes, fast = false, nil; if not calm and not k.ghost then yes, fast = C.truth(o, a.t, b, theirs) end
                if yes then local x, y = fit(-a.x, -a.y, fast, b.m, theirs.m); a.done = true; a.took = { n = next_number(), t = a.t, till = math.max(a.t, math.min(now + H.LAST, a.t + H.SPAN)), x = x, y = y, of = a.n, said = now }; a.fx = x; a.fy = y; a.fast = fast; add(k, a.took); dx = dx + (x - sx) / b.m; dy = dy + (y - sy) / b.m; new = { x, y }
                elseif now - a.t > H.WAIT then a.done = true; k.hits[#k.hits + 1] = { n = next_number(), t = a.t, till = a.t, x = 0, y = 0, of = a.n, what = H.NO, said = now } end end
        elseif a.what == H.SAW then local yes, fast = false, nil; if not k.ghost then yes, fast = C.truth(o, a.t, b, theirs) end; if yes then local sx, sy = got(k, a.t); local x, y = fit(-a.x, -a.y, fast, b.m, theirs.m); a.done = true; a.took = { n = next_number(), t = a.t, till = math.max(a.t, math.min(now + H.LAST, a.t + H.SPAN)), x = x, y = y, of = a.n, said = now }; a.hit = a.took; a.fx = x; a.fy = y; a.fast = fast; add(k, a.took)
                dx = dx + (x - sx) / b.m; dy = dy + (y - sy) / b.m; new = { x, y } end
        else a.done = true
            if a.what == H.NO then for _, m in ipairs(k.hits) do if (m == a.hit or m.n == a.of) and math.abs(m.t - a.t) < H.NEAR then m.what = H.NO; m.fixed = true; o.kicks = {} end end -- their car never had it: it isn't shown any more
            elseif not calm and not k.ghost then local yes, fast = C.truth(o, a.t, b, theirs); if h or yes then local x, y = fit(-a.x, -a.y, fast or 0, b.m, theirs.m); if h and not fast then x, y = h.x, h.y end; local sx, sy; if h then sx, sy = h.x, h.y else sx, sy = got(k, a.t) end; local ex, ey = (x - sx) / b.m, (y - sy) / b.m
                    if ex * ex + ey * ey > H.LEAST ^ 2 then dx = dx + ex; dy = dy + ey; if sx * sx + sy * sy < 0.04 * (x * x + y * y) then new = { x, y } end else x, y = sx, sy end
                    if h then h.x = x; h.y = y; h.what = H.YES; h.fixed = true else h = { n = -1, t = a.t, till = a.t, x = x, y = y, of = a.n, what = H.YES, fixed = true }; add(k, h) end; a.hit = h; h.ask = a end end end end end
    for _, h in ipairs(k.hits) do if close(h) and not h.what then if not judge then h.what = H.ASK; h.said = now elseif s.t > h.t + 0.02 then if C.truth(o, h.t, b, theirs) then h.what = H.YES; h.said = now elseif now - h.t > H.WAIT then h.what = H.NO; h.said = now end end end end
    return dx, dy, new
end
local function pair_of() return { hits = {}, small = {}, asks = {} } end; C.pair_of = pair_of

-- One pair, once per picture. A: you, and what all of this changes; B: them, as reckoned now (without c.side); o: their motion; k: what is kept of the pair. Gives how hard it was, where, which way, and whether they touch
function C.pair(A, B, o, k, now, dt, calm)
    local side = o.side; local left = math.exp(-dt / 0.2); side[1] = side[1] * left; side[2] = side[2] * left; if side[1] * side[1] + side[2] * side[2] < 0.01 then side[1] = 0; side[2] = 0 end
    B.x = B.x + side[1]; B.y = B.y + side[2]
    local deep, nx, ny = C.meet(A, B); local news = now - o.last.t < 0.6; if calm or not news or o.jumped and now - o.jumped < 0.6 and now >= o.jumped then k.ghost = true end
    if k.ghost then if deep < -5 and not calm and news and not (o.jumped and now - o.jumped < 0.6) then k.ghost = nil else side[1] = 0; side[2] = 0; return end end -- somebody was put down in somebody else, or was not heard of: they pass through each other until they are clear
    if k.theirs then k.pass = true elseif k.pass and deep < -5 then k.pass = nil end; if k.pass then side[1] = 0; side[2] = 0; return end -- and so they do on the other PC: solid only when both are. This one isn't told to them, or each would wait for the other
    local first = now - (k.at or -9) > 0.3; if deep <= 0 then return end
    local close = (A.vx - B.vx) * nx + (A.vy - B.vy) * ny; if first and deep > 100 + math.max(0, close) * dt * 2 then k.ghost = true; side[1] = 0; side[2] = 0; return end
    side[1] = side[1] + nx * deep; side[2] = side[2] + ny * deep -- never shown in each other
    local x, y = C.spot(A, B, 0, 0); if not x then x = A.x + nx * 80; y = A.y + ny * 80 end; local off = math.sqrt(side[1] * side[1] + side[2] * side[2])
    local d, hard, rub = C.hit(A, B, x, y, nx, ny, off > 3 and math.min(C.APART, off * C.PULL) or 0); k.at = now; if not d then return nil, x, y, nx, ny, true end
    local big = math.sqrt(d[1] * d[1] + d[2] * d[2]); if big ~= big or big > 4000 then return end
    A.vx = A.vx + d[1]; A.vy = A.vy + d[2]; A.w = A.w + d[3]; M.kick(o, now, d[4], d[5], math.deg(d[6])); log_hit(k, now, d[1] * A.b.m, d[2] * A.b.m); return hard, x, y, nx, ny, true
end

-- ---------------------------------------------------------------- your car in the game
local own = { v = { 0, 0 }, spin = 0, late = 0 }; local KM = StaticFindObject("/Script/Engine.Default__KismetMathLibrary"); local Snd = StaticFindObject("/Script/FMODStudio.Default__FMODBlueprintStatics"); local NONE = FName("None")
local function body(car) -- how big and how heavy a car is, from the game
    local b = { x = PLAIN.x, y = PLAIN.y, m = PLAIN.m }; pcall(function() local e = car.DeformableCollider:GetSkeletalMeshAsset():GetBounds().BoxExtent; if e.X > 50 and e.X < 130 and e.Y > 130 and e.Y < 300 then b.x = e.X; b.y = e.Y end end); pcall(function() local m = car:GetMassKg(); if m > 400 and m < 3000 then b.m = m end end); return b
end
-- What was given to the car just now is not in what the game says of it for two pictures: its physics runs beside them. main.lua asks here how fast your car really is
function C.speed(x, y, now)
    local d = own.due; local ex, ey = 0, 0; if d then ex = d.x; ey = d.y end -- and what it is still to get
    local q = own.given; if not q or #q == 0 then own.told = { x, y }; return x + ex, y + ey end; local was = own.told or { x, y }; own.told = { x, y }; local jx, jy = x - was[1], y - was[2]; local sx, sy = 0, 0; local i = 1
    while i <= #q do local g = q[i]; local size = g[1] * g[1] + g[2] * g[2]; if now > g[3] then g[4] = g[4] + 1 end; local gone = now < g[3] or now - g[3] > 0.12 or g[4] >= (size > 3600 and not g[5] and 4 or 2)
        if not gone and size > 3600 and not g[5] and jx * g[1] + jy * g[2] > 0.5 * size then gone = true; jx = jx - g[1]; jy = jy - g[2] end -- there it is
        if gone then table.remove(q, i) else sx = sx + g[1]; sy = sy + g[2]; i = i + 1 end end
    return x + sx + ex, y + sy + ey
end
function C.push(pawn, n, x, y) -- a new speed for the car. From here on all is reckoned as if the car had it; the game gets it piece by piece in C.give
    local d = own.due; if not d then d = { x = 0, y = 0, left = C.SPREAD }; own.due = d end; d.x = d.x + x; d.y = d.y + y; if x * x + y * y > C.STROKE ^ 2 then d.left = C.SPREAD end; n.vx = n.vx + x; n.vy = n.vy + y; own.behind = own.behind or { 0, 0 }
end
-- The game tells motion seats how hard the car is pushed, 333 times a second. A whole hit within one of those 3 ms was 20 to 190 g, a stroke no real hit has: so it is spread, as a car's crumpling metal does.
-- Every picture a part of what is left. The game takes only 46 to 49 hundredths of a change, at any fps: so it is asked for that much more
function C.give(pawn, n, dt)
    local d = own.due; if not d then return end; local size = math.sqrt(d.x * d.x + d.y * d.y); local part = d.left > dt * 1.5 and size > C.STROKE and math.max(dt / d.left, C.STROKE / size) or 1; local x, y = d.x * part, d.y * part; local vx, vy = n.vx - d.x, n.vy - d.y; d.x = d.x - x; d.y = d.y - y; d.left = d.left - dt; if part == 1 then own.due = nil end
    local q = own.given or {}; own.given = q; q[#q + 1] = { x, y, n.t, 0, part < 1 or d.parts }; d.parts = true; W.time("the push", pawn.SetVelocityCMS, pawn, { X = vx + x * C.ASK, Y = vy + y * C.ASK, Z = n.vz })
end
function C.giving() return own.due ~= nil end
-- While the car is still to get a part of it, it falls behind where it would be by now, 10 to 20 cm. Contact and the others reckon with that other place, or one hit would become two; it is forgotten bit by bit.
function C.place(n, dt) local b = own.behind; if not b then return end; local d = own.due; if d then b[1] = b[1] + d.x * dt; b[2] = b[2] + d.y * dt end; local k = math.exp(-dt / 0.6); b[1] = b[1] * k; b[2] = b[2] * k; local far = b[1] * b[1] + b[2] * b[2]; if far < 0.25 and not d or far > 10000 then own.behind = nil; return end; n.x = n.x + b[1]; n.y = n.y + b[2] end
function C.turn(pawn, n, dt) -- and the turn: the car is turned by hand, a little every picture, until its tyres have caught it
    if not C.TURN or own.spin == 0 then return end; local by = own.spin * dt; own.spin = own.spin * math.exp(-dt / 0.35); if math.abs(own.spin) < 1 then own.spin = 0 end
    local good = pcall(function() local r = KM:ComposeRotators({ Pitch = n.pitch, Yaw = n.yaw, Roll = n.roll }, { Pitch = 0, Yaw = by, Roll = 0 }); local q = KM:Conv_RotatorToQuaternion(r); pawn:SetPhysicsTransform({ Translation = { X = n.x, Y = n.y, Z = n.z }, Rotation = { X = q.X, Y = q.Y, Z = q.Z, W = q.W }, Scale3D = { X = 1, Y = 1, Z = 1 } }, false) end); if not good then C.TURN = false; own.spin = 0 end
end
-- dents where it was hit, with the game's own dents: only when the race has damage
local ROW = { { "coll_front_l", "coll_front", "coll_front_r" }, { "coll_back_l", "coll_back", "coll_back_r" } }; local FLANK = { "front", "midfront", "midback", "back" }
function C.zones(A, x, y, nx, ny) -- the zone at that point, and its neighbours. The car's left is where its X is more than 0
    local a = math.rad(A.yaw); local c, s = math.cos(a), math.sin(a); local lx, ly = (x - A.x) * c + (y - A.y) * s, -(x - A.x) * s + (y - A.y) * c; local mx, my = nx * c + ny * s, -nx * s + ny * c
    if math.abs(my) > math.abs(mx) then local r = ROW[my > 0 and 1 or 2]; local i = lx > A.b.x / 3 and 1 or lx < -A.b.x / 3 and 3 or 2; return r[i], r[i - 1], r[i + 1] end
    local i = clamp(math.floor((A.b.y - ly) / (A.b.y / 2)) + 1, 1, 4); local e = mx > 0 and "_l" or "_r"; local function z(k) return FLANK[k] and "coll_side_" .. FLANK[k] .. e end; return z(i), z(i - 1), z(i + 1)
end
function C.dent(pawn, A, x, y, nx, ny, hard)
    local most = pawn.CarDamage.DamageCollisionsMultiplier; if not most or most <= 0 or hard < 200 then return end; local v = clamp((hard - 200) / 3000, 0, 0.6) * math.min(2, most / 0.5); local shape = math.random(0, 32767); local a, b, c = C.zones(A, x, y, nx, ny)
    for i, z in pairs({ a, b, c }) do local d = i == 1 and v or v * 0.4; if d > 0.01 then local n = FName(z); local by = pawn.CarDeformer; W.time("a dent in your car", by.Deform, by, n, math.min(1, by:GetDeformation(n) + d), false, shape) end end
end
local noise_at, scrape = 0, nil
local HARD = FName("impulseCollision")
local function play(pawn, event, A, x, y) local a = math.rad(A.yaw); local c, s = math.cos(a), math.sin(a); local e = pawn.CarAudio[event]; if not ok(e) then return end; local o = W.time("the sound of a touch", Snd.PlayEventAttached, Snd, e, pawn:K2_GetRootComponent(), NONE, { X = (x - A.x) * c + (y - A.y) * s, Y = -(x - A.x) * s + (y - A.y) * c, Z = 60 }, 0, true, true, true); return ok(o) and o or nil end
function C.bang(pawn, A, x, y, hard, now) if hard < 100 or now - noise_at < (hard < 250 and 0.6 or 0.12) and now >= noise_at then return end; -- while one pushes the other they touch again and again: that is no bang
     noise_at = now; local o = play(pawn, "CollisionEvent", A, x, y); if o then o:SetParameter(HARD, clamp(hard / 800, 0.05, 1)) end end -- the game's own number for it: 0.1 at a change of 4 km/h, 0.3 at 8, 0.4 at 12
function C.scrape(pawn, A, x, y, fast, now) -- fast: nil when nothing rubs
    if fast and fast > 100 then if not scrape or not ok(scrape.o) then local o = play(pawn, "DraggedCollisionEvent", A, x, y); if not o then return end; scrape = { o = o } end; scrape.till = now + 0.15; local v = clamp(fast / 1000, 0.15, 0.8); if math.abs(v - (scrape.v or 0)) > 0.05 then scrape.v = v; scrape.o:SetVolume(v) end
    elseif scrape and (now > scrape.till or now < scrape.till - 1) then if ok(scrape.o) then scrape.o:Stop() end; scrape = nil end
end
function C.stop() if scrape then pcall(function() if ok(scrape.o) then scrape.o:Stop() end end); scrape = nil end; own.given = nil; own.due = nil; own.behind = nil; own.spin = 0; own.calm = nil; own.was = nil; mine = {}; count = 0; C.forget() end -- the race is left

-- Every picture, before the cars are placed. n: your car (main.lua's sample), off: it is held or being put somewhere
local A, B = {}, {}; local pairs_of = setmetatable({}, { __mode = "k" }); local failed = {}; function C.forget() for c in pairs(pairs_of) do pairs_of[c] = nil end end
function C.touch(now, all) -- what the others hear of it (for whom it is no solid car: a bit for each number, 0 to 7 in the first byte, 8 to 12 in the upper five of the second, and how many hits in the lower three), with your car's place at the moment `now`. all: it is solid for nobody
    local ghosts, list = all and 0x1FFF or 0, nil; for _, k in pairs(pairs_of) do if k.id and k.id < 13 and (k.ghost or own.calm) then ghosts = ghosts | 1 << k.id end; for _, h in ipairs(k.hits) do if h.said and h.n >= 0 and now - h.said < H.TELL and now >= h.t then list = list or {}; list[#list + 1] = { h, k.id } end end end
    if not list then return ghosts == 0 and "\0\0" or string.char(ghosts & 255, ghosts >> 8 << 3) end; if #list > 4 then table.sort(list, function(a, b) return a[1].said > b[1].said end) end; local s = string.char(ghosts & 255, ghosts >> 8 << 3 | math.min(4, #list)); local function c(v) return clamp(math.floor(v / H.KG + 0.5), -32767, 32767) end
    for i = 1, math.min(4, #list) do local h = list[i][1]; s = s .. string.pack("<BBBBI2i2i2", list[i][2], h.n, h.what or (C.me < list[i][2] and H.SAW or H.ASK), h.of, clamp(math.floor((now - h.t) * 1000 + 0.5), 0, 65535), c(h.x), c(h.y)) end; return s
end
local function careful(f, ...) if failed[f] then return end; local good, e = pcall(f, ...); if not good then failed[f] = true; print("[ACR W2W] contact: " .. tostring(e) .. "\n") end end
function C.step(pawn, n, others, now, dt, off)
    local w = own.was; if w and w.of == pawn and (math.abs(n.x - w.x) + math.abs(n.y - w.y) > 250 + 2 * dt * (math.abs(n.vx) + math.abs(n.vy))) then own.calm = now end; if not w or w.of ~= pawn then own.calm = now; own.b = body(pawn); own.given = nil; own.due = nil; own.behind = nil; own.spin = 0; w = { of = pawn }; own.was = w end; w.x = n.x; w.y = n.y
    if off then own.calm = now; own.spin = 0 end; if own.calm and (now - own.calm > 0.6 or now < own.calm) then own.calm = nil end; local calm = own.calm ~= nil; if calm and own.due then n.vx = n.vx - own.due.x; n.vy = n.vy - own.due.y; own.due = nil; own.behind = nil end; if dt <= 0 or math.abs(n.pitch) > 80 then return end
    own.late = own.late + (own.spin - own.late) * math.min(1, dt * 20); A.x = n.x; A.y = n.y; A.yaw = n.yaw; A.vx = n.vx; A.vy = n.vy; A.w = math.rad(n.yr + own.spin - own.late); A.b = own.b; keep(A, n.at or now); local vx, vy, turning = A.vx, A.vy, A.w; local rubs, rx, ry; for _, c in pairs(others) do local o = c.motion; local h = o and o.shift; if h then o.side[1] = o.side[1] - h[1]; o.side[2] = o.side[2] - h[2]; o.shift = nil end end
    for _, c in pairs(others) do local o = c.motion; local k = pairs_of[c]
        if k and (k.id ~= c.id or k.name ~= c.name or k.motion ~= o or k.told and o.last and o.last.t - k.told > 1) then k = nil; pairs_of[c] = nil end; if k and o.last then k.told = o.last.t end -- somebody else on that seat, or they were away: nothing counts from before
        if k and o.last and c.body and k.id ~= C.me then local at = n.at or now; local dx, dy, new = C.agree(o, k, k.id, own.b, c.body, at, calm); if dx ~= 0 or dy ~= 0 then A.vx = A.vx + dx; A.vy = A.vy + dy
                if new then local l = math.sqrt(new[1] ^ 2 + new[2] ^ 2); local nx, ny = -new[1] / l, -new[2] / l; local hard = math.sqrt(dx * dx + dy * dy) * (1 + own.b.m / c.body.m); local x, y = A.x + nx * 100, A.y + ny * 100; careful(C.bang, pawn, A, x, y, hard, now); if hard > 200 then careful(C.dent, pawn, A, x, y, nx, ny, hard) end end end end
        if c.pivot and c.pos and not c.gone and o and o.last and math.abs(c.pos.X - n.x) < C.NEAR and math.abs(c.pos.Y - n.y) < C.NEAR and math.abs(c.pos.Z - n.z) < C.HIGH * 2 then
            local at = n.at or now; local p = M.at(o, at); if p and math.abs(p.x - o.side[1] - n.x) + math.abs(p.y - o.side[2] - n.y) < 900 and math.abs(p.z - n.z) < C.HIGH and math.abs(p.vx) < 12000 and math.abs(p.vy) < 12000 then
                if c.body_of ~= c.actor then c.body_of = c.actor; c.body = body(c.actor) end; if not k then k = pair_of(); k.id = c.id or 255; k.name = c.name; k.motion = o; k.told = o.last.t; pairs_of[c] = k end
                B.x = p.x - o.side[1]; B.y = p.y - o.side[2]; B.yaw = p.yaw; B.vx = p.vx; B.vy = p.vy; B.w = math.rad(clamp(p.yr, -400, 400)); B.b = c.body
                local hard, x, y, nx, ny, touching = C.pair(A, B, o, k, at, dt, calm); if touching then rubs = math.max(rubs or 0, math.abs((B.vx - A.vx) * -ny + (B.vy - A.vy) * nx)); rx = x; ry = y end
                if hard and hard > 60 then careful(C.bang, pawn, A, x, y, hard, now); if hard > 200 then careful(C.dent, pawn, A, x, y, nx, ny, hard) end end
            else o.side[1] = 0; o.side[2] = 0 end
        elseif o and o.side and (o.side[1] ~= 0 or o.side[2] ~= 0) then o.side[1] = 0; o.side[2] = 0 end end
    if rubs or scrape then careful(C.scrape, pawn, A, rx or n.x, ry or n.y, rubs, now) end
    if A.vx ~= vx or A.vy ~= vy then local x, y = A.vx - vx, A.vy - vy; C.push(pawn, n, x, y); if n.ax and x * x + y * y < 3600 then local k = math.min(1, dt * 20) / dt; n.ax = clamp(n.ax + x * k, -2500, 2500); n.ay = clamp(n.ay + y * k, -2500, 2500) end end; -- steady pushing is an acceleration like any other, a hit is not
    if A.w ~= turning then local d = math.deg(A.w - turning); if C.TURN then own.spin = clamp(own.spin + d, -300, 300); own.late = own.late + d; n.yr = n.yr + d end end; C.turn(pawn, n, dt); C.give(pawn, n, dt)
    local b = own.behind; if b then for _, c in pairs(others) do local o, k = c.motion, pairs_of[c]; if k and k.at and math.abs((n.at or now) - k.at) < 2 and o.side then o.shift = { -b[1], -b[2] }; o.side[1] = o.side[1] - b[1]; o.side[2] = o.side[2] - b[2] end end end -- the other car is drawn that much back too: never in yours
end
return C
