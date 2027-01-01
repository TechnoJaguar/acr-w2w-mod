-- After the finish: on to the marshal, as in any rally, stop there, and then the results of all players in the game's own leaderboard rows.
-- The game's own page can't come by itself: it belongs to the game's own start, which our races skip, and it knows one player only. So its header and row
-- widgets are made here and filled with our names, cars and times. Nothing is written into the game's results, so nothing of it can be saved or uploaded.
local U = require("UEHelpers"); local finish = {}
local FONT = "/Game/Data/UI/Fonts/Rajdhani-Medium_Font.Rajdhani-Medium_Font"; local BOARDS = "/Game/Data/UI/Widgets_Leaderboards/"
local WHITE, GREY, GREEN, AMBER, RED, DARK = { 1, 1, 1 }, { 0.5, 0.5, 0.5 }, { 0.05, 0.7, 0.1 }, { 1, 0.4, 0.02 }, { 0.72, 0.01, 0.01 }, { 0.01, 0.01, 0.015 }
local function ok(o) return o ~= nil and o:IsValid() end
local function rgb(c, a) return { R = c[1], G = c[2], B = c[3], A = a or 1 } end

-- ------------------------------------------------------------------ the marshal
local stop, stood = nil, nil -- how far along the road the car has to stop, cm; since when it stands there
local round = false -- a circuit has no marshal: there it is enough to stop, anywhere after the finish
function finish.stage(at, last, length) -- once per stage. at: how far along the road an object stands, nil on a circuit; last: the finish
    stop = nil; round = at == nil; if round then stop = last; return stop end; for _, o in ipairs(FindAllOf("BC_EndSequenceTrigger_C") or {}) do if ok(o) and o:GetFullName():find("PersistentLevel") then local d = at(o); if d and d > last and (not stop or d < stop) then stop = d end end end
    stop = stop or math.min(last + 15000, math.max(last + 2000, (length or last + 15000) - 3000)); return stop
end
function finish.reset() stood = nil; finish.home = false; finish.shut = nil; finish.final = nil end -- a new race
-- each picture: s cm along the road, speed cm/s, done >= 0 once over the finish. Returns whether the player stands at the marshal (it stays so), and the metres still to go
function finish.step(done, s, speed, now)
    if done < 0 or not stop then finish.home = false; stood = nil; return false end; if finish.home then return true end
    if (round or s > stop - 1500) and speed < 80 then stood = stood or now; if now < stood then stood = now end; if now - stood > 0.7 then finish.home = true; return true end else stood = nil end
    return false, math.max(0, math.floor((stop - s) / 100 + 0.5))
end

-- ------------------------------------------------------------------ the page
local CARS = { AlfaRomeoGiuliaGTAJunior1300 = "Alfa Romeo Giulia GTA 1300 Junior", AlpineA110 = "Alpine A110", AudiQuattroGr4 = "Audi Quattro Gr.4", CitroenXsaraWRC = "Citroën Xsara WRC", Fiat124Abarth = "Fiat 124 Abarth", Fiat131Abarth = "Fiat 131 Abarth",
    HyundaiI20NRally2 = "Hyundai i20 N Rally2", LanciaDeltaHFIntegraleEvo = "Lancia Delta HF Integrale Evo", LanciaDeltaS4Evo2GroupS = "Lancia Delta S4 Evo 2", LanciaDeltaS4GroupB = "Lancia Delta S4", LanciaFulviaCoupeHF = "Lancia Fulvia Coupé HF", LanciaRally037Evo2 = "Lancia Rally 037 Evo 2",
    LanciaStratosHF = "Lancia Stratos HF", MiniCooperS1275 = "Mini Cooper S 1275", Peugeot206WRC = "Peugeot 206 WRC", Peugeot208Rally4 = "Peugeot 208 Rally4", Peugeot306IIMaxi = "Peugeot 306 Maxi", SkodaFabiaRSRally2 = "Škoda Fabia RS Rally2", SubaruImprezaS3 = "Subaru Impreza S3", VWPoloGTIR5 = "VW Polo GTI R5" }
