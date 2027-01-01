-- Three monitors side by side are one very wide picture for the game, and its left and right edges are on the outer monitors. What the mod hangs on an edge belongs
-- on the middle monitor: it is put into a layer that is as wide as the middle one there, and as wide as the whole picture on a single screen.
local S = { log = function() end }
local SHAPES = { 32 / 9, 43 / 18, 64 / 27, 16 / 9, 16 / 10, 4 / 3, 5 / 4 } -- width to height of one monitor
local TRIPLE = 3.7 -- the widest single monitor is 32:9 = 3.56, the narrowest three are 15:4 = 3.75
local function ok(o) return o ~= nil and o:IsValid() end

-- How much there is to the left and to the right of the middle monitor; 0 on a single screen. Kept apart from the game so that it can be tested.
function S.side(across, down)
    if not (across and down) or across < 100 or down < 100 or across / down < TRIPLE then return 0 end
    local one = across / 3; for _, k in ipairs(SHAPES) do if one / down >= k and one / down < k * 1.07 then one = k * down; break end end -- bezel correction: some of the picture is behind the frames, and the middle monitor is a little narrower than a third
    return (across - one) / 2
end

local seen -- the last picture's size that was said in the log
local function look() -- in the units of the widgets
    local l, world = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary"), require("UEHelpers").GetWorld(); local s, k = l:GetViewportSize(world), l:GetViewportScale(world); if not (s.X > 100 and s.Y > 100 and k > 0.05) then return end
    local side = S.side(s.X, s.Y); local is = string.format("%.0f x %.0f", s.X, s.Y); if is ~= seen then seen = is; S.log("screen: " .. is .. ", scale " .. string.format("%.2f", k) .. (side > 0 and string.format(": three monitors, the mod is on the middle one, from %.0f to %.0f", side, s.X - side) or ": one monitor")) end
    return side / k
end

-- A layer over the whole of `page`, a CanvasPanel, for all that hangs on an edge. Gives the layer, and what keeps it in its place: to be called again and again, it looks once a second.
function S.layer(make, tree, page)
    local mid = make("CanvasPanel", tree); local slot = page:AddChildToCanvas(mid); slot:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } }); slot:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 })
    local at, next = 0, nil
    local function fit()
        local t = os.clock(); if next and t < next and next - t < 5 then return end; next = t + 1
        local good, side = pcall(look); if not good or not side or math.abs(side - at) < 0.5 then return end; at = side; slot:SetOffsets({ Left = side, Top = 0, Right = side, Bottom = 0 })
    end
    fit(); return mid, fit, function() return at end -- the last: how far to the right it begins
end

-- For the log, once in a race on three monitors: where the game says that things straight ahead and 40 degrees to both sides are. It tells whether the marks over the cars can be right on the outer monitors.
function S.view(pc)
    if S.told or not seen then return end; S.told = true; local l = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary"); local s = l:GetViewportSize(pc); if S.side(s.X, s.Y) == 0 then return end
    local e = pc.PlayerCameraManager; if not ok(e) then return end; local p, r = e:GetCameraLocation(), e:GetCameraRotation(); local t = {}
    for _, a in ipairs({ -40, 0, 40 }) do local w = math.rad(r.Yaw + a); local at = {}; local on = pc:ProjectWorldLocationToScreen({ X = p.X + math.cos(w) * 5000, Y = p.Y + math.sin(w) * 5000, Z = p.Z }, at, false); t[#t + 1] = on and at.X and string.format("%d deg at %.0f", a, at.X) or a .. " deg not in sight" end
    S.log(string.format("screen: view angle %.1f, ", e:GetFOVAngle()) .. table.concat(t, ", "))
end
return S
