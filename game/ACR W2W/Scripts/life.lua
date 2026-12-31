-- What makes the others' cars look and sound alive: springs, wheels that lock and spin, flames from the exhaust, turbo, gearbox and tyres.
-- A real player's PC says how its wheels stand and turn (`mine`, 20 bytes with every place); a test driver's car gets springs of its own here.
local L = {}
local function ok(o) return o ~= nil and o:IsValid() end
local Snd = StaticFindObject("/Script/FMODStudio.Default__FMODBlueprintStatics"); local NONE = FName("None"); local PI = math.pi
local function name(s) return setmetatable({}, { __index = function(t, k) local n = FName(k); rawset(t, k, n); return n end }) end; local N = name()
local function clamp(v, a, b) return v < a and a or v > b and b or v end
local NOTHING = ("\0"):rep(20); L.NOTHING = NOTHING

-- ---------------------------------------------------------------- your own car, for the others
-- 4 bytes: how high each wheel stands, quarter centimetres; 4: how fast it turns, 2 rad/s; 1: gear (0 neutral, 1-6, 7 reverse), 8 flames, 16 handbrake; then the snow, and 8 bytes for what each wheel throws up (dust.lua). Two are free
local was = {}
local function gear_of(pawn) local g = pawn:GetGear():ToString(); return g == "R" and 7 or math.min(6, tonumber(g) or 0) end
local MANY = require("dust").MANY -- how many effects there are for wheels
function L.mine(pawn, n, now, soft, under) -- also gives where the front wheel's axle points
    local v = n.vx * math.cos(math.rad(n.yaw + 90)) + n.vy * math.sin(math.rad(n.yaw + 90)); local dt = now - (was.t or 0); local fresh = dt <= 0 or dt > 0.1; local high, fast, steer = {}, {}, 0
    for i = 0, 3 do local t = pawn:GetLocalWheelTransform(i); local q, z = t.Rotation, t.Translation.Z; local x, y, s, w = q.X, q.Y, q.Z, q.W; local a = 2 * math.atan(x, w); if x * x + w * w < 0.5 then a = 2 * math.atan(-y, s) end -- the wheels on the right can be the other way round
        high[i + 1] = clamp(math.floor(z * 4 + 0.5), 1, 255); local turn = 0
        if not fresh and was[i] then local want = -v / 32 * dt; local d = a - was[i]; d = d - 2 * PI * math.floor((d - want) / (2 * PI) + 0.5); turn = -d / dt end; was[i] = a; local soft = fresh and v / 32 or (was[i + 4] or 0) + (turn - (was[i + 4] or 0)) * 0.5; was[i + 4] = soft; fast[i + 1] = clamp(math.floor(soft / 2 + 0.5), -127, 127)
        if i == 0 then local c, d = 1 - 2 * (y * y + s * s), 2 * (x * y + w * s); if c < 0 then c, d = -c, -d end; steer = math.deg(math.atan(d, c)) end end
    was.t = now; local b = gear_of(pawn)
    local id = pawn:GetFullName(); if was.id ~= id or not ok(was.pipe) then was.id = id; was.pipe = nil; local p = pawn.ExhaustParticles; if ok(p) and #p.BackfireParticleComponents > 0 then was.pipe = p.BackfireParticleComponents[1] end end
    if ok(was.pipe) and was.pipe:IsActive() then b = b + 8 end; pcall(function() if pawn:GetHandBrake() > 0.3 then b = b + 16 end end)
    return string.pack("<BBBBbbbbBBc8BB", high[1], high[2], high[3], high[4], fast[1], fast[2], fast[3], fast[4], b, soft or 0, under or NOTHING:sub(1, 8), 0, 0), steer