local function car_name(id) local n = (id or ""):match("([^/]+)$") or ""; return CARS[n] or n:gsub("(%l)(%u)", "%1 %2"):gsub("_", " ") end; finish.car_name = car_name -- cars.lua names the cars the same way
local function clock(s) local ms = math.floor(s * 1000 + 0.5); return string.format("%02d:%02d.%03d", ms // 60000, ms // 1000 % 60, ms % 1000) end
local function part(t, k) if not t[k] or t[k] <= 0 then return end; if k == 1 then return t[1] end; return t[k - 1] and t[k - 1] > 0 and t[k] - t[k - 1] or nil end
local SHUT = 670; local WIDE, LEFT, TOP, HIGH, MOST = 1740, -870, 230, 56, 10 -- as wide as the game's own table; as many rows as there may ever be players. Six of them and their sectors fit the screen, with more the page gets smaller
local page
function finish.size(rows) local y = TOP + rows * HIGH * 2 + 130; return math.min(1, 1060 / y), y end -- how much smaller the page has to be, and where it ends: the screen is 1080 high in its measures
local function make(class, outer) return StaticConstructObject(StaticFindObject("/Script/UMG." .. class), outer) end
local function widget(pc, name) local p = BOARDS .. name .. "." .. name .. "_C"; local c = StaticFindObject(p); if not ok(c) then LoadAsset(p); c = StaticFindObject(p) end; if not ok(c) then error("no " .. name, 0) end; local w = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):Create(pc, c, pc); if not ok(w) then error("can't make " .. name, 0) end; return w end
local function show_it(o, on) if ok(o) then o:SetVisibility(on and 3 or 1) end end
local function build(pc)
    local w = make("UserWidget", U.GetGameInstance()); w.WidgetTree = make("WidgetTree", w); local tree = w.WidgetTree; local root = make("CanvasPanel", tree); tree.RootWidget = root; local font = StaticFindObject(FONT)
    local p = { w = w, root = root, k = 1, rows = {}, parts = {}, was = {}, slots = {}, text = {} }
    local function place(child, x, y, wide, high) local s = root:AddChildToCanvas(child); s:SetAnchors({ Minimum = { X = 0.5, Y = 0 }, Maximum = { X = 0.5, Y = 0 } }); s:SetPosition({ X = x, Y = y }); s:SetSize({ X = wide, Y = high }); return s end
    local function box(x, y, wide, high, c, a) local b = make("Border", tree); b:SetBrushColor(rgb(c, a)); return place(b, x, y, wide, high) end
    local function text(name, x, y, wide, size, c, just) local t = make("TextBlock", tree); if ok(font) then t.Font.FontObject = font end; t.Font.Size = size; t:SetJustification(just); t:SetColorAndOpacity({ SpecifiedColor = rgb(c), ColorUseRule = 0 }); p.text[name] = t; p.slots[name] = place(t, x, y, wide, size * 2) end
    p.slots.back = box(LEFT - 40, TOP - 110, WIDE + 80, 200, DARK, 0.93); box(LEFT - 40, TOP - 110, WIDE + 80, 4, RED, 1)
    text("title", LEFT, TOP - 96, 700, 30, WHITE, 0); text("stage", LEFT + WIDE - 1120, TOP - 86, 900, 18, GREY, 2); text("under", LEFT, TOP, WIDE, 18, GREY, 0)
    p.head = widget(pc, "WB_PostRaceOverallHeader"); place(p.head, LEFT, TOP - 40, WIDE, 40); p.head2 = widget(pc, "WB_PostRaceLeaderboarSectorsHeader"); p.slots.head2 = place(p.head2, LEFT, TOP, WIDE, 40)
    local function trim(top, sub)
        for _, k in ipairs({ "CategoryTextBlock", "PenaltyTextBlock", "PositionImage" }) do pcall(function() show_it(top[k], false) end) end -- nothing to say in these columns
        for k = 1, 6 do pcall(function() local o = sub["Sector" .. k]; show_it(o, true); show_it(o:GetParent(), true) end) end; top:SetClipping(1); sub:SetClipping(1) -- the game's coloured bars are longer than its table
    end
    trim(p.head, p.head2)
    function p.need(n) -- a row is only made when there is a player for it: the more the page has to make at once, the longer the picture stands still
        for i = #p.rows + 1, math.min(n, MOST) do local r, s = widget(pc, "WB_PostRaceSingleEventOverallRow"), widget(pc, "WB_PostRaceSingleEventSectorsRow"); place(r, LEFT, TOP + (i - 1) * HIGH, WIDE, HIGH - 4); p.slots["part" .. i] = place(s, LEFT, TOP, WIDE, HIGH - 4)
            for _, k in ipairs({ "pilotFlag", "CoDriverHorizontalBox", "PenaltyIcon", "PositionImage", "Separator" }) do pcall(function() r[k]:SetVisibility(1) end) end
            for _, k in ipairs({ "pilotFlag", "CoDriverHorizontalBox", "Separator" }) do pcall(function() s[k]:SetVisibility(1) end) end; trim(r, s); p.rows[i] = r; p.parts[i] = s end
    end
    p.shut = make("Button", tree); pcall(function() p.shut.IsFocusable = false end); --[[ a click must not take the keyboard away from the game ]] p.shut:SetBackgroundColor(rgb(RED, 0.9)); place(p.shut, SHUT, TOP - 96, 200, 36); text("shut", SHUT, TOP - 88, 200, 13, WHITE, 1); p.text.shut:SetText(FText("CLOSE    Enter / B")); p.text.shut:SetVisibility(3) -- the text lets the click through to the button
    w:AddToViewport(5); w:SetVisibility(0); return p
