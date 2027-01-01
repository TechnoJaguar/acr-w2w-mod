-- Who is who, without being in the way: a small mark in the player's colour floats over each car. The name comes with it for a few seconds when a car
-- comes into view or you change places, then only the mark stays. Close by there is nothing at all: you see the car then.
local T = { NEAR = 1500, CLEAR = 3000, FAR = 40000, NAMED = 4, MOST = 5 } -- cm: nothing up to here, all of it from there; seconds a name stays; and how many cars have one at the same time, the nearest: more would hide the road, and cost time in every picture
local function ok(o) return o ~= nil and o:IsValid() end
local function rgb(c, a) return { R = c[1], G = c[2], B = c[3], A = a or 1 } end
local WHITE, DARK = { 1, 1, 1 }, { 0, 0, 0 }; local lib = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")

-- How much of the mark (0-1) and of the name (0-1) there is. Kept apart from the game so that it can be tested.
function T.much(far, since, mode) -- since: seconds the name has been readable
    if mode == "off" or far > T.FAR then return 0, 0 end; local all = math.max(0, math.min(1, (far - T.NEAR) / (T.CLEAR - T.NEAR))); if far > T.FAR - 5000 then all = all * (T.FAR - far) / 5000 end
    if mode == "names" then return all, all end; return all, all * math.max(0, math.min(1, (T.NAMED - since) / 0.6))
end
function T.apart(list) -- names must not lie over each other: the lower one keeps its place, the other goes up. list: { x, y, wide }
    table.sort(list, function(a, b) return a.y > b.y end)
    for i = 2, #list do for _ = 1, i do local moved = false; for j = 1, i - 1 do local a, b = list[i], list[j]; if math.abs(a.x - b.x) < (a.wide + b.wide) / 2 + 6 and math.abs(a.y - b.y) < 22 then a.y = b.y - 22; moved = true end end; if not moved then break end end end; return list
end

function T.build(tree, page, make, font) -- one for each of them: mark, its dark edge, name, distance
    local t = {}; local function put(w) local s = page:AddChildToCanvas(w); s:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 0, Y = 0 } }); w:SetVisibility(1); return s end
    local function words(size, c, just) local x = make("TextBlock", tree); if ok(font) then x.Font.FontObject = font end; x.Font.Size = size; x:SetJustification(just); x:SetColorAndOpacity({ SpecifiedColor = rgb(c), ColorUseRule = 0 }); x:SetShadowOffset({ X = 1, Y = 1 }); x:SetShadowColorAndOpacity(rgb(DARK, 0.85)); return x end
    for i = 1, T.MOST do local g = { was = {} }; g.edge = make("Border", tree); g.edge:SetBrushColor(rgb(DARK, 0.6)); g.mark = make("Border", tree); g.name = words(12, WHITE, 2); g.dist = words(11, { 0.75, 0.75, 0.75 }, 0)
        g.s_edge = put(g.edge); g.s_mark = put(g.mark); g.s_name = put(g.name); g.s_dist = put(g.dist); g.s_edge:SetSize({ X = 11, Y = 11 }); g.s_mark:SetSize({ X = 7, Y = 7 }); g.s_name:SetSize({ X = 220, Y = 24 }); g.s_dist:SetSize({ X = 90, Y = 24 }); g.edge:SetRenderTransformAngle(45); g.mark:SetRenderTransformAngle(45); t[i] = g end; return t
end
local function seen(g, k, a) a = math.floor(a * 20 + 0.5) / 20; if g.was[k] == a then return end; local o = g[k]; if (g.was[k] or 0) == 0 and a > 0 then o:SetVisibility(3) elseif a == 0 then o:SetVisibility(1) end; g.was[k] = a; if a > 0 then o:SetRenderOpacity(a) end end

function T.show(t, others, pc, now, mode, colours, first) -- first(c): is this car ahead of you in the race?
    local scale, size = lib:GetViewportScale(pc), lib:GetViewportSize(pc); local dt = math.max(0, math.min(0.1, now - (t.at or now))); t.at = now; local n, list, close = 0, {}, {}; for _, c in pairs(others) do if c.pos and c.pivot and c.p and not c.gone and c.far < T.FAR then close[#close + 1] = c end end; if #close > T.MOST then table.sort(close, function(a, b) return a.far < b.far end) end
    for _, c in ipairs(close) do if n < T.MOST then
            local at = {}; local on = pc:ProjectWorldLocationToScreen({ X = c.pos.X, Y = c.pos.Y, Z = c.pos.Z + (c.lie and c.state.flags % 2 == 1 and c.lie[1] or 0) + 165 }, at, false) and at.X ~= nil and at.X > 0 and at.Y > 0 and at.X < size.X and at.Y < size.Y
            if on then local lead = first(c); if now - (c.tag_seen or -99) > 3 or c.tag_lead ~= nil and c.tag_lead ~= lead then c.tag_for = 0 end; c.tag_seen = now; c.tag_lead = lead; if c.far > T.NEAR + 500 then c.tag_for = c.tag_for + dt end -- the clock of the name only runs while there is something to read
                n = n + 1; local g = t[n]; local mark, name = T.much(c.far, c.tag_for, mode); if name > 0 or now > (c.tag_look or 0) or (c.tag_look or 0) > now + 1 then c.tag_look = now + 0.3; local b = c.actor.Body_Component; c.tag_hid = ok(b) and not b:WasRecentlyRendered(0.25) end; if c.tag_hid then mark = mark * 0.45; name = name * 0.45 end -- behind a hill or trees: fainter
                list[#list + 1] = { g = g, c = c, x = at.X / scale, y = at.Y / scale - 14, mark = mark, name = name, wide = name > 0 and 30 + #c.name * 7.5 + 44 or 12 } end end end
    for i = n + 1, T.MOST do local g = t[i]; for _, k in ipairs({ "edge", "mark", "name", "dist" }) do seen(g, k, 0) end end
    for _, q in ipairs(T.apart(list)) do local g, c = q.g, q.c; seen(g, "edge", q.mark); seen(g, "mark", q.mark); seen(g, "name", q.name); seen(g, "dist", q.name); if q.mark > 0 then
            if g.slot ~= c.slot then g.slot = c.slot; g.mark:SetBrushColor(rgb(colours[c.slot + 1] or WHITE)) end; g.s_edge:SetPosition({ X = q.x - 5.5, Y = q.y - 5.5 }); g.s_mark:SetPosition({ X = q.x - 3.5, Y = q.y - 3.5 })
            if q.name > 0 then if g.said ~= c.name then g.said = c.name; g.name:SetText(FText(c.name)) end; local d = math.floor(c.far / 100 + 0.5) .. " m"; if g.away ~= d then g.away = d; g.dist:SetText(FText(d)) end; g.s_name:SetPosition({ X = q.x - 232, Y = q.y - 13 }); g.s_dist:SetPosition({ X = q.x + 12, Y = q.y - 12 }) end end end
end
return T
