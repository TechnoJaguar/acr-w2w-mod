-- The lights of the others' cars. The glass of a car's lights has a switch for each kind, a number in its material.
-- How bright the game makes a brake light, and on which parts, is read from your own car while you brake, and the others' cars get the same.
local L = { log = function() end, bright = 1, parts = { "Lights_FL_Component", "Lights_FR_Component", "Lights_RL_Component", "Lights_RR_Component", "Boot_Component" } }
local LOW, HIGH, BRAKE, BACK = FName("CarLights_LowBeamIntensity"), FName("CarLights_HighBeamIntensity"), FName("CarLights_BrakeIntensity"), FName("CarLights_ReverseIntensity")
local watch = require("watch"); local PEDAL = 0.04 -- from here on the lights are on
local function ok(o) return o ~= nil and o:IsValid() end
local function get(m, k) return m:K2_GetScalarParameterValue(k) end
local function glass(o, all) -- the switches of one part. all: whatever its name, for the search on your own car
    local t = {}; if not ok(o) then return t end
    for i = 0, o:GetNumMaterials() - 1 do local m = o:GetMaterial(i); if ok(m) and m:GetClass():GetFName():ToString() == "MaterialInstanceDynamic" and (all or m:GetFName():ToString():find("Light")) then t[#t + 1] = m end end; return t
end
L.glass = glass

-- Your own car: which of its parts light up when you brake, and how bright. Looked for when the pedal has been down for a moment, until it is found, at most five times for each car.
local own = { tries = 0 }
function L.learn(pawn, pedal, now)
    local id = pawn:GetFullName(); if own.id ~= id then own = { id = id, tries = 0 } end
    if pedal < 0.2 then own.down = nil; return end; if own.done or own.tries >= 5 then return end; own.down = own.down or now; if now - own.down < 0.3 and now >= own.down then return end; own.down = now + 2; own.tries = own.tries + 1
    local best, found, had = 0, {}, {}; for _, p in ipairs(L.parts) do had[p] = true end
    for _, e in ipairs(pawn:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.MeshComponent"))) do local o = e.get and e:get() or e; if ok(o) then
        local top = 0; for _, m in ipairs(glass(o, true)) do top = math.max(top, get(m, BRAKE)) end; if top > 0.01 then local n = o:GetFName():ToString(); found[#found + 1] = string.format("%s %.2f", n, top); best = math.max(best, top); if not had[n] and #L.parts < 16 then had[n] = true; L.parts[#L.parts + 1] = n; L.more = (L.more or 0) + 1 end end end end
    if best > 0 then own.done = true; L.bright = best; local is; pcall(function() is = pawn.CarLights.bBrakeLightsOn end); L.log("brake lights of your own car: " .. table.concat(found, ", ") .. "; the game's switch says " .. tostring(is)) elseif own.tries == 5 then L.log("brake lights of your own car: none of its parts shows one while you brake") end
end

function L.collect(c) -- all switches of another car
    c.lamps = {}; c.knew = L.more; for _, k in ipairs(L.parts) do local good, o = pcall(function() return c.actor[k] end); if good then for _, m in ipairs(glass(o)) do c.lamps[#c.lamps + 1] = m end end end
    c.stop = nil; c.back = nil; c.gathered = nil
end
local function switch(c, k, on) pcall(function() local o = c.actor.CarLights; if (o[k] == true) ~= on then o[k] = on end end) end -- the game's own switch for it: what is switched only in the glass, its part for the lights may undo
local function put(c, k, v) for _, m in ipairs(c.lamps) do if ok(m) then m:SetScalarParameterValue(k, v) end end end

function L.glow(c, p, now)
    if c.knew ~= L.more or not c.gathered or now - c.gathered > 30 + (c.id or 0) % 10 or now < c.gathered then watch.time("looking for the lights of player " .. tostring(c.id), L.collect, c); c.gathered = now end -- the game may give a part new glass: then the old one would be switched, which nobody sees
    local a = c.actor; local on = math.floor(p.lamps + 0.5); local stop, back = p.brake > PEDAL, on & 4 > 0; local want = stop and L.bright or 0; watch.time("the switch for the lights of player " .. tostring(c.id), function() switch(c, "bBrakeLightsOn", stop); switch(c, "bReverseLightOn", back) end)
    if want ~= c.stop then c.stop = want; watch.did("brake lights of player " .. tostring(c.id)); watch.time("the glass of player " .. tostring(c.id), put, c, BRAKE, want); if stop and not c.braked then c.braked = now; L.log(string.format("player %s brakes: %d light(s) of %s set to %.2f", tostring(c.id), #c.lamps, tostring(c.car), want)) end
    else -- does it stay? The game's own part for the lights knows nothing of this car's pedal, and may switch them off again
        local m = c.lamps[#c.lamps]; if m and ok(m) and math.abs(get(m, BRAKE) - want) > 0.01 then put(c, BRAKE, want); c.undone = (c.undone or 0) + 1; if c.undone == 5 then L.log("the game switches the brake lights of player " .. tostring(c.id) .. " back: its own part for the lights is stopped"); pcall(function() a.CarLights:SetComponentTickEnabled(false) end) end end
    end
    if c.braked and not c.proved and stop and now - c.braked > 0.3 then c.proved = true; local m = c.lamps[#c.lamps]; local is; pcall(function() is = a.CarLights.bBrakeLightsOn end); L.log(string.format("player %s still brakes: the game's switch says %s, the glass %.2f, put on again %d time(s)", tostring(c.id), tostring(is), m and ok(m) and get(m, BRAKE) or -1, c.undone or 0)) end
    if back ~= c.back then c.back = back; put(c, BACK, back and 1 or 0) end
    local m = c.lamps[1]; if m and now > (c.lit or 0) then c.lit = now + 0.7; local have = (get(m, LOW) > 0.01 and 1 or 0) + (get(m, HIGH) > 0.01 and 2 or 0)
        if have ~= on & 3 and (c.tries or 0) < 6 then c.tries = (c.tries or 0) + 1; a.CarLights:ServerCycleLights(false, false) elseif have == on & 3 then c.tries = 0 end end -- the switch goes round: off, low, high
end

local mine = { value = 0 }
function L.mine(pawn, now) -- what the others should see on your car
    if now < (mine.next or 0) and now > (mine.next or 0) - 1 then return mine.value end; mine.next = now + 0.2; local id = pawn:GetFullName()
    if mine.id ~= id or not ok(mine.glass) then mine.id = id; mine.glass = glass(pawn[L.parts[1]])[1]; if not mine.glass then return 0 end end
    mine.value = (get(mine.glass, LOW) > 0.01 and 1 or 0) + (get(mine.glass, HIGH) > 0.01 and 2 or 0) + (pawn:GetGear():ToString() == "R" and 4 or 0); return mine.value
end
return L