end
-- Closing the page: for this player only, and only the page. A click on CLOSE, Enter, or B on a controller; Enter or B brings it back. A key that is already down when the page comes doesn't count.
local layout, armed, mouse_was
local function mouse(pc, on) -- the page brings the mouse along while it is there
    if on == (mouse_was ~= nil) then return end; pcall(function() if on then mouse_was = pc.bShowMouseCursor and 1 or 0; pc.bShowMouseCursor = true else pc.bShowMouseCursor = mouse_was == 1; mouse_was = nil end end); if not on then mouse_was = nil end
end
local function clicked(pc) -- on the button itself, or, where the game keeps the mouse to itself, the left button while the mouse is over where CLOSE stands
    if not page or page.hidden or not ok(page.shut) then return false end; if page.shut:IsPressed() then return true end
    local hit = false; pcall(function() if not pc:IsInputKeyDown({ KeyName = FName("LeftMouseButton") }) then return end; layout = layout or StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary"); local m, size, scale = layout:GetMousePositionOnViewport(pc), layout:GetViewportSize(pc), layout:GetViewportScale(pc)
        local x, y = (m.X - size.X / scale / 2) / page.k, m.Y / page.k; hit = x >= SHUT and x <= SHUT + 200 and y >= TOP - 96 and y <= TOP - 60 end); return hit
end
function finish.pressed(pc)
    local down = clicked(pc); if not down then for _, k in ipairs({ "Enter", "Gamepad_FaceButton_Right" }) do local good, d = pcall(function() return pc:IsInputKeyDown({ KeyName = FName(k) }) end); down = down or good and d end end
    if not down then armed = true; return false end; if not armed then return false end; armed = false; return true
end
-- on: the results would be shown now; final: everybody is in. Says whether they are to be shown. What was closed while waiting for the others comes back once with the final result.
function finish.wanted(pc, on, final, paused)
    if paused then mouse_was = nil end; --[[ in its own menu the game has the mouse: it is not taken away there ]] if not on then armed = nil; mouse(pc, false); return false end; if finish.final ~= final then finish.final = final; finish.shut = nil end
    if finish.pressed(pc) then finish.shut = not finish.shut end; mouse(pc, not finish.shut); return not finish.shut
end
local function put(id, o, s, c) local k = s .. (c and table.concat(c, ",") or ""); if page.was[id] == k then return end; page.was[id] = k; if ok(o) then o:SetText(FText(s)); if c then o:SetColorAndOpacity({ SpecifiedColor = rgb(c), ColorUseRule = 0 }) end end end
local function seen(id, o, on) if page.was["v" .. id] ~= on then page.was["v" .. id] = on; o:SetVisibility(on and 3 or 1) end end
-- the game's boxes at the top left (best time, lap, class) would show through: they are away while the page is there
local info, info_was
local function game_info(on)
    if on then if info and ok(info) and info_was then info:SetVisibility(info_was) end; info = nil; info_was = nil; return end; if info and ok(info) then return end
    for _, o in ipairs(FindAllOf("WB_RaceInfo_C") or {}) do if ok(o) and o:GetFullName():find("Transient") then info = o; info_was = o:GetVisibility(); o:SetVisibility(1); return end end
