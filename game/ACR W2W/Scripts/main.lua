-- ACR W2W, the part inside Assetto Corsa Rally: shows the other players' cars on your stage and runs the start.
-- The network runs in the library in the net folder, inside the game too; both talk through small files in the link folder. No game file is changed.
-- It only does something in Free Practice, offline, while you are in a race of the Wheel to Wheel page: nothing it does can reach the game's own leaderboards or lobbies.
local U = require("UEHelpers"); local M = require("motion"); local contact, loading, course = require("contact"), require("loading"), require("course"); local N, F = require("notes"), require("finish"); local tape, scars, dust = require("replay"), require("damage"), require("dust"); local life, names = require("life"), require("tags")
local here = debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*[/\\])") or ""
local log; do local n = 0; pcall(function() io.open(here .. "../link/said.txt", "wb"):close() end) --[[ what the last game said is in w2w.log already ]] function log(s) s = tostring(s):gsub("[A-Za-z]:[\\/][^\n\"']*[\\/]", ""); print("[ACR W2W] " .. s .. "\n"); n = n + 1; if n > 500 then return end; pcall(function() local f = io.open(here .. "../link/said.txt", n == 1 and "wb" or "ab"); if f then f:write((s:gsub("[\r\n]+", " / ")), "\n"); f:close() end end) end end --[[ the library puts it into w2w.log too: one file tells it all ]] -- never a folder of this PC: players post this log, and the folder may have their name in it
local link = here .. "../link/"
require("door").open(here, log) -- without it the page in the menu still comes, and says why

local G, K, KM = StaticFindObject("/Script/Engine.Default__GameplayStatics"), StaticFindObject("/Script/Engine.Default__KismetSystemLibrary"), StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
local function ok(o) return o and o:IsValid() or false end
local pc -- the player's controller: looking it up costs a third of a millisecond, so that is done ten times a second and not for every use
local said = {}
local function try(what, f) local good, e = pcall(f); if not good then e = what .. ": " .. tostring(e); if not said[e] then log(e) end; said[e] = (said[e] or 0) + 1 end; return good end
local function live(class) for _, o in ipairs(FindAllOf(class) or {}) do if ok(o) then local n = o:GetFullName(); if not n:find("Default__") and (n:find("Transient") or n:find("PersistentLevel")) then return o end end end end