end
function L.pack(c) -- how this car is shown right now, for the replay
    local z, w = c.high, c.turns; if not z then return c.state.live or NOTHING end; local function s(i) return clamp(math.floor((w and w[i] or 0) / 2 + 0.5), -127, 127) end
    local t, under = c.thrown, NOTHING:sub(1, 8); if t then local b = {}; for i = 1, 4 do b[i] = string.char(t[i] | t[i + 4] << 4); b[i + 4] = string.char(math.floor(math.sqrt(t[i + 8] or 0) * 15 + 0.5) | math.floor(math.sqrt(t[i + 12] or 0) * 15 + 0.5) << 4) end; under = table.concat(b) end
    return string.pack("<BBBBbbbbBBc8BB", clamp(math.floor(z[1] * 4 + 0.5), 1, 255), clamp(math.floor(z[2] * 4 + 0.5), 1, 255), clamp(math.floor(z[3] * 4 + 0.5), 1, 255), clamp(math.floor(z[4] * 4 + 0.5), 1, 255), s(1), s(2), s(3), s(4), (c.gear or 0) + (c.burning and 8 or 0), c.live and c.live.soft or 0, under, 0, 0)
end
function L.read(c) -- the 20 bytes of this car, taken apart only when they are new. nil: nobody says how its wheels stand
    local b = c.state.live; if b == c.live_raw then return c.live end; c.live_raw = b; if not b or b:byte(1) == 0 then c.live = nil; return nil end
    local a = { string.unpack("<BBBBbbbbBBBBBBBBBB", b) }; local u = {}; for i = 1, 4 do local n, s = a[10 + i], a[14 + i]; u[i] = n & 15; u[i + 4] = n >> 4; u[i + 8] = ((s & 15) / 15) ^ 2; u[i + 12] = ((s >> 4) / 15) ^ 2; if u[i] > MANY then u[i] = 0 end; if u[i + 4] > MANY then u[i + 4] = 0 end end; c.live = { high = { a[1] / 4, a[2] / 4, a[3] / 4, a[4] / 4 }, turns = { a[5] * 2, a[6] * 2, a[7] * 2, a[8] * 2 }, gear = a[9] & 7, fire = a[9] & 8 > 0, hand = a[9] & 16 > 0, soft = a[10], under = u }; return c.live
end

-- ---------------------------------------------------------------- springs, for a car that only knows the middle of the road
-- c.lie: height, lean and nose of the body, then how fast each moves, then where the road and the driving want them
function L.want(c, p, h, lean, nose) -- it dives when it brakes, squats when it pulls away and leans out of a bend
    local a = math.rad(p.yaw); local cx, cy, s = math.cos(a), math.sin(a), c.state; local side, along = s.ax * cx + s.ay * cy, -s.ax * cy + s.ay * cx
    lean = lean + clamp(side * 0.0022, -3, 3); nose = nose - clamp(along * 0.0018, -2, 2); local l = c.lie; if not l or math.abs(l[1] - h) > 60 then c.lie = { h, lean, nose, 0, 0, 0, h, lean, nose } else l[7] = h; l[8] = lean; l[9] = nose end
end
local function turn(a) return (a + 180) % 360 - 180 end
function L.spring(c, dt)
    local l = c.lie; if not l then return end; dt = math.min(dt, 0.1); local n = math.ceil(dt / 0.02); local d = dt / math.max(1, n)
    for _ = 1, n do for i = 1, 3 do local off = l[i + 6] - l[i]; if i > 1 then off = turn(off) end; local w, damp = i == 1 and 15 or 13, i == 1 and 11 or 9; l[i + 3] = l[i + 3] + (off * w * w - l[i + 3] * damp) * d; l[i] = l[i] + l[i + 3] * d end end
end

-- ---------------------------------------------------------------- the soft shadow under a car
-- The game darkens the road by how high each tyre is above it, and asks the hidden body, kilometres up: that made a black patch. It writes into whatever
-- material its own shadow has, so that one is switched off and these cars get another, which the game knows nothing of.
local TYRES = { "External_Tire_FL_Data", "External_Tire_FR_Data", "External_Tire_RL_Data", "External_Tire_RR_Data" }; local GS = StaticFindObject("/Script/Engine.Default__GameplayStatics")
function L.shadow(c)
    local d = c.actor.ShadowPlane; if not ok(d) then return end; d:SetVisibility(false, false); local old = d:GetDecalMaterial(); if not ok(old) or not ok(old.Parent) or not ok(d.AttachParent) or d.AttachParent:GetAddress() ~= c.pivot:GetAddress() then return end
    local z, l, r = d.DecalSize, d.RelativeLocation, d.RelativeRotation; local new = GS:SpawnDecalAttached(old.Parent, { X = z.X, Y = z.Y, Z = z.Z }, c.pivot, NONE, { X = l.X, Y = l.Y, Z = l.Z }, { Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll }, 0, 0); if not ok(new) then return end
    new:SetFadeScreenSize(d.FadeScreenSize); local m = new:CreateDynamicMaterialInstance(); if not ok(m) then new:SetVisibility(false, false); return end
    for _, k in ipairs(TYRES) do local v = old:K2_GetVectorParameterValue(N[k]); m:SetVectorParameterValue(N[k], { R = 0.02, G = v.G, B = 0.7, A = v.A }) end; c.shade = new