end
local function stage_name(id) -- as the game writes it, else the words of its short name
    local n = ""; pcall(function() n = info.TrackNameTextBlock:GetText():ToString() end); if #n > 1 then return n end; return ((id or ""):gsub("(%l)(%u)", "%1 %2"):gsub("(%a)(%d)", "%1 %2"):gsub("(%d)(%u%l)", "%1 %2"))
end
-- rows, best first: { name, car, fin = ms or -1, splits, me, s = nil if not here any more }. sectors: how many the stage has
function finish.show(pc, rows, sectors, stage, under, names)
    if page and not ok(page.w) then page = nil end; if not page then page = build(pc) end; if page.hidden then page.hidden = nil; page.w:SetVisibility(0) end; if not page.open then page.open = true; game_info(false); page.stage = stage_name(stage) end
    if page.count ~= #rows then page.need(#rows); page.count = #rows; page.k = finish.size(#rows); page.root:SetRenderTransformPivot({ X = 0.5, Y = 0 }); page.root:SetRenderScale({ X = page.k, Y = page.k }); local y = TOP + #rows * HIGH + 66; page.slots.head2:SetPosition({ X = LEFT, Y = y - 40 }); for i = 1, #page.rows do page.slots["part" .. i]:SetPosition({ X = LEFT, Y = y + (i - 1) * HIGH }) end; y = y + #rows * HIGH + 14; page.slots.under:SetPosition({ X = LEFT, Y = y }); page.slots.back:SetSize({ X = WIDE + 80, Y = y + 50 - (TOP - 110) }) end
    put("title", page.text.title, "RESULTS"); put("stage", page.text.stage, page.stage); put("under", page.text.under, under or "")
    local best = {}; for k = 1, sectors do for _, r in ipairs(rows) do local t = part(r.splits, k); if t and (not best[k] or t < best[k]) then best[k] = t end end end
    for i = 1, #page.rows do local r, a, b = rows[i], page.rows[i], page.parts[i]; seen("a" .. i, a, r ~= nil); seen("b" .. i, b, r ~= nil); if r then
            local c = r.me and AMBER or WHITE; local time = r.fin >= 0 and clock(r.fin / 1000) or r.s and "driving" or "not here"; local tc = r.fin >= 0 and WHITE or GREY; local place = r.fin >= 0 and tostring(i) or "-"
            put("p" .. i, a.PositionTextBlock, place, c); put("q" .. i, a.OverallPositionTextBlock, ""); put("n" .. i, a.DriverNameTextBlock, r.name, c); put("c" .. i, a.CarModelTextBlock, car_name(r.car));
            put("t" .. i, a.TimeTextBlock, time, tc); put("d" .. i, a.TimeDifferenceTextBlock, i > 1 and r.fin >= 0 and rows[1].fin >= 0 and string.format("+%.3f", (r.fin - rows[1].fin) / 1000) or "", GREY)
            put("P" .. i, b.PositionTextBlock, place, c); put("Q" .. i, b.OverallPositionTextBlock, ""); put("N" .. i, b.DriverNameTextBlock, r.name, c); put("T" .. i, b.OverallTimeTextBlock, time, tc)
            for k = 1, 6 do local t = k <= sectors and part(r.splits, k); put("s" .. i .. k, b["Sector" .. k], t and clock(t) or k <= sectors and "-" or "", t and t == best[k] and GREEN or t and WHITE or GREY) end end end
    for k = 1, 6 do put("h" .. k, page.head2["Sector" .. k], k <= sectors and (names and names[k] or "Sector " .. k) or "") end
end
function finish.hide() if page and not page.hidden then page.hidden = true; page.open = nil; pcall(game_info, true); if ok(page.w) then page.w:SetVisibility(1) end end end -- the mouse is taken back by finish.wanted, which knows the player's controller
function finish.close() local p = page; page = nil; finish.shut = nil; finish.final = nil; armed = nil; mouse_was = nil; pcall(game_info, true); if p and ok(p.w) then p.w:RemoveFromParent() end end -- leaving the stage
return finish