-- ------------------------------------------------------------------ the two files
local HEAD, CAR = "<I4BBBBBBI4dfdc24c96" .. ("f"):rep(7), "<BBBBc24c64dfI4d" .. ("f"):rep(24) .. "c32Bc20c42" -- the last numbers of the head: the time at the end of each sector, and the ping; of a car the time at the end of each sector, then the damage, whether they stand at the marshal, and the parts of life.lua and contact.lua
local inn, out, in_seq, in_at, out_seq, app = nil, nil, 0, -100, 0, nil
local function text(s) return s:match("^[^%z]*") end
local function read_app(now)
    if not inn then local f = io.open(link .. "in.bin", "rb"); if not f then return end; f:setvbuf("no"); inn = f end
    inn:seek("set", 0); local b = inn:read(3072); if not b or #b < 3072 then inn:close(); inn = nil; return end
    local seq = string.unpack("<I4", b); if seq == in_seq or string.unpack("<I4", b, 3069) ~= seq then return end; in_seq = seq; if seq == 0 then app = nil; return end; in_at = now
    local a, at, count = { cars = {}, splits = {} }, nil, nil; local x = a.splits
    _, a.on, a.phase, a.host, a.slot, count, a.laps, a.race, a.go, a.gap, a.finish, a.name, a.note, x[1], x[2], x[3], x[4], x[5], x[6], a.ping, at = string.unpack(HEAD, b); a.on = a.on == 1; a.id = a.host >> 1; a.host = a.host & 1 == 1; a.name = text(a.name); a.note = text(a.note); a.count = count
    for i = 1, math.min(9, count - 1) do
        local x = {}; local c, s = { splits = x }, {}; c.used, c.id, c.slot, s.flags, c.name, c.car, c.finish, c.ping, s.seq, s.t, s.x, s.y, s.z, s.pitch, s.yaw, s.roll, s.vx, s.vy, s.vz, s.ax, s.ay, s.yr, s.steer, s.s, s.rpm, s.gas, s.brake, s.lamps, x[1], x[2], x[3], x[4], x[5], x[6], c.damage, c.home, s.live, s.touch, at = string.unpack(CAR, b, at); c.home = c.home == 1
        c.name = text(c.name); c.car = text(c.car); c.state = s; if c.used == 2 or c.used == 1 then a.cars[#a.cars + 1] = c end
    end
    app = a
end
local function z(s, n) s = s:sub(1, n - 1); return s .. ("\0"):rep(n - #s) end
local function tell(now, on, begin, race, finish, stage, car, f, damage, home, live, touch)
    if not out then out = io.open(link .. "out.bin", "r+b"); if not out then return end; out:setvbuf("full", 1024) end; out_seq = out_seq % 4000000000 + 1
    local b = string.pack("<I4dBI4I4dc64c64" .. ("f"):rep(24), out_seq, now, on and 1 or 0, begin, race, finish, z(stage, 64), z(car, 64), table.unpack(f)); b = b .. (damage or ("\0"):rep(32)) .. string.char(home and 1 or 0) .. (live or ("\0"):rep(20)) .. (touch or ""); b = b .. ("\0"):rep(348 - #b) .. string.pack("<I4", out_seq)
    out:seek("set", 0); out:write(b); out:flush()
end
local menu = require("menu")(link, log, try, live)
local ZERO = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -1, -1, -1, -1, -1, -1 }

-- ------------------------------------------------------------------ the stage
local road, line, finish_at, stage, spline, marks = {}, 0, 0, "", nil, {} -- a point every 3 m, cm
local loop = nil -- a stage that goes round: { long = one lap, laps, marks = the sectors of the first lap, per = how many laps stand in one column of the results }. Its road is laid out in one long line, lap after lap, so that everything else goes on as on any stage
local function point(s) local i = math.max(1, math.min(#road - 0.01, s / 300 + 1)); local a, b, t = road[i // 1], road[i // 1 + 1], i % 1; return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t end
local function ahead(s, reach) local x1, y1, z1 = point(s - reach); local x2, y2, z2 = point(s + reach); return x2 - x1, y2 - y1, z2 - z1 end
local function columns() if loop and loop.laps > 1 then local t = {}; for k = 1, #marks - 1 do local a, b = (k - 1) * loop.per + 1, math.min(loop.laps, k * loop.per); t[k] = a == b and "Lap " .. a or "Laps " .. a .. "-" .. b end; return t end; local t = {}; for k = 1, #marks - 1 do t[k] = "Sector " .. k end; return t end
local circuits, facing, tries = {}, {}, {}
local function is_circuit(name, c) -- what the game's table says of the stage, for modded ones too; without a word there, what its road looks like
    if circuits[name] == nil then local said; pcall(function() said = StaticFindObject("/Game/Data/Database/Main/TrackSelection/DT_TracksVariants.DT_TracksVariants"):FindRow(name).bIsCircuit end); local mod = said == false and menu and menu.modded(name); if mod then said = nil end -- a map from a mod may go round without its entry saying so: ACR Launcher writes the entry itself. There the road decides, and for everybody the same
        local a, b = c:GetLocationAtDistanceAlongSpline(0, 1), c:GetLocationAtDistanceAlongSpline(c:GetSplineLength(), 1); local shut = c:IsClosedLoop() or (a.X - b.X) ^ 2 + (a.Y - b.Y) ^ 2 < (said and 10000 or 2000) ^ 2; circuits[name] = shut and said ~= false; if menu then menu.round[name:lower()] = circuits[name] end; if mod then log("the list says that " .. name .. " is no circuit, its road " .. (shut and "goes round: laps count" or string.format("doesn't go round: its ends are %.0f m apart", math.sqrt((a.X - b.X) ^ 2 + (a.Y - b.Y) ^ 2) / 100))) end; if shut and said == false then log("the road of " .. name .. " goes round (" .. (c:IsClosedLoop() and "a closed line" or "its ends are near each other") .. "), but the game's list says it is no circuit: no laps") end end; return circuits[name]
end
local function faces(name, c, pawn) -- which way round the cars stand at the start: only asked when the sectors don't tell it
    if facing[name] then return facing[name] end; local way = 1; pcall(function() local l, a = pawn:K2_GetActorLocation(), math.rad(pawn:K2_GetActorRotation().Yaw); local d = c:GetDistanceAlongSplineAtSplineInputKey(c:FindInputKeyClosestToWorldLocation(l)); local long = c:GetSplineLength(); local p, q = c:GetLocationAtDistanceAlongSpline((d - 300) % long, 1), c:GetLocationAtDistanceAlongSpline((d + 300) % long, 1); if (q.X - p.X) * -math.sin(a) + (q.Y - p.Y) * math.cos(a) < 0 then way = -1 end end); facing[name] = way; return way
end
local function read_loop(name, c, at_mark, laps, way) -- half a lap before the line and half a lap after the last one belong to it too: the pits, the way back, a car that has rolled back over the line
    local long = c:GetSplineLength(); local first, list; first, way, list = course.round(at_mark, long, way); local lead = math.max(10000, long / 2); local total = lead * 2 + laps * long
    loop = { long = long, laps = laps, marks = {}, per = math.max(1, math.ceil(laps / 6)) }; for i, d in ipairs(list) do loop.marks[i] = lead + d end
    road = {}; for s = 0, total, 300 do local p = c:GetLocationAtDistanceAlongSpline((first + (s - lead) * way) % long, 1); road[#road + 1] = { p.X, p.Y, p.Z } end
    line = lead; finish_at = lead + laps * long; marks = loop.marks; if laps > 1 then marks = { lead }; for k = loop.per, laps + loop.per - 1, loop.per do marks[#marks + 1] = lead + math.min(laps, k) * long end end
    course.lay(road, long); F.stage(nil, finish_at, total); return first
end
local function write_road() local t = { string.format("%s %.1f %.1f", (stage:gsub(" ", "~")), line, finish_at) }; for i = 2, #marks do t[1] = t[1] .. string.format(" %.1f", marks[i]) end; for _, q in ipairs(road) do t[#t + 1] = string.format("%.1f %.1f %.1f", q[1], q[2], q[3]) end; local f = io.open(link .. "road.txt", "w"); if f then f:write(table.concat(t, "\n") .. "\nend\n"); f:close() end end
local function read_road(name)
    local a = live("SplinesActor"); if not a then return end; local c = a.CenterSpline; if not ok(c) then return end; loop = nil; tries[name] = (tries[name] or 0) + 1; local late = tries[name] > 40 -- ten seconds: what isn't there by now doesn't come any more, as in a modded stage
    local function at(o) local l = o:K2_GetActorLocation(); if l.X == 0 and l.Y == 0 then return nil end; return c:GetDistanceAlongSplineAtSplineInputKey(c:FindInputKeyClosestToWorldLocation(l)) end
    local round = is_circuit(name, c); local first, last, most, many = nil, nil, 0, 0; local at_mark = {}; for _, o in ipairs(FindAllOf("RaceSector") or {}) do if ok(o) and o:GetFullName():find("PersistentLevel") then local d = at(o); if d then at_mark[o.Index + 1] = d; many = many + 1; if o.Index == 0 then first = d elseif o.Index > most then most = o.Index; last = d end elseif not late then return end end end
    if round then if many == 0 and not late then return end; read_loop(name, c, at_mark, math.max(1, math.min(20, app and app.laps or 1)), faces(name, c, pc.Pawn)); stage = name; write_road(); log(string.format("circuit %s: %d laps of %.2f km, %d sectors", name, loop.laps, loop.long / 100000, #loop.marks - 1)); return end
    if not first or not last or last <= first then if late and tries[name] % 200 == 41 then log("stage " .. name .. " has no start or no finish: no race here") end; return end
    road = {}; for d = 0, c:GetSplineLength(), 300 do local p = c:GetLocationAtDistanceAlongSpline(d, 1); road[#road + 1] = { p.X, p.Y, p.Z } end
    local m = {}; for i = 1, most + 1 do if at_mark[i] and (#m == 0 or at_mark[i] > m[#m]) then m[#m + 1] = at_mark[i] end end
    line, finish_at, stage, marks = first, last, name, m; course.lay(road, nil); F.stage(at, last, c:GetSplineLength()); write_road(); log(string.format("stage %s: %d points, %.1f km from start to finish", name, #road, (last - first) / 100000))
end

-- ------------------------------------------------------------------ the other cars
local CARS = {}; for n in ([[AlfaRomeoGiuliaGTA1300Junior/AlfaRomeoGiuliaGTAJunior1300 AlpineA110/AlpineA110 AudiQuattroGr4/AudiQuattroGr4 CitroenXsaraWRC/CitroenXsaraWRC Fiat124Abarth/Fiat124Abarth Fiat131Abarth/Fiat131Abarth
    HyundaiI20NRally2/HyundaiI20NRally2 LanciaDeltaHFIntegraleEvo/LanciaDeltaHFIntegraleEvo LanciaDeltaS4Evo2GroupS/LanciaDeltaS4Evo2GroupS LanciaDeltaS4GroupB/LanciaDeltaS4GroupB LanciaFulviaCoupeHF/LanciaFulviaCoupeHF LanciaRally037Evo2/LanciaRally037Evo2
    LanciaStratosHF/LanciaStratosHF MiniCooperS1275/MiniCooperS1275 Peugeot206WRC/Peugeot206WRC Peugeot208Rally4/Peugeot208Rally4 Peugeot306IIMaxi/Peugeot306IIMaxi SkodaFabiaRSRally2/SkodaFabiaRSRally2 SubaruImprezaS3/SubaruImprezaS3 VWPoloGTIR5/VWPoloGTIR5]]):gmatch("%S+") do CARS[n] = true end
local WHEELS = { "LF", "RF", "LR", "RR" }
-- The game's own rally cars, placed picture by picture where their driver has them. The game can't make such a car without a body in its physics, and a body
-- nobody steers ends up in banks, on its side or in another car: that took the game's one thread for physics so long that everything stood still. So the
-- bodies are kept far up in the sky, where they touch nothing, and height, tilt, wheels and dust of the cars you see come from the road under them.
local UNSEEN = { "SplineTracker", "Respawn", "CarInputController", "VRChaseCameraSpringArmFar", "VRChaseCameraSpringArmNear", "GaugeCockpit", "CockpitLighting" } -- of no use in somebody else's car
local FINE = { "CarFX", "VehicleFXMaskZone", "FrontWindshieldComponent", "RearWindShieldComponent", "LeftSideWindShieldComponent", "RightSideWindShieldComponent", "Wipers" } -- can't be seen from far away
local CREW = { "Driver", "CoDriver", "Pacenotes", "DriverAnimations", "CoDriverAnimations" } -- once they sit they stay as they are; and all that hangs on them
local SKY, NEST, DEEP = 2000000, 5000, 1500000 -- how high the bodies are, cm; how far apart; how far one may fall before it is put up again (that takes minutes)
local Snd = StaticFindObject("/Script/FMODStudio.Default__FMODBlueprintStatics"); local NONE = FName("None"); local RPM, LOAD = FName("rpmEngine"), FName("loadEngine")
local others, me, last = {}, {}, 0 -- by player id; you; the time of the last picture
local function turn(a) return (a + 180) % 360 - 180 end
-- No car is ever destroyed while the stage is there. The game numbers its cars, gives a destroyed car's number to the next one, and still finds the old car under it: that crashed the game. So a car nobody needs waits unseen for the next player with the same car.
local quiet, spare, nests = 0, 0, 0 -- no car is made before this moment; and a number for cars that wait
local function forget(c) c.actor = nil; c.sound = nil; c.high = nil; c.pivot = nil; c.pos = nil; c.soft = nil; c.good = nil; c.at = nil; c.arms = nil; c.looked = nil end -- all that was done to the old car has to be done to the new one
local function ticks(a, list, on) for _, k in ipairs(list) do pcall(function() if ok(a[k]) then a[k]:SetComponentTickEnabled(on) end end) end end
-- The car keeps an empty part where its shape was. With nothing there the game crashed when the car touched something or came to a marshal's tape: it asks that part whose shape it is.
local function empty_shape(a) local m = a.p_mesh_colliders_manager; if not ok(m) then return end; local new = StaticConstructObject(m:GetClass(), a); m:K2_DestroyComponent(a); a.p_mesh_colliders_manager = new end
-- The game's marshal tape looks into every car that comes near, for the very part that is taken out of these cars in `show`: that crashed the game. So tape must never notice them.
local function unseen_by_tape(a) for _, e in ipairs(a:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.PrimitiveComponent"))) do local o = e.get and e:get() or e; if o:IsValid() then o:SetGenerateOverlapEvents(false) end end end
-- What a car throws up, its flames and its sparks are written down for the replay by parts of these names, and those of the last car made took the place of yours: your own car had no dirt or snow in the replay. The others get theirs from dust.lua and life.lua.
local THROWN = { "WheelSurfaceParticles", "ExhaustParticles", "CarCollisionParticles", "BrakesParticles", "EngineParticles" }
local function throws_nothing(c, a) c.fires = {}; pcall(function() local f = a.ExhaustParticles.BackfireParticleComponents; for i = 1, #f do c.fires[i] = f[i] end end); for _, k in ipairs(THROWN) do local o = a[k]; if ok(o) then local new = StaticConstructObject(o:GetClass(), a); o:K2_DestroyComponent(a); a[k] = new end end end
local function spawn(c, p)
    local name = CARS[c.car] and c.car or "CitroenXsaraWRC/CitroenXsaraWRC"; if name ~= c.car then log("no such car here: " .. c.car) end -- a car mod only they have
    local dir, n = name:match("^(.-)/(.+)$"); local path = "/Game/Data/Vehicles/" .. dir .. "/BC_" .. n .. ".BC_" .. n .. "_C"; local class = StaticFindObject(path); if not ok(class) then LoadAsset(path); class = StaticFindObject(path) end; if not ok(class) then c.failed = 20; log("can't load " .. path); return end
    nests = nests + 1; c.top = p.z + SKY + nests * NEST; local t = { Translation = { X = p.x, Y = p.y, Z = c.top }, Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Scale3D = { X = 1, Y = 1, Z = 1 } }; local a = G:BeginDeferredActorSpawnFromClass(U.GetWorld(), class, t, 1, nil, 0); if not ok(a) then c.failed = 5; return end
    -- not solid for the game's car physics: that threw cars into the air at the lightest touch. Contact is done in `touch`
    try("shape", function() a.p_box_colliders_manager.BoxCollidersParameters:Empty() end) -- the other half goes in `show`: the game needs it while the car is made
    a.bInitializePhysics = true; a.AutoPossessAI = 0; a.AutoPossessPlayer = 0; G:FinishSpawningActor(a, t, 0); a:SetActorEnableCollision(false); a:SetActorHiddenInGame(true); ticks(a, UNSEEN, false) -- the physics has its own collisions
    unseen_by_tape(a)
    c.muted = nil; c.hushed = nil; c.pipes = nil; c.actor = a; c.age = 0; c.fine = true; c.off = 0; c.steer = 0; c.spin = 0; log("car of player " .. tostring(c.id) .. ": " .. n)
end
-- lamps: the glass of a car's lights has a switch for each kind
local LAMPS = { "Lights_FL_Component", "Lights_FR_Component", "Lights_RL_Component", "Lights_RR_Component", "Boot_Component" }
local LOW, HIGH, BRAKE, BACK = FName("CarLights_LowBeamIntensity"), FName("CarLights_HighBeamIntensity"), FName("CarLights_BrakeIntensity"), FName("CarLights_ReverseIntensity")
local function lamps_of(a, part)
    local t, o = {}, a[part]; if not ok(o) then return t end
    for i = 0, o:GetNumMaterials() - 1 do local m = o:GetMaterial(i); if ok(m) and m:GetFName():ToString():find("Light") and m:GetClass():GetFName():ToString() == "MaterialInstanceDynamic" then t[#t + 1] = m end end; return t
end
local own = { value = 0 }
function own.leap(o, s, now) -- for the log: another car that is suddenly somewhere else, and how far along the road that is
    local w = o.motion.last; if not w or w.seq == s.seq then return end; local far, d = math.sqrt((s.x - w.x) ^ 2 + (s.y - w.y) ^ 2), math.max(0, s.t - w.t)
    if far > 1500 + 1.5 * d * math.sqrt(math.max(w.vx ^ 2 + w.vy ^ 2, s.vx ^ 2 + s.vy ^ 2)) and not (o.leapt and now - o.leapt < 1 and now >= o.leapt) then o.leapt = now; log(string.format("the car of player %d leapt %d m, from %.2f to %.2f km, %.1f s after the news before", o.id, math.floor(far / 100 + 0.5), w.s / 100000, s.s / 100000, d)) end
end
-- For the log: your own car is suddenly somewhere else, turned round or stopped dead. Who did it, where, how near the others were, and the hardest push of the last 2 s from a touch
function own.push(now, x, y) local p = own.pushed; local hard = math.sqrt(x * x + y * y); if not p or now - p[1] > 2 or now < p[1] or hard >= p[2] then own.pushed = { now, hard } end end
do local f = contact.push; function contact.push(pawn, n, x, y) own.push(n.t, x, y); own.took(n, x, y); return f(pawn, n, x, y) end end
function own.took(n, x, y) -- and what the game made of a push of more than 3 km/h, three pictures later: it is asked for more than twice as much, as it takes only half
    local s = own.shove; if s and n.t >= s.t and n.t - s.t < 1 then if not s.told then s.x = s.x + x; s.y = s.y + y end; return end; if x * x + y * y > 80 ^ 2 then own.shove = { t = n.t, x = x, y = y, vx = n.rx, vy = n.ry, n = 0 } end end
function own.taken(n) local s = own.shove; if not s or s.told then return end; s.n = s.n + 1; if s.n < 3 then return end; s.told = true; local l = math.sqrt(s.x ^ 2 + s.y ^ 2); if l < 1 then return end; log(string.format("a touch: your car should get %.1f km/h that way and got %.1f, it was at %d km/h", l * 0.036, ((n.rx - s.vx) * s.x + (n.ry - s.vy) * s.y) / l * 0.036, math.floor(math.sqrt(s.vx ^ 2 + s.vy ^ 2) * 0.036 + 0.5))) end
function own.jump(o, n, s, line, others, wide)
    own.taken(n); local dt = n.t - o.t; if dt <= 0 or dt > 1 or own.jumped and n.t - own.jumped < 1 and n.t >= own.jumped then return end; local was, is = math.sqrt(o.rx ^ 2 + o.ry ^ 2), math.sqrt(n.rx ^ 2 + n.ry ^ 2)
    local far, turn = math.sqrt((n.x - o.x) ^ 2 + (n.y - o.y) ^ 2), math.abs((n.yaw - o.yaw + 180) % 360 - 180); local what = far > 300 + 2 * math.max(was, is) * (dt + 0.03) and "leapt" or dt < 0.2 and turn > 60 and "was turned round" or dt < 0.2 and was - is > 1400 and "stopped dead"; if not what then return end
    own.jumped = n.t; local near; for _, c in pairs(others) do if c.pos and not c.gone then local d = math.sqrt((c.pos.X - o.x) ^ 2 + (c.pos.Y - o.y) ^ 2) / 100; if not near or d < near then near = d end end end
    local put, push = own.put, own.pushed; local ours = put and n.t >= put[1] and n.t - put[1] < 1 and put[2]; own.put = nil
    log(string.format("your car %s, moved by %s: %.1f m along the ground, %.1f m up, turned %d degrees, %d to %d km/h, in %d ms, at %.3f km, %.1f m from the middle of the road; %s; %s", what, ours or "the game", far / 100, (n.z - o.z) / 100, math.floor(turn + 0.5), math.floor(was * 0.036 + 0.5), math.floor(is * 0.036 + 0.5), math.floor(dt * 1000 + 0.5), ((s or 0) - (line or 0)) / 100000, (wide or 0) / 100,
        near and string.format("the nearest other car was %.1f m away", near) or "no other car in sight", push and n.t >= push[1] and n.t - push[1] < 2 and string.format("pushed by %d km/h %.2f s before", math.floor(push[2] * 0.036 + 0.5), n.t - push[1]) or "no push from a touch before") .. (ours and "" or "; " .. own.boxes(o.x, o.y)))
end
-- Does the game put a car back that touches the crowd? Its own names for such places, how many there are, and how far the nearest is: only looked for when a car was moved, and once on the grid
function own.boxes(x, y)
    local t = {}; for _, k in ipairs({ "CrowdCharacterRespawnBoxComponent", "RespawnBoxComponent", "RespawnPlanes" }) do
        local n, near = 0, nil; pcall(function() for _, b in ipairs(FindAllOf(k) or {}) do if ok(b) then local p = k == "RespawnPlanes" and b:K2_GetActorLocation() or k ~= "RespawnPlanes" and b:K2_GetComponentLocation(); n = n + 1; local d = math.sqrt((p.X - x) ^ 2 + (p.Y - y) ^ 2) / 100; if not near or d < near then near = d end end end end)
        t[#t + 1] = string.format("%s %d", k, n) .. (near and string.format(", nearest %.1f m", near) or "")
    end; return table.concat(t, "; ")
end
local function my_lamps(pawn, now) -- what the others should see on my car
    if now < (own.next or 0) and now > (own.next or 0) - 1 then return own.value end; own.next = now + 0.2; local id = pawn:GetFullName()
    if own.id ~= id or not ok(own.glass) then own.id = id; own.glass = lamps_of(pawn, "Lights_FL_Component")[1]; if not own.glass then return 0 end end
    own.value = (own.glass:K2_GetScalarParameterValue(LOW) > 0.01 and 1 or 0) + (own.glass:K2_GetScalarParameterValue(HIGH) > 0.01 and 2 or 0) + (pawn:GetGear():ToString() == "R" and 4 or 0); return own.value
end
local function glow(c, p, now)
    local a = c.actor; local on = math.floor(p.lamps + 0.5); local stop, back = p.brake > 0.04, on & 4 > 0
    if stop ~= c.stop then c.stop = stop; for _, m in ipairs(c.lamps) do m:SetScalarParameterValue(BRAKE, stop and 1 or 0) end end
    if back ~= c.back then c.back = back; for _, m in ipairs(c.lamps) do m:SetScalarParameterValue(BACK, back and 1 or 0) end end
    local m = c.lamps[1]; if m and now > (c.lit or 0) then c.lit = now + 0.7; local have = (m:K2_GetScalarParameterValue(LOW) > 0.01 and 1 or 0) + (m:K2_GetScalarParameterValue(HIGH) > 0.01 and 2 or 0)
        if have ~= on & 3 and (c.tries or 0) < 6 then c.tries = (c.tries or 0) + 1; a.CarLights:ServerCycleLights(false, false) elseif have == on & 3 then c.tries = 0 end end -- the switch goes round: off, low, high
end
local function hanging(a) -- where the wheels are. Until the game has worked a new car out for the first time it says nonsense, kilometres away
    local at = {}; for i = 0, 3 do local t = a:GetLocalWheelTransform(i).Translation; if math.abs(t.X) > 130 or math.abs(t.X) < 30 or math.abs(t.Y) > 220 or math.abs(t.Y) < 50 or math.abs(t.Z) > 80 then return end; at[i + 1] = { t.X, t.Y, t.Z } end; return at
end
local function whole(m, from) -- are all joints of this part where the car is? One that was worked out from such nonsense reaches up into the sky as a black line
    for i = 0, m:GetNumBones() - 1 do local l = m:GetSocketLocation(m:GetBoneName(i)); if math.abs(l.X - from.X) + math.abs(l.Y - from.Y) + math.abs(l.Z - from.Z) > 900 then return false end end; return true
end
local function settle(c) -- a few pictures later: everything that can be seen goes on one hinge, so that it can be turned on its wheels
    local a = c.actor; local pivot = a.Cameras; local leave = { SuspensionsMesh = true, Cameras = true, Mass = true, BoxOverlapComponent = true, FuelTank = true, RidePickupPointF = true, RidePickupPointR = true }; local root = a:K2_GetRootComponent():GetFName():ToString()
    for _, e in ipairs(a:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.SceneComponent"))) do
        local o = e.get and e:get() or e; local n = o:GetFName():ToString(); local up = o.AttachParent; if ok(up) and up:GetFName():ToString() == root and not leave[n] and not n:find("Niagara") then o:K2_AttachToComponent(pivot, NONE, 0, 0, 0, false) end
    end
    for _, e in ipairs(a:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.SkeletalMeshComponent"))) do
        local o = e.get and e:get() or e; local n = o:GetFName():ToString(); if n:find("_Component$") or n == "DeformableCollider" or n == "InternalMesh" then o:SetComponentTickEnabled(false) elseif n:lower():find("driver$") then o:SetComponentTickEnabled(false) end
    end
    -- No damage on this side: a knock here broke doors and bonnets off a car that is whole for its driver, and what hung loose was dragged along.
    local d = a.CarDamage; d.DamageCollisionsMultiplier = 0; d.DamageWearMultiplier = 0; d.DamageMechanicalFailuresMultiplier = 0; a.CarDeformer.ImpulseScale = 0; ticks(a, { "CarDestruction", "CarDeformer" }, false); a.CarDestruction:ResetConstrainedComponents()
    -- the car may touch loose things, the same as your own: cones, signs and poles
    unseen_by_tape(a); a:SetActorEnableCollision(true)
    ticks(a, CREW, false); for _, k in ipairs({ "EyebrowsDriver", "EyebrowsCoDriver" }) do pcall(function() if ok(a[k]) then a[k]:SetVisibility(false, false); a[k]:SetComponentTickEnabled(false) end end) end -- hair by hair, half a millisecond, under a helmet
    c.wheels = {}; for i, w in ipairs(WHEELS) do local rim = a["RimMesh_" .. w]; if ok(rim) then
            rim:K2_AttachToComponent(pivot, NONE, 1, 1, 1, false); for _, k in ipairs({ "TyreMesh_", "RimBlur_", "TyreBlur_", "Disc_" }) do pcall(function() if ok(a[k .. w]) then a[k .. w]:K2_AttachToComponent(rim, NONE, 1, 1, 1, false) end end) end
            c.wheels[#c.wheels + 1] = { rim, i - 1, i % 2 == 0, i < 3 } end end
    -- the game moves these with its hidden body, not with the one you see: a caliper ended up floating beside a door
    for _, w in ipairs(WHEELS) do local o = a["Caliper_" .. w]; if ok(o) then o:SetVisibility(false, true) end end; c.arms = a.SuspensionsMesh; if ok(c.arms) then c.arms:SetVisibility(false, false); c.arms.VisibilityBasedAnimTickOption = 0; c.arms:SetComponentTickEnabled(true) end; c.arms_at = 0; c.shown = true
    c.pivot = pivot; c.lamps = {}; a.CarLights.bAutomaticLightsEnabled = false; for _, k in ipairs(LAMPS) do for _, m in ipairs(lamps_of(a, k)) do c.lamps[#c.lamps + 1] = m end end
    pivot:SetAbsolute(true, true, false); a:SetActorHiddenInGame(false); try("shadow", function() life.shadow(c) end)
end
-- Two cars, each three circles along its length. How deep they are in each other, and which way the other one is from you.
local function keep_up(now) -- all it takes for the bodies: one look a second, and one push every few minutes. Never two in one picture
    for _, c in pairs(others) do if c.top and ok(c.actor) then local l = c.actor:K2_GetActorLocation(); if l.Z < c.top - DEEP then
        c.actor:SetPhysicsTransform({ Translation = { X = l.X, Y = l.Y, Z = c.top }, Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Scale3D = { X = 1, Y = 1, Z = 1 } }, true); c.actor:SetVelocityCMS({ X = 0, Y = 0, Z = 0 }); return end end end
end
local function away(c, on) -- a player who is gone for a moment: their car waits unseen, instead of being made anew
    if c.gone == on or not ok(c.actor) then return end; c.gone = on; if c.pivot then c.actor:SetActorHiddenInGame(on); c.actor:SetActorEnableCollision(not on) end; if on then life.quiet(c); try("dust off", function() dust.stop(c) end); c.p = nil; c.pos = nil; c.lie = nil; c.high = nil end
end
local function left_over(c) -- a car whose player is gone goes to the next one with the same car
    local here, mine = {}, nil; for _, x in ipairs(app.cars) do here[x.id] = true end; for id, o in pairs(others) do if not here[id] and o.car == c.car and ok(o.actor) and o.pivot then mine = id end end
    if mine then local o = others[mine]; others[mine] = nil; o.motion = M.new(); o.damage = nil; o.scarred = nil; o.lie = nil; o.taped = nil; return o end
end
local function show(c, p, dt, mine, now) -- every other picture: where they are
    c.p = nil; if c.failed then c.failed = c.failed - dt; if c.failed > 0 then return end; c.failed = nil end
    if c.actor and not ok(c.actor) then forget(c) end; if not c.actor then if now < quiet and quiet - now < 5 then return end; quiet = now + 1; spawn(c, p); if not c.actor then return end end; local a = c.actor
    c.age = c.age + 2; if c.age < 8 then return end; if not c.soft then c.soft = true; unseen_by_tape(a); try("shape", function() empty_shape(a) end); try("thrown", function() throws_nothing(c, a) end) end; if not c.pivot then if c.age >= 40 and hanging(a) then c.good = (c.good or 0) + 1; if c.good == 15 then try("hinge", function() settle(c) end) end end; return end; away(c, false)
    local dx, dy, dz = p.x - mine.X, p.y - mine.Y, p.z - mine.Z; local far = math.sqrt(dx * dx + dy * dy + dz * dz); c.pos = { X = p.x, Y = p.y, Z = p.z }; c.far = far
    c.p = p
end
-- The road under a car. A real player's news says how the car lies; a test driver only knows the middle of the road, so its car is laid on the ground here.
local BLACK = { R = 0, G = 0, B = 0, A = 0 }; local solid = {} -- what is no ground: the cars
local function ground(x, y, z, what) local hit = {}; if not K:LineTraceSingle(pc, { X = x, Y = y, Z = z + 90 }, { X = x, Y = y, Z = z - 160 }, 0, false, solid, 0, hit, true, BLACK, BLACK, 0) then return nil end; local name; if what then pcall(function() local m = hit.PhysMaterial; m = m.Get and m:Get() or m; if ok(m) then name = m:GetFName():ToString() end end) end; return hit.ImpactPoint.Z, name end
local HANG, SINK = 6.5, 2 -- a wheel hangs this much lower than it stands, cm; and tyres press into the road
local function measure(c) -- where the wheels sit: read from the body while it falls, so they hang
    local at = hanging(c.actor); if not at then return end; for _, q in ipairs(at) do q[3] = q[3] + HANG end
    for i, w in ipairs(WHEELS) do local r = 32; pcall(function() r = c.actor["TyreMesh_" .. w].StaticMesh:GetBounds().BoxExtent.Z end); at[i][4] = r - SINK end
    c.at = at; c.up = (at[1][4] - at[1][3] + at[2][4] - at[2][3] + at[3][4] - at[3][3] + at[4][4] - at[4][3]) / 4 -- the car's own zero above the road
    for _, w in ipairs(c.wheels) do local q = at[w[2] + 1]; w[5] = { X = q[1], Y = q[2], Z = q[3] }; w[6] = q end
end
local function by_line(c, x, y) -- a stage from a mod may have a road that can't be felt: then the line in its middle tells how high it is: the road lies about 2.5 cm under it
    local s = c.state.s; local a, b, z = point(s); local dx, dy, dz = ahead(s, 300); local n = dx * dx + dy * dy; if n == 0 then return z - 2.5 end; return z - 2.5 + dz * ((x - a) * dx + (y - b) * dy) / n
end
local function feel(c, p) -- the road under each wheel, for a car that doesn't say how it lies and how its wheels stand
    local a = math.rad(p.yaw); local cx, cy, sx, sy = math.cos(a), math.sin(a), -math.sin(a), math.cos(a); local g, loose, floor, now = {}, c.state.flags % 2 == 1, {}, last -- its X to the side, its Y ahead
    for i, q in ipairs(c.at) do local x, y, name = p.x + cx * q[1] + sx * q[2], p.y + cy * q[1] + sy * q[2]; if (c.blind or 0) < 8 or c.blind % 64 < 4 or c.felt ~= stage then g[i], name = ground(x, y, p.z + (loose and c.lie and c.lie[7] or 0), true) end
        if g[i] then c.blind = 0; c.felt = stage; floor[i] = { dust.ground(name, now) } else if c.felt ~= stage then c.blind = 0; c.felt = stage end; c.blind = c.blind + 1; if c.blind < 8 or not loose or #road < 3 then return end; g[i] = by_line(c, x, y); floor[i] = { dust.under_me() } end end; c.road = g; c.floor = floor; if not loose then return end
    local at = c.at; local wide, long = at[1][1] - at[2][1], at[1][2] - at[3][2]; local front, back = (g[1] + g[2]) / 2, (g[3] + g[4]) / 2; local lean = ((g[1] + g[3]) - (g[2] + g[4])) / 2
    local r = KM:MakeRotFromYZ({ X = sx * long, Y = sy * long, Z = front - back }, KM:Cross_VectorVector({ X = cx * wide, Y = cy * wide, Z = lean }, { X = sx * long, Y = sy * long, Z = front - back }))
    life.want(c, p, back + (front - back) * -at[3][2] / long + c.up - p.z, r.Pitch, r.Roll)
end
local function wheels_at(c, p, dt) -- how high each wheel stands in the car, and how far it has turned. p: how the car lies
    local live, high = life.read(c), c.high; if not high then high = { c.at[1][3], c.at[2][3], c.at[3][3], c.at[4][3] }; c.high = high end; local k = math.min(1, dt * 40)
    if live then for i = 1, 4 do high[i] = high[i] + (live.high[i] - high[i]) * k end
    elseif c.road then local sp, sr = math.sin(math.rad(p.pitch)), math.sin(math.rad(p.roll)); for i, q in ipairs(c.at) do local z = c.road[i] - (p.z + sp * q[1] - sr * q[2]) + q[4]; high[i] = high[i] + (math.max(q[3] - 7, math.min(q[3] + 8, z)) - high[i]) * math.min(1, dt * 25) end end
    local h = math.rad(p.yaw + 90); local roll = -(p.vx * math.cos(h) + p.vy * math.sin(h)) / c.at[1][4]; local t = c.turns or { 0, 0, 0, 0 }; c.turns = t; local spun = c.spun or { 0, 0, 0, 0 }; c.spun = spun
    for i = 1, 4 do t[i] = live and live.turns[i] or -roll; spun[i] = (spun[i] - (live and live.turns[i] * (c.pace or 1) or -roll) * dt) % (4 * math.pi) end
end
local function lay(c, p) local l = c.lie; if l and c.state.flags % 2 == 1 then return setmetatable({ z = p.z + l[1], pitch = l[2], roll = l[3] }, { __index = p }) end; return p end -- never into p itself: the network goes on from that
local function dress(c, now, turn_of, frame) -- close by every picture, further away and behind you less often
    local a, far = c.actor, c.far; if not c.p or not c.pivot or not ok(a) then return end; if not c.at then measure(c); if not c.at then return end end
    if c.arms and now > c.arms_at then c.arms_at = now + 0.5; c.looked = (c.looked or 0) + 1; if c.looked > 2 and (not ok(c.arms) or whole(c.arms, c.arms:K2_GetComponentLocation())) then if ok(c.arms) then c.arms:SetComponentTickEnabled(false); c.arms:K2_AttachToComponent(c.pivot, NONE, 0, 0, 0, false); c.arms:SetVisibility(true, false) end; c.arms = nil end end -- the arms are shaped by the body up in the sky: only when they are done they come down to the car, and stay as they are
    turn_of = turn_of + c.id; local near = far < 1200 and 1 or far < (c.ahead and 6000 or 1500) and 2 or far < 12000 and 4 or 12; if (c.rank or 1) > 5 then near = near * 2 end -- the wheels: they turn too fast to be followed. With many cars the five nearest get the most
    local move = (far < (c.ahead and 25000 or 1500) or far < dust.FAR and dust.trails(c)) and 1 or far < 25000 and 2 or 4; local wheels = turn_of % near == 0; if turn_of % move ~= 0 and not wheels then return end
    local p = M.at(c.motion, me.n and math.abs(now - me.n.t) < 0.002 and me.n.at or now); if not p then return end; if turn_of % (far < 3000 and 3 or far < 12000 and 6 or 16) == 0 or not c.lie and c.state.flags % 2 == 1 then if c.state.flags % 2 == 1 or far < 5000 and not life.read(c) then feel(c, p) end end; if c.lie and c.state.flags % 2 == 1 then life.spring(c, now - (c.sprung or now)); c.sprung = now end; p = lay(c, p)
    c.pivot:K2_SetWorldLocationAndRotation({ X = p.x, Y = p.y, Z = p.z }, { Pitch = p.pitch, Yaw = p.yaw, Roll = p.roll }, false, {}, true); if far < dust.FAR then try("flakes", function() dust.follow(c, p) end) end; if not wheels then return end
    local dt = math.min(0.2, now - (c.dressed or now)); c.dressed = now; local fine = far < (c.fine and 7000 or 6000) and (c.rank or 1) <= (c.fine and 6 or 5); if fine ~= c.fine then c.fine = fine; ticks(a, FINE, fine) end
    c.steer = c.steer + (p.steer - c.steer) * math.min(1, dt * 15)
    if far < 12000 then wheels_at(c, p, dt); local h = math.rad(c.steer) / 2; local sh, ch = math.sin(h), math.cos(h)
        for _, w in ipairs(c.wheels) do local i = w[2] + 1; w[5].Z = c.high[i]; local half = c.spun[i] / 2; local sp, cp = math.sin(half), math.cos(half); local x, y, s, o = sp, 0, 0, cp; if w[4] then x, y, s, o = ch * sp, sh * sp, sh * cp, ch * cp end -- turned by the steering
            if w[3] then x, y, s, o = y, -x, o, -s end -- the wheels on the right are the same ones the other way round
            w[1]:K2_SetRelativeTransform({ Translation = w[5], Rotation = { X = x, Y = y, Z = s, W = o }, Scale3D = { X = 1, Y = 1, Z = 1 } }, false, {}, true) end end
    if turn_of % 4 == 0 or far > 1500 then try("dust", function() dust.show(c, p, far) end) end
    if not (c.muted and c.hushed) and frame % 30 < 2 then try("silence", function() life.silence(c, pc) end) end; try("fire", function() life.fire(c, p, now) end); try("sound", function() life.sound(c, p, far, dt) end)
    if far < 30000 then try("lamps", function() glow(c, p, now) end) end
end

-- ------------------------------------------------------------------ on the screen
local FONT = "/Game/Data/UI/Fonts/Rajdhani-Medium_Font.Rajdhani-Medium_Font"
local WHITE, DARK, RED, GREY, GREEN, AMBER = { 1, 1, 1 }, { 0.01, 0.01, 0.015 }, { 0.72, 0.01, 0.01 }, { 0.5, 0.5, 0.5 }, { 0.05, 0.7, 0.1 }, { 1, 0.4, 0.02 }; local COLOUR = { { 1, 0.3, 0.02 }, { 0.05, 0.45, 1 }, { 0.1, 0.75, 0.15 }, { 0.9, 0.75, 0.02 }, { 0.7, 0.25, 0.95 }, { 0.1, 0.8, 0.8 }, { 1, 0.25, 0.5 }, { 0.85, 0.85, 0.85 }, { 0.3, 0.12, 0.03 }, { 0.5, 1, 0.3 } }
local function rgb(c, a) return { R = c[1], G = c[2], B = c[3], A = a or 1 } end
local function make(class, outer) return StaticConstructObject(StaticFindObject("/Script/UMG." .. class), outer) end
local hud
local function build_hud()
    local w = make("UserWidget", U.GetGameInstance()); w.WidgetTree = make("WidgetTree", w); local tree = w.WidgetTree; local page = make("CanvasPanel", tree); tree.RootWidget = page; local font = StaticFindObject(FONT); local h = { w = w, text = {}, was = {}, slot = {}, box = {} }
    local mid; local function place(x, y, wide, high, child, ax, ay) local s = mid:AddChildToCanvas(child); s:SetAnchors({ Minimum = { X = ax, Y = ay or 0 }, Maximum = { X = ax, Y = ay or 0 } }); s:SetPosition({ X = x, Y = y }); s:SetSize({ X = wide, Y = high }); return s end
    local function box(name, x, y, wide, high, c, a, ax, ay) local b = make("Border", tree); b:SetBrushColor(rgb(c, a)); h.box[name] = b; h.slot["b" .. name] = place(x, y, wide, high, b, ax, ay) end
    local function text(name, x, y, wide, size, c, just, ax, ay) local t = make("TextBlock", tree); if ok(font) then t.Font.FontObject = font end; t.Font.Size = size; t:SetJustification(just); if name == "under" or name == "big" then t:SetShadowOffset({ X = 1.5, Y = 1.5 }); t:SetShadowColorAndOpacity(rgb(DARK, 0.9)) end; t:SetColorAndOpacity({ SpecifiedColor = rgb(c), ColorUseRule = 0 }); h.text[name] = t; h.slot[name] = place(x, y, wide, size * 2, t, ax, ay) end
    h.tags = names.build(tree, page, make, font); local screen = require("screen"); screen.log = log; mid, h.fit = screen.layer(make, tree, page); h.view = screen.view -- the marks belong to the cars, all over the picture; the rest is on the middle one of three monitors
    box("panel", -490, 165, 450, 40, DARK, 0.72, 1); box("bar", -490, 165, 450, 4, RED, 1, 1); text("title", -476, 171, 180, 17, WHITE, 0, 1); text("clock", -186, 171, 134, 17, WHITE, 2, 1)
    for i = 1, 10 do box("dot" .. i, -476, 218 + (i - 1) * 32, 5, 22, COLOUR[i], 1, 1); text("name" .. i, -462, 212 + (i - 1) * 32, 170, 16, WHITE, 0, 1); text("part" .. i, -296, 214 + (i - 1) * 32, 104, 14, GREY, 2, 1); text("gap" .. i, -186, 212 + (i - 1) * 32, 84, 16, WHITE, 2, 1); text("ping" .. i, -98, 216 + (i - 1) * 32, 48, 12, GREY, 2, 1) end -- the last: each player's line to the host, in ms
    text("big", -400, 190, 800, 90, WHITE, 1, 0.5); text("under", -400, 350, 800, 20, WHITE, 1, 0.5); w:AddToViewport(-1); w:SetVisibility(3); h.vis = 3; h.next = 0; return h
end
local function put(name, s, c) local k = s .. (c and table.concat(c, ",") or ""); if hud.was[name] == k then return end; hud.was[name] = k; hud.text[name]:SetText(FText(s)); if c then hud.text[name]:SetColorAndOpacity({ SpecifiedColor = rgb(c), ColorUseRule = 0 }) end end
local function seen(o, name, on) local k = "v" .. name; if hud.was[k] ~= on then hud.was[k] = on; o:SetVisibility(on and 3 or 1) end end
local function clock(s) s = math.floor(s * 10 + 0.5); return string.format("%d:%02d.%d", s // 600, s // 10 % 60, s % 10) end -- rounded first: 599.97 s are 10:00.0, not 9:60.0

-- ------------------------------------------------------------------ the race
local LEAD, GAP, race, my_go, done, hold, begin, wants = 1200, 900, nil, 0, -1, nil, 0, false -- the grid: first car 12 m before the line, 9 m between cars or as much as there is room for, left and right in turn (Bridge.cs has the same)
RegisterKeyBind(Key.F9, function() wants = true end)
for i, k in ipairs({ "F5", "F6", "F7", "F8", "F10", "F1", "F2", "F3", "F4" }) do RegisterKeyBind(Key[k], function() menu.key = i end) end -- in the pause menu the host removes a player with them: kick.lua
local counting = false -- the last five seconds before the start
-- The game's own start is skipped, and then its race may never count as running: no clock, no distance, no co-driver. So that is told to it here.
local told, told_by
local splits = {} -- the time at the end of each sector, in seconds since GO
local function part(t, k) if not t[k] or t[k] <= 0 then return nil end; if k == 1 then return t[1] end; return t[k - 1] and t[k - 1] > 0 and t[k] - t[k - 1] or nil end -- the time of one sector alone
local function lap(s) return s >= 60 and string.format("%d:%04.1f", s // 60, s % 60) or string.format("%.1f", s) end
local function chime(name) pcall(function() local e = StaticFindObject("/Game/Events/Ui/Race/" .. name .. "." .. name); if ok(e) then Snd:PlayEvent2D(pc, e, true) end end) end
local flash, flash_until, flash_colour = "", 0, WHITE
local function game_clock(now)
    local d = pc.PlayerRaceSectorsTracker.RaceStateData; if not ok(d) then return end; if counting and now < my_go then d.Phase = 5; return end -- the phase in which the game's co-driver counts down
    if d.Phase >= 1 and d.Phase <= 5 then d.Phase = 6; d:OnRep_RacePhase() end
    if d.Phase ~= 6 then return end; local run = race and app.phase ~= 0 and now >= my_go and race or false; if told == run and not run then return end
    local g = told and ok(told_by) and told_by or live("BC_RaceGameState_C"); told_by = g; if run and g and told == run then local t = done >= 0 and done / 1000 or now - my_go; local still = done >= 0 and 0 or 1; local off = d.RaceStartTime - (g:GetServerWorldTimeSeconds() - t); if math.abs(d.RaceTime - t) > 0.05 * still then d.RaceTime = t end; if done >= 0 then d.RaceStartTime = g:GetServerWorldTimeSeconds() - t; return end; if math.abs(off) < 0.15 then return end end; told = run -- the game's clock falls behind a little at every hitch
    d.RaceTime = run and now - my_go or 0; if g then d.RaceStartTime = g:GetServerWorldTimeSeconds() - d.RaceTime end; d.bRaceTimeValid = (run or loop) and true or false; d:OnRep_RaceTime(); d:OnRep_RaceTimeValid()
end
-- The big clock of the game never goes back: in a second race it went on from the time of the first. So its digits are drawn here, in the same place and letters.
local digits
local function big_clock(now)
    if not digits or not ok(digits.w) then if digits and now < digits.next and digits.next - now < 5 then return end; digits = { next = now + 2 }; local w = live("WB_RaceInfo_C"); if not w or not w:GetFullName():find("Transient") then return end
        local old = w.SessionTimer_Lable; local box = old:GetParent(); if not ok(box) then return end; local t = StaticConstructObject(StaticFindObject("/Script/UMG.TextBlock"), w.WidgetTree); t.Font.FontObject = old.Font.FontObject; t.Font.Size = old.Font.Size; t:SetJustification(1); box:SetContent(t); digits = { w = w, box = box, old = old, text = t, next = 0 } end
    local s = done >= 0 and done / 1000 or race and app.phase ~= 0 and math.max(0, now - my_go) or 0; local ms = math.floor(s * 1000); if ms ~= digits.ms then digits.ms = ms; digits.text:SetText(FText(string.format("%02d:%02d:%03d", ms // 60000, ms // 1000 % 60, ms % 1000))) end
end
local function clock_back() local d = digits; digits = nil; if d and ok(d.w) and ok(d.box) then d.box:SetContent(d.old) end end
local bar, bar_next = nil, 0
local function distance(now) -- the game's bar with the kilometres: it waits for the game's own start, which is skipped here
    if now < bar_next and bar_next - now < 5 then return end; bar_next = now + 0.25
    if not bar or not ok(bar.w) then local w = live("WB_RaceSectorProgress_C"); if not w then bar_next = now + 2; return end; bar = { w = w, km = "", part = {} } end
    local s = race and app.phase ~= 0 and now >= my_go and me.s or 0; local marks, finish_at = marks, finish_at; if loop then marks = loop.marks; finish_at = marks[#marks]; if s > line then s = s >= line + loop.laps * loop.long and finish_at or line + (s - line) % loop.long end end; local km = string.format("%.1f", math.max(0, math.min(finish_at, s) - line) / 100000); if km ~= bar.km then bar.km = km; bar.w.YourKmText:SetText(FText(km)) end
    local box = bar.w.SectorsBox; for i = 1, math.min(#marks - 1, box:GetChildrenCount()) do local part = math.max(0, math.min(1, (s - marks[i]) / math.max(1, marks[i + 1] - marks[i]))); part = math.floor(part * 200) / 200; if bar.part[i] ~= part then bar.part[i] = part; box:GetChildAt(i - 1).RaceSectorProgressBar:SetPercent(part) end end
end
-- The start is held by the game's own lock of its starts: the wheels stand still, the engine may rev. The numbers are the game's own too.
local locked, counted = false, false -- counted: the game shows the numbers and GO itself in this race
local function lock(on)
    if on == locked then return end; locked = on; local c = pc.PlayerRaceControls; if not ok(c) then return end; if not on then c:ServerLockCar(false); return end
    local auto, clutch = true, false; pcall(function() local a = live("RaceParticipantDataComponent").DrivingAids; auto = a.Transmission == 1; clutch = not a.bAutomaticClutch end); c:ServerSetCarEngineStarted(true); c:ServerLockOnSemaphore(auto, clutch)
end
local function count_down(wait) local t = own.lights or 0; if counting or last < t and t - last < 2 then return end; if not ok(live("WB_SemaphoreTimer_C")) then own.lights = last + 0.5; return end; counting = true; --[[ looked for twice a second: in every picture it took time just when the race begins ]] counted = true; pcall(function() pc.PlayerRaceSectorsTracker.RaceStateData.Phase = 5 end); pc.Timers:ServerStartTimer(FName("Semaphore"), wait) end
local function count_off() if counting then counting = false; pcall(function() pc.Timers:ServerStopTimer(FName("Semaphore")) end) end end
local function other_laps() if loop and app.laps > 0 and app.laps ~= loop.laps then read_road(stage) end end -- the host has changed the number of laps: never in the middle of a race, whose results still stand on the old ones
local run -- what the car has driven of this race
local placed = { 0, 0 } -- where this mod has last put the car
local home -- where the game puts the car on this stage, at first and after every restart. Anywhere else it is the game's rescue after a crash: that goes on in the same lap
local function at_home(l) return home ~= nil and math.abs(l.X - home[1]) + math.abs(l.Y - home[2]) < 1500 end
local fresh = false -- the car has just been put here by the game: a new stage or a restart
local mend, mended -- when the car is to be made whole: with every new race, and after a restart
local function repair(now) -- after a bad crash once isn't enough, some lamps stay broken: once a second until the game finds nothing more to do
    if not mend or now < mend and mend - now < 5 then return end; mended = (mended or 0) + 1; local r = pc.PlayerCarRepairs; local more = false; if ok(r) then pcall(function() local t = r.Budget.Time; if t.Ticks < 1e12 then t.Ticks = 1080000000000 end end); more = r:AutoRepair() end -- with the game's 90 minutes a wreck would stay as it is
    if more and mended < 6 then mend = now + 1 else log("the car is whole, repairs: " .. mended); mend = nil; mended = nil end
end
local function to_grid(pawn)
    local s = math.max(500, line - LEAD - app.slot * math.max(250, math.min(GAP, (line - 1700) / math.max(1, app.count - 1)))); local side = app.slot % 2 == 0 and -90 or 90; local x, y, z = point(s); local dx, dy, dz = ahead(s, 200); local n = math.sqrt(dx * dx + dy * dy)
    x = x - dy / n * side; y = y + dx / n * side; local rot = KM:MakeRotFromYZ({ X = dx, Y = dy, Z = dz }, { X = 0, Y = 0, Z = 1 }); local q = KM:Conv_RotatorToQuaternion(rot) -- the game builds its cars sideways: they drive along their Y
    pawn:SetPhysicsTransform({ Translation = { X = x, Y = y, Z = z + 15 }, Rotation = { X = q.X, Y = q.Y, Z = q.Z, W = q.W }, Scale3D = { X = 1, Y = 1, Z = 1 } }, true); course.put(s); placed = { x, y }; own.put = { app.game, "the mod, to the grid" }; me.safe = nil; if loop then pcall(function() pc.PlayerState.RaceStateData.bRaceTimeValid = true end) end; locked = nil; lock(false); hold = { x, y, app.game + 0.7 }; N.back(app.game); log("race " .. app.race .. ": grid place " .. app.slot + 1); if own.asked ~= stage then own.asked = stage; log("on the grid, places where the game puts cars back: " .. own.boxes(x, y)) end
end
local function run_race(pawn, now, l, pushing)
    app.game = now
    if race ~= app.race then race = app.race; other_laps(); run = course.new_race(); fresh = false; mend = now + 0.4; F.reset(); counted = false; done = -1; hold = nil; splits = {}; flash = ""; count_off(); lock(false); my_go = app.go + app.slot * app.gap; told = nil; if app.phase == 1 and now < my_go - 1 or loop and (app.phase == 1 or app.phase == 2) then to_grid(pawn) end end -- on a circuit the game puts everybody in the pits: who comes late begins at the line too
    if fresh then fresh = false; if loop and not hold and done < 0 and (app.phase == 1 or app.phase == 2) then splits = {}; run = course.new_race(); to_grid(pawn) end end -- so does who has restarted: from the pits the first lap would not be a whole one
    if app.phase == 1 or app.phase == 2 then my_go = app.go + app.slot * app.gap end
    if hold then
        if now >= my_go or app.phase == 0 then hold = nil; lock(false); if app.phase == 0 then count_off() end
        elseif (l.X - hold[1]) ^ 2 + (l.Y - hold[2]) ^ 2 > 300 ^ 2 and now > hold[3] then to_grid(pawn)
        elseif now > hold[3] then lock(true); if my_go - now <= 5 then count_down(my_go - now) end
        elseif pushing then local v = pawn:GetVelocityCMS(); pawn:SetVelocityCMS({ X = 0, Y = 0, Z = math.min(0, v.Z) }) end -- until the car has come down on its wheels
    elseif now >= my_go then counting = false end
end
local function sample(pawn, now, paused)
    local l, r, v = pawn:K2_GetActorLocation(), pawn:K2_GetActorRotation(), pawn:GetVelocityCMS(); local n = { x = l.X, y = l.Y, z = l.Z, pitch = r.Pitch, yaw = r.Yaw, roll = r.Roll, vx = v.X, vy = v.Y, vz = v.Z, t = now, ax = 0, ay = 0, yr = 0, rx = v.X, ry = v.Y, e = 0, at = now }
    if paused ~= own.paused then own.paused = paused; if race then log(paused and "paused" or "no longer paused") end end
    if paused then n.vx, n.vy, n.vz = 0, 0, 0 else n.vx, n.vy = contact.speed(n.vx, n.vy, now) end; local o = me.n
    if o and not paused then
        local dt = now - o.t; if dt < 0.002 then return l end
        try("jump", function() local wide = 0; if me.s and #road > 1 then local x, y = point(me.s); wide = math.sqrt((x - o.x) ^ 2 + (y - o.y) ^ 2) end; own.jump(o, n, me.s, line, others, wide) end)
        if math.abs(n.x - o.x) + math.abs(n.y - o.y) > 1500 + 3 * math.min(dt, 1) * (math.abs(o.vx) + math.abs(o.vy)) and math.abs(n.x - placed[1]) + math.abs(n.y - placed[2]) > 1500 then
            if at_home(l) then course.put(nil); fresh = true; mend = now + 1; log("restarted") else placed = { n.x, n.y }; N.back(now); log("the game has put the car back on the road") end end -- a restart: the race may still look the same to this mod
        if dt < 0.2 and math.abs(n.x - o.x) + math.abs(n.y - o.y) < 1000 then local k = math.min(1, dt * 20); local function soft(was, is, most, by) is = math.max(-most, math.min(most, is)); return was + (is - was) * (by or k) end
            n.ax = soft(o.ax, (n.vx - o.vx) / dt, 2500); n.ay = soft(o.ay, (n.vy - o.vy) / dt, 2500); n.yr = soft(o.yr, ((n.yaw - o.yaw + 180) % 360 - 180) / dt, 300, math.min(1, dt * 40)) end
    end
    if o and not paused then local dt = now - o.t; if dt < 0.2 then n.e = M.beat(o.e, n.x - o.x, n.y - o.y, (n.rx + o.rx) / 2, (n.ry + o.ry) / 2, dt); n.at = now + n.e end end
    me.n = n; me.s = course.at(l, n.vx, n.vy, now, line); if #road > 1 then local x, y, z = point(me.s); if (x - l.X) ^ 2 + (y - l.Y) ^ 2 < 1200 ^ 2 and math.abs(z - l.Z) < 500 then me.safe = me.s end end; return l
end
local function passed(now)
    if done >= 0 or not race or not run or hold or now < my_go or app.phase == 0 then return end; local fast = math.sqrt(me.n.vx ^ 2 + me.n.vy ^ 2)
    for k = 1, math.min(6, #marks - 1) do if not splits[k] then local yes, at = course.passed(run, k, me.s, marks[k + 1], now); if yes then
            splits[k] = at - my_go - (at == now and fast > 300 and me.s < marks[k + 1] + 6000 and (me.s - marks[k + 1]) / fast or 0); local best; for _, c in ipairs(app.cars) do local t = c.splits[k]; if t > 0 and (not best or t < best[1]) then best = { t, c.name } end end; local own_part = part(splits, k)
            flash = columns()[k] .. "   " .. (own_part and lap(own_part) or lap(splits[k])) .. (best and string.format("   %+.1f s to %s", splits[k] - best[1], best[2]) or ""); flash_colour = best and best[1] < splits[k] and AMBER or GREEN; flash_until = now + 5; if k < #marks - 1 then chime("FME_UiNotificationSector") end end end end
    local j = course.jumped; if loop and j and j ~= run.told and j[2] < -loop.long * 0.1 then run.told = j; flash = "Too much was cut. Drive this lap again"; flash_colour = AMBER; flash_until = now + 5 end
    if course.finished(run, me.s, line, finish_at) then done = (now - my_go - (fast > 300 and me.s < finish_at + 6000 and (me.s - finish_at) / fast or 0)) * 1000; chime("FME_UiNotificationFinalGate"); log("finished in " .. clock(done / 1000)) end
end

-- Back on the road: the game's own key for it, held down. The game only listens to it in a race it has started itself, so it is read here; on a wheel or pad it is the button you set there.
local keys, keys_at, held, back_at = {}, -100, nil, 0; local let_go = {} -- the game may go on saying a key is down after the car was put back: a key only counts once it has been seen up since
local function respawn(pawn, now)
    if now - keys_at > 3 or now < keys_at then keys_at = now; keys = {}; local s = live("AcrEnhancedInputSubsystem"); if s then local k = s:QueryKeysMappedToAction(pc.BC_RespawnRaceComponent.RespawnInputAction); for i = 1, #k do local x = k[i]; x = x.get and x:get() or x; keys[#keys + 1] = FName(x.KeyName:ToString()) end end end
    local down = false; for _, k in ipairs(keys) do local n = k:ToString(); if not pc:IsInputKeyDown({ KeyName = k }) then let_go[n] = true elseif let_go[n] then down = true end end
    if not down or hold or now < back_at then held = nil; return end; held = held or now; if now - held < 1.2 then return end; held = nil; let_go = {}; back_at = now + 2; N.back(now)
    local s = math.max(300, math.min((#road - 2) * 300, me.safe or me.s)); local x, y, z, dx, dy, dz
    for i = 0, 6 do local at = math.max(300, s - i * 600); x, y, z = point(at); dx, dy, dz = ahead(at, 200); local free = true; for _, o in pairs(others) do if o.pos and (o.pos.X - x) ^ 2 + (o.pos.Y - y) ^ 2 < 600 ^ 2 then free = false end end; if free then break end end
    local q = KM:Conv_RotatorToQuaternion(KM:MakeRotFromYZ({ X = dx, Y = dy, Z = dz }, { X = 0, Y = 0, Z = 1 })); course.put(s); placed = { x, y }; own.put = { now, "the mod, by your key for it" }
    pc.BC_RespawnRaceComponent:RespawnToTransform({ Translation = { X = x, Y = y, Z = z + 15 }, Rotation = { X = q.X, Y = q.Y, Z = q.Z, W = q.W }, Scale3D = { X = 1, Y = 1, Z = 1 } }, true, false); log(string.format("back on the road at %.2f km", (s - line) / 100000))
end

local function standing() -- all players, best first
    local rows = { { name = app.name, s = me.s, slot = app.slot, fin = app.finish >= 0 and app.finish or done, me = true, splits = splits, car = me.car, ping = app.ping } }; for _, c in ipairs(app.cars) do rows[#rows + 1] = { name = c.name, s = c.used == 2 and c.state.s or nil, slot = c.slot, fin = c.finish, splits = c.splits, car = c.car, ping = c.ping } end
    table.sort(rows, function(a, b) if (a.fin >= 0) ~= (b.fin >= 0) then return a.fin >= 0 end; if a.fin >= 0 and a.fin ~= b.fin then return a.fin < b.fin end; if (a.s or -1) ~= (b.s or -1) and not hold then return (a.s or -1) > (b.s or -1) end; return a.slot < b.slot end); return rows
end
local function panel(now)
    local rows = standing()
    if hud.count ~= #rows then hud.count = #rows; hud.slot.bpanel:SetSize({ X = 450, Y = 52 + #rows * 32 }) end
    local wait = my_go - now; local running = app.phase == 1 or app.phase == 2; put("title", app.phase == 3 and "RESULTS" or running and (loop and loop.laps > 1 and "LAP " .. math.floor(math.max(1, math.min(loop.laps, (me.s - line) // loop.long + 1))) .. "/" .. loop.laps or "PLAYERS") or "WARM-UP", WHITE); put("clock", done >= 0 and clock(done / 1000) or running and wait <= 0 and clock(-wait) or "", done >= 0 and GREEN or WHITE)
    for i = 1, 10 do local r = rows[i]; seen(hud.box["dot" .. i], "dot" .. i, r ~= nil); if r then
            local d = r.s and (r.s - me.s) / 100; local g = r.fin >= 0 and clock(r.fin / 1000) or r.me and "you" or not d and "not here" or string.format("%+d m", math.floor(d + 0.5)); put("name" .. i, i .. "  " .. r.name, r.me and AMBER or WHITE); local last, k; for j = 1, 6 do local t = part(r.splits, j); if t then last = t; k = j end end; put("part" .. i, app.phase ~= 0 and last and (loop and loop.laps > 1 and "L" .. math.min(loop.laps, k * loop.per) or "S" .. k) .. "  " .. lap(last) or ""); put("gap" .. i, g, r.s and WHITE or GREY); local p = r.ping and r.ping >= 0.5 and math.min(999, math.floor(r.ping + 0.5)); put("ping" .. i, p and p .. " ms" or "", p and (p > 150 and RED or p > 80 and AMBER) or GREY)
            if hud.was["c" .. i] ~= r.slot then hud.was["c" .. i] = r.slot; hud.box["dot" .. i]:SetBrushColor(rgb(COLOUR[r.slot + 1] or GREY)) end
        else put("name" .. i, ""); put("part" .. i, ""); put("gap" .. i, ""); put("ping" .. i, "") end end
    
    if running and wait > 0 then put("big", wait <= 5 and not counted and tostring(math.ceil(wait)) or "", wait <= 3 and RED or WHITE); put("under", wait > 5 and "Get ready. Start in " .. math.ceil(wait) or "", WHITE)
    elseif running and wait > -1.5 then put("big", counted and "" or "GO", GREEN); put("under", "")
    elseif held then put("big", ""); put("under", "Hold to get back on the road", WHITE)
    elseif now < flash_until and flash ~= "" then put("big", ""); put("under", flash, flash_colour)
    elseif done >= 0 and me.to_go then put("big", ""); put("under", loop and "Finished. Stop beside the road" or "Drive on to the marshal and stop there   " .. me.to_go .. " m", WHITE)
    else put("big", ""); put("under", app.phase == 0 and app.note or app.phase == 3 and (app.host and "Press F9 for another race" or "The host can start another race") or "", WHITE) end
end
local frame = 0
local function draw(now, pawn)
    local paused = G:IsGamePaused(pc); local sheet = not paused and (F.home or app.phase == 3 and (not me.n or me.n.vx ^ 2 + me.n.vy ^ 2 < 80 ^ 2)); sheet = F.wanted(pc, sheet and true or false, app.phase == 3, paused); --[[ the player may close them. The results may come while somebody who stood still drives on after all: not over their windscreen ]] local vis = (paused or sheet) and 1 or 3; if hud.vis ~= vis then hud.vis = vis; hud.w:SetVisibility(vis) end; if not sheet then F.hide() end; if paused then return end
    if sheet then if now >= hud.next or now < hud.next - 1 then hud.next = now + 0.2; F.show(pc, standing(), math.min(6, #marks - 1), stage, app.phase == 3 and (app.host and "Press F9 for another race" or "The host can start another race") or "Waiting for the others", columns()) end; return end
    if now >= hud.next or now < hud.next - 1 then hud.next = now + 0.1; hud.fit(); if me.s and not hold then pcall(hud.view, pc) end; panel(now) end
    own.most = math.max(own.most or 0, #app.cars); life.rank(others, now); dust.thin = menu.thin(); if frame % 10 == 0 then local e = pc.PlayerCameraManager; dust.order(others, e:GetCameraLocation(), e:GetCameraRotation().Yaw, me.n) end; names.show(hud.tags, others, pc, now, menu.tags(), COLOUR, function(c) return (c.state.s or 0) > (me.s or 0) end)
end

-- ------------------------------------------------------------------ every picture
local HANDS = { dress = dress, away = away, hurt = scars.show }
local world, active, slow, car, last_tell = "", false, 0, "", 0
local turns, pushed, in_menu = 0, nil, false
local cost, count = 0, 0
local parked, pose -- pose: what the others were last told about my car. parked: since when the cars wait unseen: a restart takes the race away for a moment, and making all cars anew just then crashed the game
local free_road
local function leave(keep) pcall(N.stop); if free_road then pcall(free_road, false) end; pcall(F.close); contact.stop(); if not keep then F.reset() end; pcall(count_off); pcall(clock_back); pcall(function() if locked then lock(false) end end); locked = false; if active then active = false; log(string.format("off (%s). It took %.2f ms per picture, with %d other car(s) at most", own.why or "?", cost / math.max(1, count) * 1000, own.most or 0)); own.most = 0; cost = 0; count = 0; for e, n in pairs(said) do if n > 1 then log(n .. " times: " .. e); said[e] = 1 end end end; if keep then parked = parked or last; for _, o in pairs(others) do pcall(away, o, true) end else parked = nil; for _, o in pairs(others) do pcall(away, o, true) end end; if hud then pcall(function() if ok(hud.w) then hud.w:RemoveFromParent() end end); hud = nil end; if keep then return end; hold = nil; race = nil; me = {}; course.put(nil); told = nil end
-- On a circuit the game puts a car back that is 50 m from the road, or has gone 200 m the wrong way. It takes the pit lane for the road until the car has left it by its proper exit, and so took cars away that were driving on the track. Off in our races, the game's own again afterwards
local FREE, kept = { "RespawnDistanceThreshold", "WrongDirectionDistanceM", "RespawnDistanceThresholdInfo", "PitlaneRespawnDistanceThresholdInfo" }, nil -- the last two: from where on it warns of it
function free_road(on)
    if not on then local k = kept; kept = nil; if k then pcall(function() if ok(k.o) then for i, n in ipairs(FREE) do k.o[n] = k[i] end end end) end; return end
    local o = pc.BC_RespawnRaceComponent; if not ok(o) or kept and ok(kept.o) and kept.o:GetAddress() == o:GetAddress() and o[FREE[1]] > 1e5 then return end; local k = { o = o }; for i, n in ipairs(FREE) do k[i] = o[n] end; if #k < #FREE or k[1] > 1e5 then return end; for _, n in ipairs(FREE) do o[n] = 1000000 end; kept = k; log("the game no longer puts cars back on this circuit")
end
local WATCH, turn, found = { "BC_RaceEventFreePractice_C", "FSM_PlayerDrivingClient_C", "PlayerStartSequenceManager", "PlayerRacePenaltyComponent" }, 0, {}; local missed = {} -- going through the game's objects takes time: one kind each time, in turn
local function look(w, now) -- now and then: are we in a race of ours?
    local name = w:GetFName():ToString(); if name ~= world then world = name; pose = nil; home = nil; others = {}; parked = nil; hud = nil; tape.clear(); road = {}; loop = nil; stage = ""; found = {}; leave(); in_menu = menu.world(name) end
    local want = app and app.on and menu.ours() and now - in_at < 3 and not name:find("^MainMenu") and K:IsStandalone(w); if want then turn = turn % #WATCH + 1; local k = WATCH[turn]; local o = live(k); if o or missed[k] then found[k] = o or false end; missed[k] = not o; want = found[WATCH[1]] and found[WATCH[2]] end; -- missing once can be chance, twice is true
    local still = active and app and app.on and now - in_at < 3 and G:IsGamePaused(pc) and not tape.playing(now); own.why = not want and (not app and "no race" or not app.on and "the race is not on" or now - in_at >= 3 and "no news from the library" or found[WATCH[1]] == false and "no " .. WATCH[1] or found[WATCH[2]] == false and "no " .. WATCH[2] or "another place") or "no car of yours" -- in the pause menu the game may take some of this away for a while: the race goes on, and the others are still to be seen
    if still and not want then own.grace = now + 2 end; if not want and app and app.on and active and ok(pc.Pawn) and now < (own.grace or 0) and own.grace - now <= 2 and now - in_at < 3 and not tape.playing(now) then still = true end -- back from it, the parts are looked for one after the other: that takes a second
    if still and (not want or not ok(pc.Pawn)) then if own.still ~= race then own.still = race; log("paused, and the game shows " .. own.why .. ": the others stay in sight") end; return end
    if not want then if active then leave(app and app.on) elseif parked and not tape.playing(now) and (not (app and app.on) or now - parked > 40 and not G:IsGamePaused(pc) or now < parked) then leave() end; return end
    local pawn = pc.Pawn; local kind = ok(pawn) and pawn:GetClass():GetFullName():match("/Game/Data/Vehicles/([^%.]+)%.") or nil; if not kind then if active then leave(true) end; return end; local id = pawn:GetAddress(); if own.pawn and own.pawn ~= id and active then log("the game has given you another car") end; own.pawn = id
    local dir, n = kind:match("^([^/]+)/BC_(.+)$"); car = dir and dir .. "/" .. n or ""
    if #road < 100 then local g = live("BC_RaceGameState_C"); local id = g and g.TravelTrackId:ToString(); if id and id ~= "" and #id < 64 and not id:find("[%c|\\/]") and id ~= "None" then read_road(id) end; if #road < 100 then return end end
    local m = turn == 3 and found[WATCH[3]]; if ok(m) and m:IsInProgress() then m:AbortSequence(); log("the game's own start is skipped") end
    local p = turn == 4 and found[WATCH[4]]; if ok(p) and #p.RacePenaltyPolicies > 0 then p.RacePenaltyPolicies:Empty(); p:ServerResetRacePenaltyPlayerData() end
    if app.phase <= 1 then other_laps() end; if loop then try("free road", function() free_road(true) end) end
    -- back from a replay the car stands where it stood, in the same lap and with its dents; after a restart it stands somewhere else
    if not hud then hud = build_hud() end; if not active then active = true; parked = nil; local l = pawn:K2_GetActorLocation(); local f = pose and pose[1]; local first = not home; home = home or { l.X, l.Y }; if first or not f or at_home(l) and math.abs(f[1] - l.X) + math.abs(f[2] - l.Y) + math.abs(f[3] - l.Z) > 1000 then course.put(nil); fresh = true; mend = now + 1 end; quiet = math.max(quiet, now + 1); for _, o in ipairs(FindAllOf("RaceEventRaceSettingsFreePracticeComponent") or {}) do if ok(o) and not o:GetFullName():find("Default__") then o:SetShouldSaveToLocalLeaderboard(false); o:SetTimeUploadAllowed(false) end end; log("on: " .. stage .. " in " .. car) end
end
local function step()
    frame = frame + 1; if not active then try("loading", function() loading.step(frame, menu.ours(), link .. "../loading/") end) end; if not ok(pc) then pc = U.GetPlayerController(); if not ok(pc) then return end end; local now = G:GetRealTimeSeconds(pc); local dt = math.min(0.1, now - last); if dt < 0 then in_at = now; me = {}; back_at = 0 elseif dt == 0 then return end; last = now -- back_at: the clock begins again on a new stage, and with the old time the key for back on the road was dead and no car solid for as long as the last stage took
    try("app", function() read_app(now) end); if now >= slow or now < slow - 1 then slow = now + (in_menu and 0.1 or 0.25); if not try("look", function() pc = U.GetPlayerController(); local w = U.GetWorld(); if ok(pc) and ok(w) then look(w, now) end end) then return end end
    if in_menu then try("menu", function() menu.step(frame) end) elseif frame % 60 == 0 then menu.idle() end
    if not ok(pc) then return end
    try("remove", function() local k = menu.key; menu.key = nil; if not menu.kick and not (app and app.host) then return end; menu.kick = menu.kick or require("kick"); local show = app ~= nil and app.host and not in_menu and G:IsGamePaused(pc); local out = menu.kick.step({ make = make, rgb = rgb, font = FONT, instance = U.GetGameInstance }, show and app.cars or {}, show, k, now); if out then menu.order("kick|" .. out) end end)
    if frame % 60 == 0 and not G:IsGamePaused(pc) then try("bodies", function() keep_up(now) end) end
    if not active or not app then wants = false; if now - last_tell > 0.1 or now < last_tell then last_tell = now; try("tell", function()
        if parked and G:IsGamePaused(pc) then parked = now end; if parked and pose and app and now >= parked and now - parked < 40 then tell(now, true, begin, race or 0, done, stage, car, pose[1], pose[2], pose[3], pose[4]) else tell(now, false, begin, 0, -1, "", "", ZERO) end end) end; if tape.playing(now) then if parked then parked = now end; dust.thin = menu.thin(); try("replay", function() if frame % 10 == 0 then local e = pc.PlayerCameraManager; dust.order(others, e:GetCameraLocation(), e:GetCameraRotation().Yaw) end; tape.step(others, now, dt, pc, HANDS); if ok(pc.Pawn) then dust.guard(others, pc.Pawn:K2_GetActorLocation()); dust.clear(pc.Pawn) end end) end; return end -- in the pause menu, a replay and a restart, and until the game is back from it: the car stands there for the others, and the race is still ours
    local pawn = pc.Pawn; if not ok(pawn) or pawn:GetAddress() ~= own.pawn then --[[ something else than the car that `look` has seen, for a moment in a menu or a restart: where that stands is not where you are, and the others would see your car leap there ]] if pose and me.n and G:IsGamePaused(pc) then -- paused, and the game has put your car away: it stands there for the others, and they drive on
            if now - last_tell > 0.1 or now < last_tell then last_tell = now; try("tell", function() tell(now, true, begin, race or 0, done, stage, car, pose[1], pose[2], pose[3], pose[4]) end) end
            try("cars", function() turns = turns + 1; for _, c in ipairs(app.cars) do local o = others[c.id]; if c.used == 2 and o and o.car == c.car and o.pivot and ok(o.actor) then o.state = c.state; M.push(o.motion, c.state, now); local p = M.at(o.motion, now); if p then show(o, p, dt, { X = me.n.x, Y = me.n.y, Z = me.n.z }, now); dress(o, now, turns, frame) end end end end)
        end; return end; local paused = G:IsGamePaused(pc); local l = sample(pawn, now, paused); if not me.s then return end
    if wants then wants = false; if app.host then begin = begin + 1 end end
    try("big clock", function() big_clock(now) end)
    if frame % 5 == 0 then try("game clock", function() game_clock(now) end); try("distance", function() distance(now) end) end; try("repair", function() if not paused then repair(now) end end); try("notes", function() N.step(pc, now, frame % 5 == 1) end)
    turns = turns + 1; local pushing = turns % 2 == 0
    try("race", function() run_race(pawn, now, l, pushing); passed(now); me.car = car; local _; _, me.to_go = F.step(done, me.s, math.sqrt(me.n.vx ^ 2 + me.n.vy ^ 2), now) end)
    if not paused then try("contact", function() contact.me = app.id; contact.step(pawn, me.n, others, now, dt, hold ~= nil or now < back_at - 1.5) end) end -- before the others are told, so that they hear of a hit at once
    if now - last_tell >= 0.0155 or now < last_tell then last_tell = (now >= last_tell and now - last_tell < 0.031) and last_tell + 0.0155 or now; local n = me.n; --[[ 64 times a second at most, and counted on from the last time, not from now: at 66 pictures a second every other one was left out, and the others saw this car 33 times a second ]] local live, steer = life.NOTHING, 0; try("my wheels", function() live, steer = life.mine(pawn, n, now, dust.mine(pawn, now)) end)
        local pedals = pawn:GetControlsStatus(); local lamps = 0; try("my lamps", function() lamps = my_lamps(pawn, now) end); try("tell", function() local e = n.e; local f = { n.x - n.rx * e, n.y - n.ry * e, n.z - n.vz * e, n.pitch, n.yaw - n.yr * e, n.roll, n.vx, n.vy, n.vz, n.ax, n.ay, n.yr, steer, me.s, pawn:GetRPMS(), pedals.gas, pedals.Brake, lamps, splits[1] or -1, splits[2] or -1, splits[3] or -1, splits[4] or -1, splits[5] or -1, splits[6] or -1 }; tell(now, true, begin, race or 0, done, stage, car, f, scars.read(pawn, now), F.home, live, contact.touch(now)); for i = 7, 12 do f[i] = 0 end; f[16] = 0; f[17] = 0; pose = { f, scars.read(pawn, now), F.home, live } end) end
    if frame % 3 == 0 and not paused then try("respawn", function() respawn(pawn, now) end) end
    try("cars", function()
        if pushing then local dt = math.min(0.2, now - (pushed or now)); pushed = now; local here_now = {}; for _, c in ipairs(app.cars) do if c.used == 2 then
                here_now[c.id] = true; local o = others[c.id]; if o and o.car ~= c.car then spare = spare + 1; others["spare" .. spare] = o; others[c.id] = nil; o = nil end; if not o then o = left_over(c) or { car = c.car, motion = M.new(), wheels = {} }; o.id = c.id; others[c.id] = o end
                o.name = c.name; o.slot = c.slot; o.state = c.state; own.leap(o, c.state, now); M.push(o.motion, c.state, me.n.at); local p = M.at(o.motion, me.n.at); if p then o.heard = now; show(o, p, dt, l, now); if o.pivot and (o.damage ~= c.damage or o.scarred ~= o.actor) then o.damage = c.damage; o.scarred = o.actor; try("damage", function() scars.show(o, c.damage) end) end else here_now[c.id] = nil end end end
        for id, o in pairs(others) do if not here_now[id] then away(o, true) end end end
        if turns % 60 == 1 then solid = { pawn }; for _, o in pairs(others) do if ok(o.actor) then solid[#solid + 1] = o.actor end end end
        if turns % 10 == 3 and not paused then try("my dust", function() dust.world = pc; dust.look(pawn, now) end); try("my ground", function() life.listen(pawn, now) end) end
        if turns % 6 == 0 then local r = pc.PlayerCameraManager:GetCameraRotation(); local x, y = math.cos(math.rad(r.Yaw)), math.sin(math.rad(r.Yaw)); for _, o in pairs(others) do o.ahead = o.pos and (o.pos.X - l.X) * x + (o.pos.Y - l.Y) * y > 0 end end
        for _, o in pairs(others) do local good, e = pcall(dress, o, now, turns, frame); if not good then try("car", function() error(e, 0) end) end end; --[[ one car that fails must not stop the others ]] try("flakes", function() dust.guard(others, l) end); if not paused then tape.record(others, now, me.n.e) end
    end)
    try("screen", function() if hud and ok(hud.w) then draw(now, pawn) end end)
end
if LoopInGameThreadAfterFrames then LoopInGameThreadAfterFrames(1, function() local t = os.clock(); try("step", step); if active then cost = cost + os.clock() - t; count = count + 1 end end); log("ready, once per picture")
else local busy = false; LoopAsync(8, function() if busy then return false end; busy = true; ExecuteInGameThread(function() try("step", step); busy = false end); return false end); log("ready, every 8 ms") end