end

-- ---------------------------------------------------------------- sound
local LOUD = 0.6 -- three more engines at full volume are more than the mix can take
-- The game's sound breaks up (a rattle) when more than eight or so of these play at once. So the nearest car has them all, the next one two, the last only its engine.
local KINDS = { { "EngineEvent", 120, 1, 3, 40000 }, { "ExhaustEvent", -190, 1, 2, 40000 }, { "TransmissionEvent", 60, 1, 1, 5000 }, { "Turbo1Event", 130, 1, 1, 7000 }, { "WheelsEvent", -20, 0.9, 1, 6000 } } -- event, how far ahead of the middle of the car, how loud, up to which place by distance, up to which distance (cm)
function L.rank(cars, now) -- twice a second; a car has to be clearly nearer to take the place of another
    if now < (L.ranked or 0) and L.ranked - now < 2 then return end; L.ranked = now + 0.5; local list = {}; for _, c in pairs(cars) do if c.p and not c.gone then list[#list + 1] = c; c.by = c.far * (0.75 + 0.1 * (c.rank or 3)) else c.rank = nil end end
    table.sort(list, function(a, b) return a.by < b.by end); for i, c in ipairs(list) do c.rank = i end
end
local MARK = -0.5 -- dB, on the volume of an engine, exhaust or tyre: tells ours from the game's
local function value(x, k) local u, f = {}, {}; Snd:EventInstanceGetParameterValue(x, N[k], u, f); return type(u.UserValue) == "number" and u.UserValue or nil end
local function each(a, e, f) for _, x in ipairs(Snd:FindEventInstances(a, e)) do x = x.get and x:get() or x; f(x) end end
-- The game lets the engine of the hidden body idle, and plays its tyres, springs, wind and gearbox too, unheard. All that is stopped.
function L.silence(c, pc)
    local a = c.actor; local rpm = a:GetRPMS(); local mine = pc.Pawn:GetRPMS(); if not c.muted and rpm > 100 and math.abs(mine - rpm) >= 3 then local all = true -- another car here may have the same engine: it is the one that turns as fast as ours
        for _, k in ipairs({ "EngineEvent", "ExhaustEvent" }) do local e = a.CarAudio[k]; if ok(e) then local done = false; each(a, e, function(x) if math.abs((value(x, "rpmEngine") or 0) - rpm) < 3 and math.abs((value(x, "volCoef") or 0) - MARK) > 0.1 then Snd:EventInstanceStop(x, false); done = true end end); all = all and done end end; c.muted = all end
    if not c.hushed and a:GetVelocityCMS().Z < -9000 then c.hushed = true -- nothing on the road is as fast as a falling body
        for _, k in ipairs({ "WheelsEvent", "SuspensionEvent", "TransmissionEvent", "AeroEvent" }) do local e = a.CarAudio[k]; if ok(e) then each(a, e, function(x) if (value(x, "speedVehicle") or 0) > 80 then Snd:EventInstanceStop(x, false) end end) end end
    end
end
-- which ground the tyres are heard on: the same as under your own
local GROUND = { "sfcVolAsph", "sfcVolGrvl", "sfcVolGras", "sfcVolSnow", "sfcVolSand", "SurfaceOffTrack", "sfcWet", "sfcSnow" }; local under, under_of, ear, ear_at = { sfcVolGrvl = 1 }, nil, nil, 0
function L.listen(pawn, now) -- once a second
    if now < ear_at and ear_at - now < 3 then return end; ear_at = now + 1; local id = pawn:GetFullName(); if under_of ~= id then under_of = id; ear = nil end
    if not ear or not Snd:EventInstanceIsValid(ear) then ear = nil; local e = pawn.CarAudio.WheelsEvent; if ok(e) then each(pawn, e, function(x) if not ear and (value(x, "speedVehicle") or 999) < 80 and math.abs((value(x, "volCoef") or MARK) - MARK) > 0.1 then ear = x end end) end end
    if ear then for _, k in ipairs(GROUND) do under[k] = value(ear, k) or under[k] end end
end
local function set(s, k, v, step) local last = s.was[k]; if last and math.abs(last - v) < (step or 0.02) then return end; s.was[k] = v; s.o:SetParameter(N[k], v) end
local function prime(s, i, audio) -- what stays the same for the whole drive
    if i < 3 then set(s, "volCoef", MARK) elseif i == 3 then set(s, "volTransmissionIn", audio.TransmissionInVolCoef); set(s, "volTransmissionOut", audio.TransmissionOutVolCoef); set(s, "forwardBackTransmission", 1)
    elseif i == 4 then set(s, "volTurboBov", audio.Turbo1BovVolCoef); set(s, "volTurboHiss", audio.Turbo1HissVolCoef); set(s, "volTurboSpindle", audio.Turbo1SpindleVolCoef); set(s, "pitchCoef", audio.Turbo1PitchCoef)
    elseif i == 5 then set(s, "volCoef", MARK); set(s, "racingLine", 3); set(s, "load", 1) end
end
local function start(c, i) local kind = KINDS[i]; local audio = c.actor.CarAudio; local e = audio[kind[1]]; if not ok(e) then return false end; local o = Snd:PlayEventAttached(e, c.pivot, NONE, { X = 0, Y = kind[2], Z = 50 }, 0, true, true, true); if not ok(o) then return false end
    local s = { o = o, loud = LOUD * kind[3], was = {} }; s.vol = 0; o:SetVolume(0); prime(s, i, audio); return s
end
function L.quiet(c) for _, s in pairs(c.sound or {}) do if s and ok(s.o) then s.o:Stop() end end; c.sound = nil end -- a car that has left: even at volume 0 its engine would cost the mix as much
function L.volume(c, on) for _, s in pairs(c.sound or {}) do if s and ok(s.o) then s.vol = on and s.loud or 0; s.o:SetVolume(s.vol) end end end
function L.sound(c, p, far, dt) -- the news comes in steps; an engine glides
    c.rpm = c.rpm and c.rpm + (p.rpm - c.rpm) * math.min(1, dt * 14) or p.rpm; c.load = c.load and c.load + (p.gas - c.load) * math.min(1, dt * 8) or 0; local list = c.sound; if not list then list = {}; c.sound = list end
    for i, kind in ipairs(KINDS) do local s = list[i]; local on = (c.rank or 9) <= kind[4] and far < kind[5] * (s and 1.2 or 1)
        if on and s == nil then s = start(c, i); list[i] = s end -- they come and go softly
        if s then local want = on and not c.still and s.loud or 0; if s.vol ~= want then local d = dt * 2; s.vol = math.abs(want - s.vol) <= d and want or s.vol + (want > s.vol and d or -d); if ok(s.o) then s.o:SetVolume(s.vol) end end; if not on and s.vol == 0 then if ok(s.o) then s.o:Stop() end; list[i] = nil end end end -- a stopped one deletes itself
    local rpm = math.max(600, c.rpm); local pulse = c.pulse or {}; for i = 1, 2 do local s = list[i]; if s and ok(s.o) then set(s, "rpmEngine", rpm, 4); set(s, "loadEngine", c.load); set(s, "torqueEngine", c.load * 0.9); if i == 2 then set(s, "triggerOverrun", pulse.over or 0, 0.01); set(s, "triggerOffThrottle", pulse.off or 0, 0.01); set(s, "triggerGearUp", pulse.up or 0, 0.01) end end end
    c.sounded = (c.sounded or 0) + 1; if c.sounded % 3 ~= 0 then return end; --[[ a count of its own: main.lua keeps a time in c.heard, and with that this was never the third time ]] dt = dt * 3; local v = math.sqrt(p.vx * p.vx + p.vy * p.vy) / 100
    local s = list[3]; if s and ok(s.o) then set(s, "rpmTransmissionIn", rpm, 10); set(s, "rpmTransmissionOut", v * 230, 10); set(s, "speedVehicle", v, 0.1); set(s, "torqueEngine", c.load * 0.9) end
    s = list[4]; if s and ok(s.o) then local want = c.load * clamp((rpm - 2000) / 3000, 0, 1); c.boost = (c.boost or 0) + (want - (c.boost or 0)) * math.min(1, dt * (want > (c.boost or 0) and 3 or 8)); set(s, "pressureTurbo", c.boost); set(s, "rpmTurboSpindle", 10300 + 98000 * c.boost, 200); set(s, "rpmSuperchargerSpindle", rpm, 20); set(s, "eventTrigger", c.load < 0.15 and 1 or 0) end
    s = list[5]; if s and ok(s.o) then for _, k in ipairs(GROUND) do set(s, k, under[k] or 0) end; set(s, "speedVehicle", v, 0.1); local a = math.rad(p.yaw); local across = math.abs(p.vx * math.cos(a) + p.vy * math.sin(a)) / 100; local lat = v > 1.5 and clamp(across / v * 2, 0, 1) or 0
        local lon = 0; if c.turns then local ahead = math.sqrt(math.max(0, v * v - across * across)); for i = 1, 4 do lon = math.max(lon, math.abs(math.abs(c.turns[i]) * 0.32 - ahead) / math.max(4, ahead)) end end; set(s, "latSkidIntensity", lat); set(s, "latSlideVel", clamp(across / 12, 0, 1)); set(s, "lonSkidIntensity", clamp(lon - 0.05, 0, 1)); set(s, "brakePedal", p.brake or 0) end
end

-- ---------------------------------------------------------------- flames from the exhaust: when the throttle is let go at high revs and with every gear up, as the game does it
function L.fire(c, p, now)
    local live = c.live; local gear = live and live.gear or c.gear or 0; local pulse = c.pulse or {}; c.pulse = pulse; local bang = false
    if not live then if c.rpm_was and c.rpm_was - p.rpm > 60 and p.gas > 0.5 and p.rpm > 3000 and now > (c.shift or 0) then gear = gear % 5 + 1; c.shift = now + 0.8 end; c.rpm_was = p.rpm end -- a test driver doesn't say its gear: the revs drop with the throttle open
    if c.gear and gear ~= c.gear and gear > c.gear and gear < 7 and p.rpm > 2500 then pulse.up = 1; pulse.till = now + 0.12; bang = true end; c.gear = gear
    if (c.pedal or 0) > 0.6 and p.gas < 0.25 and p.rpm > 2800 then pulse.over = clamp(p.rpm / 10000, 0, 0.75); pulse.off = p.rpm > 6200 and pulse.over or 0; pulse.till = now + 0.15; bang = true; c.more = p.rpm > 4200 and math.random(0, 2) or 0; c.pedal = 0 elseif p.gas > 0.25 then c.pedal = p.gas end
    if pulse.till and now >= pulse.till then pulse.up = nil; pulse.over = nil; pulse.off = nil; pulse.till = nil; if (c.more or 0) > 0 then c.more = c.more - 1; c.pop = now + 0.05 + math.random() * 0.1 end end
    if c.pop and now >= c.pop then c.pop = nil; pulse.over = clamp(p.rpm / 10000, 0.25, 0.7); pulse.till = now + 0.1; bang = true end
    if live then bang = live.fire and not c.lit_fire; c.lit_fire = live.fire end; c.burning = pulse.till ~= nil; if not bang or c.far > 20000 then return end
    local pipes = c.fires or {}; for i = 1, #pipes do local b = pipes[i]; if ok(b) then if not c.pipes then local fire = StaticFindObject("/Game/Effects/Vehicles/Exhaust/NS_ExhaustBackfire.NS_ExhaustBackfire"); if ok(fire) then b:SetAsset(fire, true) end end; b:Activate(true) end end; c.pipes = true
end
return L
