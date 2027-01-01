-- Everybody's damage on every PC. What is broken on your car is read here a little at a time and packed in 32 bytes; on the others' cars it is put on
-- once, standing still: dents with the game's own dents, a loose panel at a fixed angle, a lost one unseen. Nothing there is left to the physics.
-- The bytes, bit by bit: 8 for glass, 2 for each of 24 panels (0 whole, 1 loose, 2 hanging open, 3 gone), 15 for which dents there are, then for each dent how deep (5) and which shape (15, or 7 when there are more than nine)
local W = require("watch"); local D = {}; local WHOLE = ("\0"):rep(32); local NONE = FName("None"); local PANELS = 24
local KM = StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
local function ok(o) return o ~= nil and o:IsValid() end
local function bits() local t = {}; return t, function(v, n) for i = 0, n - 1 do t[#t + 1] = v >> i & 1 end end end
local function pack(hurt) -- { glass = number, panel = { }, dent = { [i] = { depth 0..1, shape } } }
    local t, add = bits(); add(hurt.glass or 0, 8); for i = 1, PANELS do add(hurt.panel[i] or 0, 2) end; local n = 0; for i = 1, 15 do local d = hurt.dent[i]; add(d and 1 or 0, 1); if d then n = n + 1 end end
    for i = 1, 15 do local d = hurt.dent[i]; if d then add(math.max(1, math.min(31, math.floor(d[1] * 31 + 0.5))), 5); add(d[2] & 32767, n <= 9 and 15 or 7) end end
    local s = {}; for b = 0, 31 do local v = 0; for i = 1, 8 do v = v | (t[b * 8 + i] or 0) << (i - 1) end; s[b + 1] = string.char(v) end; return table.concat(s)
end
local function unpack_it(s)
    local at = 0; local function get(n) local v = 0; for i = 0, n - 1 do v = v | (s:byte(at // 8 + 1) >> at % 8 & 1) << i; at = at + 1 end; return v end
    local h = { glass = get(8), panel = {}, dent = {} }; for i = 1, PANELS do h.panel[i] = get(2) end; local which, n = {}, 0; for i = 1, 15 do which[i] = get(1) == 1; if which[i] then n = n + 1 end end
    for i = 1, 15 do if which[i] then local depth = get(5) / 31; h.dent[i] = { depth, get(n <= 9 and 15 or 7) } end end; return h
end
D.pack, D.unpack = pack, unpack_it
local function brain(a) -- the part of the car that knows its dents and where its panels are
    local b; pcall(function() b = a.DeformableCollider:GetLinkedAnimGraphInstanceByTag(a.CarDestruction.LinkedAnimInstanceTag) end); if ok(b) and pcall(function() return #b.DeformationControls end) and #b.DeformationControls > 0 then return b end
    local n = a:GetFullName(); for _, o in ipairs(FindAllOf("CarDestructionAnimInstance") or {}) do if ok(o) and o:GetFullName():find(n, 1, true) then return o end end
end
local function names(a, b) -- the dents and the panels of a car, always in the same order for the same car
    local t = { dent = {}, panel = {} }; local s = b.DeformationControls; for i = 1, math.min(15, #s) do t.dent[i] = FName(s[i].ControlName:ToString()) end
    s = b.CarPieceControls; for i = 1, math.min(PANELS, #s - 1) do t.panel[i] = s[i + 1].ControlName:ToString() end; return t -- the first is the car itself
end

-- ---------------------------------------------------------------- your own car
-- A little at a time, so that nobody feels it: three dents or four panels, twenty times a second. A panel that has come loose is moved by the
-- physics from then on, and flaps: the furthest it was open in the last three seconds counts, so that it doesn't flap on the others' screens too.
-- Only what is seen twice in a row counts: when the car is put down or jolted, the parts trail behind for a moment and would look wide open.
local own = {}
local function place(c) local t = c.Transform; local p, q = t.Translation, t.Rotation; return { p.X, p.Y, p.Z, q.X, q.Y, q.Z, q.W } end
local function open(now, p, r, by) -- how far from its place: 0 closed, 1 a little, 2 wide open, 3 lost. by: how far a panel that is still fixed is off, all of them trail behind the car a little
    local far = math.sqrt((p[1] - r[1] - by[1]) ^ 2 + (p[2] - r[2] - by[2]) ^ 2 + (p[3] - r[3] - by[3]) ^ 2); local angle = math.deg(2 * math.acos(math.min(1, math.abs(p[4] * r[4] + p[5] * r[5] + p[6] * r[6] + p[7] * r[7])))); return far > 50 and 3 or (far > 12 or angle > 14) and 2 or (far > 2 or angle > 3) and 1 or 0
end
function D.read(pawn, now)
    if now < (own.next or 0) and own.next - now < 1.5 then return own.blob end; own.next = now + 0.05; local id = pawn:GetFullName()
    if own.id ~= id or not ok(own.brain) then own = { id = id, next = now + 1, blob = WHOLE, brain = W.time("looking for the dents of your own car", brain, pawn), at = 0, hurt = { glass = 0, panel = {}, dent = {} }, rest = {}, peak = {}, seen = {}, by = { 0, 0, 0 } }; if ok(own.brain) then own.names = names(pawn, own.brain) end; return own.blob end
    local n, hurt, at = own.names, own.hurt, own.at; if not n then return own.blob end; local dents = #n.dent; --[[ a car whose parts could not be read: whole for the others. Failing here every time kept its place from being told at all ]] local last = dents + #n.panel
    if at < dents then for i = at + 1, math.min(dents, at + 3) do local d = pawn.CarDeformer:GetDeformation(n.dent[i]); local was = hurt.dent[i]; if d < 0.02 then hurt.dent[i] = nil elseif not was or math.abs(was[1] - d) > 0.015 then hurt.dent[i] = { d, own.brain.DeformationControls[i].DeformationRand } end; own.at = i end
    else local all = own.brain.CarPieceControls; local fixed
        for k = at + 1, math.min(last, at + 4) do local i = k - dents; local c = all[i + 1]; own.at = k
            if not c.bDetached then hurt.panel[i] = 0; own.peak[i] = nil; own.seen[i] = nil; if not own.rest[i] then own.rest[i] = place(c) elseif not fixed then fixed = true; local p, r = place(c), own.rest[i]; own.by = { p[1] - r[1], p[2] - r[2], p[3] - r[3] } end
            elseif own.rest[i] then local v = open(now, place(c), own.rest[i], own.by); local s = math.min(v, own.seen[i] or 0); own.seen[i] = v; local m = own.peak[i]; if not m or s >= m[1] or now > m[2] then m = { s, now + 3 }; own.peak[i] = m end; hurt.panel[i] = m[1] end end end
    if own.at >= last then own.at = 0; own.blob = pack(hurt) end; return own.blob
end

-- ---------------------------------------------------------------- somebody else's car
local function plain(s) return s:gsub("^Root_", ""):gsub("^Ext", ""):gsub("_Component$", ""):gsub("_", ""):lower() end
local ON = { mirrorl = "doorfl", mirrorr = "doorfr", bumperfauxlightsfl = "bumperf", bumperfauxlightsfr = "bumperf" } -- what sits on another panel goes with it
local function learn(c, a, b)
    local k = { names = names(a, b), part = {}, at = {}, by = {}, state = {}, dent = {} }; local comps = {}
    for _, e in ipairs(a:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.SkeletalMeshComponent"))) do local o = e.get and e:get() or e; local n = o:GetFName():ToString(); if n:find("_Component$") then comps[plain(n)] = o end end
    for i, n in ipairs(k.names.panel) do local p = plain(n); k.part[i] = comps[p]; k.by[p] = i; local t = a.DeformableCollider:GetSocketTransform(FName(n), 2).Translation; k.at[i] = { t.X, t.Y, t.Z } end -- where it hangs on its hinge
    -- the glass of a door goes with the door
    for _, e in ipairs(a:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.StaticMeshComponent"))) do local o = e.get and e:get() or e; local i = k.by[plain(o.AttachSocketName:ToString())]; if i and ok(k.part[i]) and o:GetFName():ToString():find("Glass") then o:K2_AttachToComponent(k.part[i], NONE, 1, 1, 1, false) end end
    return k
end
local function loose(name, h, wide) -- how a loose panel hangs: round which axis, how many degrees
    local side = h[1] > 0 and 1 or -1; local function by(a, b) return wide and b or a end
    if name == "hood" then return 1, by(5, 22) elseif name == "boot" then return 1, -by(6, 25) elseif name:find("^door") then return 3, by(9, 38) * side elseif name:find("^bumper") then return 2, -by(3, 9) * side
    elseif name:find("^mirror") then return 3, -by(20, 55) * side elseif name:find("^fender") then return 3, by(2, 5) * side end; return 1, -by(5, 14)
end
local function hang(o, h, axis, degrees) -- turned round its hinge
    local s, w = math.sin(math.rad(degrees) / 2), math.cos(math.rad(degrees) / 2); local q = { X = axis == 1 and s or 0, Y = axis == 2 and s or 0, Z = axis == 3 and s or 0, W = w }; local r = KM:Quat_RotateVector(q, { X = h[1], Y = h[2], Z = h[3] })
    o:K2_SetRelativeTransform({ Translation = { X = h[1] - r.X, Y = h[2] - r.Y, Z = h[3] - r.Z }, Rotation = q, Scale3D = { X = 1, Y = 1, Z = 1 } }, false, {}, true)
end
function D.show(c, blob) -- only when it changed; also right after the car was made
    local a = c.actor; if not ok(a) or not c.pivot or not blob or #blob ~= 32 then return end; local k = c.scars; if k and k.actor ~= a then k = nil end; if not k and blob == WHOLE then return end
    if not k then local b = W.time("looking for the dents of player " .. tostring(c.id), brain, a); if not ok(b) then return end; k = W.time("learning the parts of player " .. tostring(c.id), learn, c, a, b); k.actor = a; c.scars = k end; local h = unpack_it(blob)
    for i, o in ipairs(k.names.panel) do local o = k.part[i]; if ok(o) then local name = plain(k.names.panel[i]); local from, state = i, h.panel[i]; local up = k.by[ON[name] or ""]; if up and h.panel[up] > state then from = up; state = h.panel[up] end
            local key = state * 100 + from; if (k.state[i] or from) ~= key then local was = (k.state[i] or 0) // 100; k.state[i] = key
                if state == 3 then o:SetVisibility(false, true) else if was == 3 then o:SetVisibility(true, true) end
                    if state == 0 then o:K2_SetRelativeTransform({ Translation = { X = 0, Y = 0, Z = 0 }, Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Scale3D = { X = 1, Y = 1, Z = 1 } }, false, {}, true)
                    else local axis, deg = loose(plain(k.names.panel[from]), k.at[from], state == 2); hang(o, k.at[from], axis, deg) end end end end end
    local bent = false; for i, n in ipairs(k.names.dent) do local d = h.dent[i]; local depth, shape = d and d[1] or 0, d and d[2] or 0; local key = depth * 1e6 + shape; if (k.dent[i] or 0) ~= key then k.dent[i] = key; bent = true; W.time("a dent in the car of player " .. tostring(c.id), a.CarDeformer.Deform, a.CarDeformer, n, depth, false, shape) end end
    if bent then local m = a.DeformableCollider; m:SetComponentTickEnabled(true); k.turn = (k.turn or 0) + 1; local turn = k.turn -- the shape is only worked out for a few pictures, then it stays
        ExecuteInGameThreadAfterFrames(8, function() if k.turn == turn and ok(a) and ok(m) then m:SetComponentTickEnabled(false) end end) end
end
return D
