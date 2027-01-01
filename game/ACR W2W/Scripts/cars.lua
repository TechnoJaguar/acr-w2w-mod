-- Choosing cars together: while the players are in the menu each game says which car is chosen there, and everybody sees the others' choice,
-- on our page and, on the game's own page for stage and car, in a short list at the right. On the stage a player's car is the one they really sit in.
local C = { st = {} }
local function ok(o) return o ~= nil and o:IsValid() end

-- A car's name for people. finish.lua knows the game's cars by name; without it (or for a mod's car) the words of its short name.
function C.name(id)
    local n = (id or ""):match("([^/]+)$") or ""; if n == "" then return "" end
    if C.F == nil then local good, f = pcall(require, "finish"); C.F = good and type(f) == "table" and f.car_name or false end; if C.F then local good, s = pcall(C.F, id); if good and s and s ~= "" then return s end end
    return (n:gsub("(%l)(%u)", "%1 %2"):gsub("_", " "))
end

-- What the list says. players: as the menu has them (name, stage, me, id); picks: car by player id; ready: the host is on the way to the stage or there.
function C.lines(players, picks, ready)
    local l = {}; for _, p in ipairs(players) do local car = C.name(picks[p.id]); l[#l + 1] = { name = p.name .. (p.me and "  (you)" or ""), me = p.me, car = car ~= "" and car or p.stage ~= "" and "on the stage" or "choosing", known = car ~= "", there = p.stage ~= "" } end
    return l, ready and "The host has started: join when you are ready" or "Change your car until the host starts the stage"
end

-- Which car is chosen in the game's garage. The game says it by a function whose name we don't know for sure, so it is looked for once, among the garage's own
-- functions: one that starts with GetSelected and names a car. What was found, and all the garage says about cars, goes to the log, once.
local GUESS = { "GetSelectedCarId", "GetSelectedCarVariantId", "GetSelectedCarModelId", "GetSelectedCarName", "GetSelectedVehicleId" }
local function word(v) if type(v) == "string" then return v end; local good, s = pcall(function() return v:ToString() end); return good and type(s) == "string" and s or nil end
local function ask(g, f) local good, v = pcall(function() return g[f](g) end); local s = good and v ~= nil and word(v) or nil; if s and s ~= "" and s ~= "None" and #s < 64 then return s end end
function C.choose(names) -- of the garage's functions the one that tells the chosen car; kept apart so that it can be tested
    local best, rank; for _, n in ipairs(names) do if n:find("^GetSelected") and (n:find("Car") or n:find("Vehicle")) and not n:find("Track") then
            local r = (n:find("Id$") and 0 or 4) + (n:find("Variant") and 1 or 0) + (n:find("Class") and 2 or 0) + (n:find("Livery") and 8 or 0) + (n:find("Categor") and 8 or 0) + #n / 100; if not rank or r < rank then best, rank = n, r end end end
    return best
end
function C.read(g, log, now)
    if g == nil then return end; local st = C.st; if st.how then local s = ask(g, st.how); if s then return s end end
    if st.tried and now - st.tried < 10 and now >= st.tried then return end; st.tried = now
    local names = {}; pcall(function() g:GetClass():ForEachFunction(function(f) local n = f:GetFName():ToString(); if n:find("Car") or n:find("Vehicle") then names[#names + 1] = n end end) end); table.sort(names)
    local list = { C.choose(names) }; for _, n in ipairs(GUESS) do list[#list + 1] = n end
    for _, n in ipairs(list) do local s = ask(g, n); if s then if st.how ~= n then st.how = n; log("the chosen car is read with " .. n .. " (" .. s .. "). The garage's functions about cars: " .. table.concat(names, " ")) end; return s end end
    if not st.said then st.said = true; log("the chosen car could not be read: the others see it only on the stage. The garage's functions about cars: " .. table.concat(names, " ")) end
end

local RED, WHITE, GREY, DARK, AMBER = { 0.72, 0.01, 0.01 }, { 1, 1, 1 }, { 0.5, 0.5, 0.5 }, { 0.01, 0.01, 0.015 }, { 1, 0.4, 0.02 }
local ROWS, WIDE = 10, 460
local function build(t)
    local w = t.make("UserWidget", t.instance()); w.WidgetTree = t.make("WidgetTree", w); local tree = w.WidgetTree; local page = t.make("CanvasPanel", tree); tree.RootWidget = page; local font = StaticFindObject(t.font); local h = { w = w, text = {}, was = {} }
    local mid; mid, h.fit = require("screen").layer(t.make, tree, page); local function place(x, y, wide, high, child) local s = mid:AddChildToCanvas(child); s:SetAnchors({ Minimum = { X = 1, Y = 0 }, Maximum = { X = 1, Y = 0 } }); s:SetPosition({ X = x, Y = y }); s:SetSize({ X = wide, Y = high }); return s end
    local function box(x, y, wide, high, c, a) local b = t.make("Border", tree); b:SetBrushColor(t.rgb(c, a)); return place(x, y, wide, high, b) end
    local function text(name, x, y, wide, size, c, just) local o = t.make("TextBlock", tree); if ok(font) then o.Font.FontObject = font end; o.Font.Size = size; o:SetJustification(just or 0); o:SetColorAndOpacity({ SpecifiedColor = t.rgb(c), ColorUseRule = 0 }); h.text[name] = o; return place(x, y, wide, size * 2, o) end
    local x = -WIDE - 40; h.panel = box(x, 150, WIDE, 90, DARK, 0.85); box(x, 150, WIDE, 4, RED, 1); text("title", x + 14, 156, WIDE - 28, 17, WHITE)
    for i = 1, ROWS do text("name" .. i, x + 14, 163 + i * 30, 190, 15, WHITE); text("car" .. i, x + 204, 164 + i * 30, WIDE - 218, 14, GREY, 2) end; h.foot = text("foot", x + 14, 0, WIDE - 28, 12, GREY)
    w:AddToViewport(100); w:SetVisibility(3); h.vis = 3; return h
end
local function put(h, t, name, s, c) local k = s .. (c and c[1] or ""); if h.was[name] == k then return end; h.was[name] = k; h.text[name]:SetText(FText(s)); if c then h.text[name]:SetColorAndOpacity({ SpecifiedColor = t.rgb(c), ColorUseRule = 0 }) end end

-- t: what the menu has for making widgets. show: this player is on the game's page for stage and car, in a race of ours.
function C.step(t, players, picks, ready, show)
    local h = C.h; if h and not ok(h.w) then h = nil; C.h = nil end
    if not show or #players == 0 then if h and h.vis ~= 1 then h.vis = 1; h.w:SetVisibility(1) end; return end
    if not h then h = build(t); C.h = h end; if h.vis ~= 3 then h.vis = 3; h.w:SetVisibility(3) end; h.fit()
    local lines, foot = C.lines(players, picks, ready)
    if h.count ~= #lines then h.count = #lines; h.panel:SetSize({ X = WIDE, Y = 76 + #lines * 30 }); h.foot:SetPosition({ X = -WIDE - 26, Y = 200 + #lines * 30 }) end
    put(h, t, "title", "WHEEL TO WHEEL: THE CARS", WHITE); put(h, t, "foot", foot, GREY)
    for i = 1, ROWS do local l = lines[i]; put(h, t, "name" .. i, l and l.name or "", l and l.me and AMBER or WHITE); put(h, t, "car" .. i, l and l.car or "", l and l.known and WHITE or GREY) end
end
function C.gone() local h = C.h; C.h = nil; if h and ok(h.w) then pcall(function() h.w:RemoveFromParent() end) end end
return C
