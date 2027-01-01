-- The host removes a player, from the game's pause menu: a short list at the left, and one key for each player. The key twice within a few seconds,
-- so that nobody goes by a slip of the finger. Whoever is removed can't come back to this race; the library sees to that.
local K = { KEYS = { "F5", "F6", "F7", "F8", "F10", "F1", "F2", "F3", "F4" }, SURE = 4, st = {} }
local function ok(o) return o ~= nil and o:IsValid() end

-- What to show, and whom to remove. Kept apart from the game so that it can be tested. cars: the other players, each with id and name;
-- key: the number of the key that was pressed since the last time, or nil. Gives the lines, and the player's number once the key came twice.
function K.think(st, cars, key, now)
    local list = {}; for _, c in ipairs(cars) do list[#list + 1] = c end; table.sort(list, function(a, b) return a.id < b.id end)
    if st.armed and (now - st.at > K.SURE or now < st.at) then st.armed = nil end
    if st.armed then local there = false; for _, c in ipairs(list) do if c.id == st.armed then there = true end end; if not there then st.armed = nil end end
    local out; local c = key and key <= #K.KEYS and list[key]
    if c then if st.armed == c.id then out = c.id; st.armed = nil else st.armed = c.id; st.at = now end elseif key then st.armed = nil end
    local lines = {}; for i, c in ipairs(list) do if i <= #K.KEYS then lines[#lines + 1] = { key = K.KEYS[i], name = c.name, sure = st.armed == c.id } end end
    return lines, out
end

local RED, WHITE, GREY, DARK = { 0.72, 0.01, 0.01 }, { 1, 1, 1 }, { 0.5, 0.5, 0.5 }, { 0.01, 0.01, 0.015 }
local function build(t)
    local w = t.make("UserWidget", t.instance()); w.WidgetTree = t.make("WidgetTree", w); local tree = w.WidgetTree; local page = t.make("CanvasPanel", tree); tree.RootWidget = page; local font = StaticFindObject(t.font); local h = { w = w, text = {}, was = {} }
    local mid; mid, h.fit = require("screen").layer(t.make, tree, page); local function place(x, y, wide, high, child) local s = mid:AddChildToCanvas(child); s:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 0, Y = 0 } }); s:SetPosition({ X = x, Y = y }); s:SetSize({ X = wide, Y = high }); return s end
    local function box(x, y, wide, high, c, a) local b = t.make("Border", tree); b:SetBrushColor(t.rgb(c, a)); return place(x, y, wide, high, b) end
    local function text(name, x, y, wide, size, c) local o = t.make("TextBlock", tree); if ok(font) then o.Font.FontObject = font end; o.Font.Size = size; o:SetJustification(0); o:SetColorAndOpacity({ SpecifiedColor = t.rgb(c), ColorUseRule = 0 }); h.text[name] = o; return place(x, y, wide, size * 2, o) end
    h.panel = box(40, 165, 440, 90, DARK, 0.85); box(40, 165, 440, 4, RED, 1); text("title", 54, 171, 410, 17, WHITE)
    for i = 1, #K.KEYS do text("row" .. i, 54, 178 + i * 32, 410, 16, WHITE) end; h.foot = text("foot", 54, 0, 410, 12, GREY)
    w:AddToViewport(100); w:SetVisibility(3); h.vis = 3; return h
end
local function put(h, t, name, s, c) local k = s .. (c and c[1] or ""); if h.was[name] == k then return end; h.was[name] = k; h.text[name]:SetText(FText(s)); if c then h.text[name]:SetColorAndOpacity({ SpecifiedColor = t.rgb(c), ColorUseRule = 0 }) end end

-- Every picture. t: what main.lua has for making widgets. show: the host is in the pause menu of a race. Gives the number of a player to remove.
function K.step(t, cars, show, key, now)
    local h = K.h; if h and not ok(h.w) then h = nil; K.h = nil end
    if not show or #cars == 0 then K.st.armed = nil; if h and h.vis ~= 1 then h.vis = 1; h.w:SetVisibility(1) end; return end
    if not h then h = build(t); K.h = h end; if h.vis ~= 3 then h.vis = 3; h.w:SetVisibility(3) end; h.fit()
    local lines, out = K.think(K.st, cars, key, now)
    if h.count ~= #lines then h.count = #lines; h.panel:SetSize({ X = 440, Y = 82 + #lines * 32 }); h.foot:SetPosition({ X = 54, Y = 216 + #lines * 32 }) end
    put(h, t, "title", "REMOVE A PLAYER", WHITE); put(h, t, "foot", "Press a player's key twice. They can't come back to this race", GREY)
    for i = 1, #K.KEYS do local l = lines[i]; put(h, t, "row" .. i, l and (l.sure and l.key .. "  again to remove " .. l.name or l.key .. "   " .. l.name) or "", l and l.sure and RED or WHITE) end
    return out
end
return K
