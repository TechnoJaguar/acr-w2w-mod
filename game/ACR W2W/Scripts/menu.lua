-- The Wheel to Wheel tile on the game's Multiplayer page, and the page behind it: host, join, rules and who is there.
-- What you press goes to cmd.txt, how things stand comes back in ui.txt; the library in the net folder does the work.
local U = require("UEHelpers"); local FONT = "/Game/Data/UI/Fonts/Rajdhani-Medium_Font.Rajdhani-Medium_Font"
local WHITE, GREY, DIM, DARK, RED, GREEN, AMBER = { 1, 1, 1 }, { 0.6, 0.6, 0.6 }, { 0.3, 0.3, 0.3 }, { 0.01, 0.01, 0.015 }, { 0.72, 0.01, 0.01 }, { 0.1, 0.62, 0.22 }, { 1, 0.6, 0.1 }
local TILE, ROWS = "Wheel to Wheel", 13; local PITCH, HIGH, TOP = 62, 60, 226; local MEN, STEP, TALL, OUT = 486, 88, 80, 1396; local TAKE = { 0.09, 0.008, 0.008 } --[[ behind REMOVE: dark, because an HDR screen or a picture of one makes everything brighter and a grey there turns as white as its words ]] -- the players on the right: the first one, from one to the next, how high. With more than six they move closer together, see arrange
local COLOUR = { { 1, 0.3, 0.02 }, { 0.05, 0.45, 1 }, { 0.1, 0.75, 0.15 }, { 0.9, 0.75, 0.02 }, { 0.7, 0.25, 0.95 }, { 0.1, 0.8, 0.8 }, { 1, 0.25, 0.5 }, { 0.85, 0.85, 0.85 }, { 0.3, 0.12, 0.03 }, { 0.5, 1, 0.3 } } -- by starting place, the same as on the stage
local LEFT, WIDE, FROM, LONG = 536, 270, 548, 190 -- where the switches and choices of a row begin and how wide they are; the slider
local HIDDEN = "***.***.***.***"; local WAIT = "Wait for the host"; local TAGS = { "smart", "names", "off" }
-- The game's weather settings, in the order they travel in; the library checks them by the same list (Weather in Net.cs). f: how a number with a fraction is written
local W = { { "Preset", "WeatherType" }, { "Preset", "RandomUniform", f = "%.4f" }, { "Preset", "bRandom" }, { "TargetPreset", "WeatherType" }, { "TargetPreset", "RandomUniform", f = "%.4f" }, { "TargetPreset", "bRandom" }, { "TargetWeatherProbability" }, { "WeatherPersistency" }, { "bDynamicWeather" },
    { "StartingTime", "TimeSeconds", f = "%.1f" }, { "TimeSpeed" }, { "Seed" }, { "StartingWetness", f = "%.4f" }, { "StartingAccumulatedSnow", f = "%.4f" }, { "StartingGripLevel" } }
local UP, DOWN, LEFTWARD, RIGHTWARD, PRESS, RETREAT = 1, 2, 4, 8, 16, 32 -- a controller, as the library writes it into pad.bin
-- The places the game itself has: a stage anywhere else comes from a mod
local OWN = { alsace = true, montecarlo = true, wales = true, livigno = true, greece = true, sweden = true }; local TABLES = "/Game/Data/Database/Main/TrackSelection/DT_%s.DT_%s"
return function(link, log, try, live)
    local menu = { used = {} } --[[ codes of races this game was in: not filled in again by themselves ]]; local ui, orders = { state = "none", players = {}, levels = {} }, {}; local start, lost, went; local flop = {}; -- the way to a stage: { place =, seen = the loading screen was there, there = the stage was }; the stage that could not be loaded; the worlds on the way; stages that failed before
     local page, tiles, pressed, added, trouble, pic, open, enter, escape, beat, there, opened = nil, {}, nil, 0, nil, nil, false, false, false, 0, false, 0
    local function ok(o) return o ~= nil and o:IsValid() end
    local function rgb(c, a) return { R = c[1], G = c[2], B = c[3], A = a or 1 } end
    local function make(class, outer) return StaticConstructObject(StaticFindObject("/Script/UMG." .. class), outer) end
    local function order(s) orders[#orders + 1] = s end
    local function send() -- one file at a time: the next goes when the last has been read
        if #orders == 0 then return end; local f = io.open(link .. "cmd.txt", "r"); if f then f:close(); return end
        f = io.open(link .. "cmd.tmp", "w"); if not f then return end; f:write(table.concat(orders, "\n") .. "\n"); f:close(); if os.rename(link .. "cmd.tmp", link .. "cmd.txt") then orders = {} end
    end
    local thin, looked = false, 0 -- the host's choice for the race; it stays for the replay after it
    local function read()
        local f = io.open(link .. "ui.txt", "r"); if not f then return end; local s = f:read("a"); f:close(); if s == ui.raw or not s:find("\nend\n$") then return end
        local n = { raw = s, players = {}, levels = {}, races = {}, picks = {} }; for k, v in s:gmatch("(%w+)|([^\n]*)\n") do if k == "p" then local name, ping, stage, me, id, has = v:match("^(.-)|(%d+)|(.-)|(%d)|(%d+)|?(%d*)$"); if name then n.players[#n.players + 1] = { name = name, ping = tonumber(ping), stage = stage, me = me == "1", id = id, has = tonumber(has) or 0 } end elseif k == "race" then local code, phase, here, most, laps, host, name = v:match("^(%w+)|(%l+)|(%d+)|(%d+)|(%d+)|([^|]*)|(.*)$"); if code then n.races[#n.races + 1] = { code = code, phase = phase, here = tonumber(here), most = tonumber(most), laps = tonumber(laps), host = host, name = name } end elseif k == "new" then n.new, n.fits = v:match("^([%w%.%-]+)|?(%d?)$") elseif k == "pc" then local id, car = v:match("^(%d+)|(.*)$"); if id then n.picks[id] = car end --[[ the car a player has chosen, or sits in ]] elseif k == "level" then local l, a = v:match("^(.*)|(%d)$"); if l then n.levels[l:lower()] = tonumber(a) end else n[k] = v end end; ui = n; if (n.code or "") ~= "" then menu.used[n.code] = true end; if n.thin then thin = n.thin == "1" end
        if page then page.dirty = true end
    end
    local function player() local n; pcall(function() n = U.GetPlayerController().PlayerState:GetPlayerName():ToString() end); return ((n or "Player"):gsub("[|\r\n]", "")) end
    -- The game builds its page anew now and then and the old one lives on for a while, so there can be several tiles: { b = the button, second = the game's tile above it, fresh = rounds left to recolour }
    local deaf = false
    local function chosen(t) if deaf then return end; pressed = t.b; open = true end
    local function focused() for _, t in ipairs(tiles) do local good, on = pcall(function() return ok(t.b) and (t.b:HasFocusedDescendants() or t.b:HasKeyboardFocus()) end); if good and on then return t end end end
    RegisterHook("/Script/CommonUI.CommonButtonBase:HandleButtonClicked", function(self) if there then pcall(function() local n = self:get():GetFullName(); for _, t in ipairs(tiles) do if ok(t.b) and t.b:GetFullName() == n then chosen(t); return end end; if menu.ours() and menu.session() and self:get().ButtonName:ToString() == "ConfirmationButton" then start = { place = ui.stage } end end) end end)
    RegisterKeyBind(Key.RETURN, function() enter = true end); local nudge = 0; RegisterKeyBind(Key.LEFT_ARROW, function() nudge = -1 end); RegisterKeyBind(Key.RIGHT_ARROW, function() nudge = 1 end); RegisterKeyBind(Key.ESCAPE, function() escape = true end)

    local function link_up(t, second) t.b:SetNavigationRuleExplicit(2, second); second:SetNavigationRuleExplicit(3, t.b); t.second = second:GetAddress() end -- 2 up, 3 down
    local function ours(overlay) -- the tile this page holds already
        for i = overlay:GetChildrenCount() - 1, 0, -1 do local good, b = pcall(function() local box = overlay:GetChildAt(i); local b = box:IsA("/Script/UMG.SizeBox") and box:GetChildAt(0); return b and ok(b) and b:IsA("/Script/dmui.UIBaseButton") and b.ButtonName:ToString() == TILE and b end); if good and b then return b end end
    end
    local function add_tile(l, second, overlay) -- in the free place under the two tiles of the Multiplayer page
        local b = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):Create(l, second:GetClass(), nil); if not ok(b) then return end; local box = make("SizeBox", l.WidgetTree)
        local good, e = pcall(function()
            box:SetWidthOverride(532); box:SetHeightOverride(175); box:SetContent(b); local s = overlay:AddChildToOverlay(box); s:SetHorizontalAlignment(2); s:SetVerticalAlignment(1); s:SetPadding({ Left = 0, Top = 549, Right = 0, Bottom = 0 })
            b:SetButtonName(FName(TILE)); b:SetButtonText(FText(TILE)); if not ok(pic) then pcall(function() pic = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary"):ImportFileAsTexture2D(U.GetWorld(), link .. "../tile.png") end) end; if not ok(pic) then pic = StaticFindObject("/Game/Data/UITextures/MenuImages/MainMenu_Home/T_Wiki.T_Wiki") end; if ok(pic) then b.ButtonImage:SetBrushFromTexture(pic, false) end
            local t = { b = b, fresh = 4 }; link_up(t, second); tiles[#tiles + 1] = t
        end)
        if not good then pcall(function() box:RemoveFromParent() end); error(e, 0) end -- no half a tile
        added = added + 1; if added <= 10 then log(added == 1 and "the tile is in the menu" or "the game built its page anew, the tile is in it again (" .. added .. ")") end
    end
    local function look() -- every such page gets its tile, whether or not an older one still has one
        for i = #tiles, 1, -1 do if not ok(tiles[i].b) then table.remove(tiles, i) end end
        for _, l in ipairs(FindAllOf("WB_RaceLayout_EA_C") or {}) do
            local good, second = pcall(function() local b = ok(l) and l:GetFullName():find("Transient") and l.UIMenuLayoutBorder2:GetChildAt(0); return b and ok(b) and b.ButtonName:ToString() == "CreateLobby" and b end)
            if good and second then
                local fine, e = pcall(function()
                    local overlay = l.UIMenuLayoutBorder2:GetParent():GetParent(); if not ok(overlay) then return end; local b = ours(overlay); if not b then add_tile(l, second, overlay); return end
                    local t; for _, x in ipairs(tiles) do if x.b:GetAddress() == b:GetAddress() then t = x end end; if not t then t = { b = b, fresh = 0 }; tiles[#tiles + 1] = t end
                    if t.second ~= second:GetAddress() then link_up(t, second) end -- the tile above was changed
                end)
                if not fine and trouble ~= tostring(e) then trouble = tostring(e); log("tile: " .. trouble) end
            end
        end
    end
    local function rest() -- a new tile starts out drawn as if chosen
        for _, t in ipairs(tiles) do if t.fresh > 0 then t.fresh = t.fresh - 1; pcall(function()
            local b = t.b; if not ok(b) or b:IsHovered() or b:HasKeyboardFocus() then return end
            local x = b.TextBlock:GetParent(); while ok(x) and x:GetFName():ToString() ~= "TextBorder" do x = x:GetParent() end; if ok(x) then x:SetBrushColor({ R = 0.01, G = 0, B = 0.01, A = 0.35 }) end; b.ButtonImage:SetColorAndOpacity({ R = 1, G = 1, B = 1, A = 1 })
        end) end end
    end

    local quiet = false; local ours = false -- on the way to the stage, or on it, through our own button. The game's own Free Practice stays the game's
    local function hush(on, box) -- while you type, the letters must not reach the game's own menu: H hides it, Y leaves the game
        if on == quiet then return end; quiet = on; local lib, who = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"), live("BC_MainPlayerController_C"); if not who then return end
        if on then lib:SetInputMode_UIOnlyEx(who, box, 0, false) else lib:SetInputMode_GameAndUIEx(who, nil, 0, false, false); who.bShowMouseCursor = true end
    end
    local function close() local p = page; page = nil; if menu.browse then menu.browse = nil; order("found") end; try("typing", function() hush(false) end); if not p then return end; if ok(p.all) then p.all:RemoveFromParent() end; if ok(p.menu) then p.menu:SetVisibility(4) end; if ok(pressed) then pressed:SetKeyboardFocus() end end
    local function main_menu() -- the one on screen: an old one can still be around
        for _, m in ipairs(FindAllOf("WB_MainMenu_C") or {}) do local good, on = pcall(function() return ok(m) and m:GetFullName():find("Transient") and m:IsVisible() end); if good and on then return m end end; return live("WB_MainMenu_C")
    end
    local function build()
        local m = main_menu(); if not m then return end; STEP, TALL = 88, 80; local tree = m.WidgetTree; local font = StaticFindObject(FONT); local all = make("CanvasPanel", tree); local q = { m = m, menu = m.MenuContentCanvas, all = all, rows = {}, people = {}, box = {}, dirty = true }
        if not ok(q.menu) then q.menu = tree.RootWidget:GetChildAt(0) end; local function full(s) s:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } }); s:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end
        local s = tree.RootWidget:AddChildToCanvas(all); full(s); s:SetZOrder(50); local back = make("Border", tree); back:SetBrushColor(rgb(DARK, 0.86)); full(all:AddChildToCanvas(back))
        local mid; mid, q.fit, q.side = require("screen").layer(make, tree, all) -- dark all over, but what is on the page goes on the middle one of three monitors
        local function put(x, y, w, h, c) local z = mid:AddChildToCanvas(c); z:SetPosition({ X = x, Y = y }); z:SetSize({ X = w, Y = h }); return c end
        local function text(x, y, w, size, c, just) local t = make("TextBlock", tree); if ok(font) then t.Font.FontObject = font end; t.Font.Size = size; t:SetJustification(just or 0); t:SetColorAndOpacity({ SpecifiedColor = rgb(c), ColorUseRule = 0 }); t:SetVisibility(3); return put(x, y, w, size * 2, t) end
        text(100, 70, 1200, 34, WHITE):SetText(FText("WHEEL TO WHEEL")); q.head = text(100, 130, 1720, 19, { 0.75, 0.75, 0.75 }); q.said = text(100, 176, 1720, 19, AMBER); q.news = text(1000, 1038, 820, 14, GREY, 2); q.who = text(880, 446, 900, 17, WHITE)
        for i = 1, ROWS do
            local y = TOP + (i - 1) * PITCH; local r = { y = y, back = make("Border", tree), edge = make("Border", tree), b = make("Button", tree), seg = {}, was = {} }; put(100, y, 720, HIGH, r.back); put(100, y, 6, HIGH, r.edge); r.title = text(126, y + 5, 420, 20, WHITE); r.about = text(126, y + 40, 680, 13, GREY)
            for k = 1, 6 do r.seg[k] = { back = make("Border", tree) }; r.seg[k].at = mid:AddChildToCanvas(r.seg[k].back); r.seg[k].text = text(LEFT, y + 22, 90, 13, WHITE, 1) end -- choices beside each other
            r.track = make("Border", tree); put(746, y + 21, 60, 28, r.track); r.knob = make("Border", tree); r.knob:SetBrushColor(rgb(WHITE)); r.knob_at = mid:AddChildToCanvas(r.knob); r.knob_at:SetSize({ X = 22, Y = 22 }) -- a switch
            r.line = make("Border", tree); r.line:SetBrushColor(rgb(DIM, 0.6)); put(FROM, y + 32, LONG, 6, r.line); r.full = make("Border", tree); r.full:SetBrushColor(rgb(RED)); r.full_at = mid:AddChildToCanvas(r.full); r.full_at:SetPosition({ X = FROM, Y = y + 32 }); r.grip = make("Border", tree); r.grip:SetBrushColor(rgb(WHITE)); r.grip_at = mid:AddChildToCanvas(r.grip); r.grip_at:SetSize({ X = 14, Y = 26 }); r.mark = text(746, y + 18, 60, 17, WHITE, 2) -- a slider
            pcall(function() r.b:SetNavigationRuleBase(0, 3); r.b:SetNavigationRuleBase(1, 3) end) -- left and right change what stands in the row
            r.b:SetBackgroundColor({ R = 0, G = 0, B = 0, A = 0 }); put(100, y, 720, HIGH, r.b); q.rows[i] = r
        end
        for i = 1, 2 do local y = TOP + (i - 1) * PITCH; local b = make("EditableTextBox", tree); if ok(font) then pcall(function() b.WidgetStyle.TextStyle.Font.FontObject = font; b.WidgetStyle.TextStyle.Font.Size = 24 end) end; if i == 2 then pcall(function() b.WidgetStyle.TextStyle.TransformPolicy = 2 end) end; pcall(function() b.WidgetStyle.FocusedForegroundColor = { SpecifiedColor = { R = 0.01, G = 0.01, B = 0.015, A = 1 }, ColorUseRule = 0 } end); b:SetForegroundColor({ R = 0.01, G = 0.01, B = 0.015, A = 1 }); pcall(function() b.ClearKeyboardFocusOnCommit = false; b.SelectAllTextWhenFocused = true end); b:SetHintText(FText(i == 1 and "192.168.1.20" or "K3F7PQ2X")); put(330, y + 4, 474, 52, b); b:SetVisibility(1); q.box[i] = b end
        q.card = make("Border", tree); q.card:SetBrushColor(rgb(DARK, 0.85)); put(880, 226, 940, 200, q.card); q.t1 = text(906, 236, 420, 15, GREY); q.ip = text(906, 262, 560, 34, WHITE); q.t2 = text(1480, 236, 320, 15, GREY); q.code = text(1480, 262, 330, 34, { 1, 0.75, 0.2 }); q.more = text(906, 334, 900, 15, GREY); q.more2 = text(906, 370, 900, 15, GREY)
        q.hint = text(1160, 237, 296, 14, GREY, 2); q.cover = make("Button", tree); q.cover:SetBackgroundColor({ R = 0, G = 0, B = 0, A = 0 }); put(880, 226, 940, 200, q.cover); q.cover:SetVisibility(1) -- a click shows or hides the addresses
        for i = 1, 10 do local y = MEN + (i - 1) * STEP; local r = { parts = {}, y = 0, b = make("Button", tree) } --[[ six rows end where the rows on the left do ]]; local function part(name, c, x, dy, low, k, wide, high) r[name] = c; r.parts[#r.parts + 1] = { c.Slot, x, y + dy, o = c, big = dy, low = low, k = k, wide = wide, high = high }; return c end -- low, k: how far down and how large it is in a lower row; wide, high: of a box
            part("back", put(880, y, 940, TALL, make("Border", tree)), 880, 0, 0, nil, 940):SetBrushColor(rgb(DARK, 0.7)); part("edge", put(880, y, 8, TALL, make("Border", tree)), 880, 0, 0, nil, 8); part("place", text(904, y + 14, 40, 26, WHITE), 904, 14, 6, 0.8); part("name", text(950, y + 7, 600, 22, WHITE), 950, 7, 1, 0.77); part("about", text(950, y + 45, 700, 14, GREY), 950, 45, 27, 0.9); part("ping", text(1480, y + 24, 270, 17, GREY, 2), 1480, 24, 13)
            for k = 1, 3 do part("grip" .. k, put(1776, y + 21 + k * 9, 24, 3, make("Border", tree)), 1776, 21 + k * 9, 8 + k * 8):SetBrushColor(rgb(GREY)) end -- to take hold of
            r.b:SetBackgroundColor({ R = 0, G = 0, B = 0, A = 0 }); put(880, y, 940, TALL, r.b); r.b:SetVisibility(1); q.people[i] = r
            part("outb", put(OUT, y + 22, 112, 34, make("Border", tree)), OUT, 22, 7, nil, 112, 34):SetBrushColor(rgb(TAKE)); part("outt", text(OUT, y + 31, 112, 13, WHITE, 1), OUT, 31, 16) end -- the host removes this player: no button of its own, the row's button is asked where the mouse was
        q.menu:SetVisibility(1); order("news"); return q
    end
    local function stage(id) return (id:gsub("(%l)(%u)", "%1 %2"):gsub("(%a)(%d)", "%1 %2"):gsub("(%d)(%u%l)", "%1 %2")) end
    -- The stage: the host picks it, everybody else gets it.
    local function picked() local d = live("RaceEventDataComponent"); local id = d and d.TrackId:ToString() or "None"; return id ~= "None" and id or nil end
    local function redraw() -- the card with the stage only looks once: taken out and put back it looks again
        for _, b in ipairs(FindAllOf("WB_HubTrackButton_C") or {}) do if b:GetFullName():find("Transient") then local p = b:GetParent(); if ok(p) and p:GetChildrenCount() == 1 then local t = b.VariantsInfo; if ok(t) then pcall(function() t:Reset(true) end) end; b:RemoveFromParent(); local n = p:AddChild(b); n:SetHorizontalAlignment(0); n:SetVerticalAlignment(0); n:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end end end
    end
    local asked_for = {}
    -- What the game knows of its stages, those of mods too: they stand in the same tables. Only a row that is there may be asked for. Capital letters don't count, the game may write a name in either way.
    local lists, facts = {}, {}
    local function list(k)
        if lists[k] then return lists[k] end; local t = StaticFindObject(TABLES:format(k, k)); if not ok(t) then return end; local names, n = {}, 0; try("the list of stages", function() for _, x in ipairs(t:GetRowNames()) do if type(x) ~= "string" then x = x:ToString() end; names[x:lower()] = x; n = n + 1 end end); if n > 0 then lists[k] = names; return names end
    end
    local function level(asset) -- the name of the level behind a stage: DT_Tracks names a row of DT_Levels, and that the path
        local t = StaticFindObject("/Game/Data/Database/Main/Common/DT_Levels.DT_Levels"); if not ok(t) then return end; for _, x in ipairs(t:GetRowNames()) do if type(x) ~= "string" then x = x:ToString() end; if x:lower() == asset:lower() then return StaticFindObject("/Script/Engine.Default__KismetSystemLibrary"):Conv_SoftObjectReferenceToString(t:FindRow(x).Value):ToString():match("([^/%.]+)%.?[^/]*$") end end
    end
    local function row(k, name) local l = name and list(k); local real = l and l[name:lower()]; local t = real and StaticFindObject(TABLES:format(k, k)); return ok(t) and t:FindRow(real) or nil end
    local function words(v) local s = ""; pcall(function() s = v:ToString() end); return (s:gsub("[%c|]", " "):gsub("^%s+", ""):gsub("%s+$", "")) end
    local function split(s) local place, id = s:match("^([^/]+)/(.+)$"); return place, id or s end
    local function fact(id) -- of one stage: { place =, title =, circuit =, metres = }, or nil when this game doesn't have it
        local k = id:lower(); if facts[k] ~= nil then return facts[k] or nil end; if not list("TracksVariants") then return end; local v = row("TracksVariants", id); if not v then facts[k] = false; return end; local f = { metres = 0, title = "" }
        pcall(function() f.circuit = v.bIsCircuit == true end); pcall(function() f.metres = math.max(0, math.min(65535, math.floor(v.Length * 1000 + 0.5))) end); local name = ""; pcall(function() name = words(v.StageName) end); if name == "" then pcall(function() name = words(v.Name) end) end
        pcall(function() local t = row("Tracks", v.Track.Row:ToString()); local p = t and t.Location.Row:ToString(); if p and p ~= "None" then f.place = p end; f.level = t and level(t.Asset.Row:ToString()) end); local where = ""; pcall(function() local p = row("TracksLocations", f.place); if p then where = words(p.Name) end end)
        if name ~= "" and k:find("reverse$") then pcall(function() local o = row("TracksVariants", (k:gsub("reverse$", "forward"))); if o and (words(o.StageName) == name or words(o.Name) == name) then name = name .. " (reverse)" end end) end
        if name ~= "" then f.title = (where ~= "" and where:lower() ~= name:lower()) and where .. ": " .. name or name end; facts[k] = f; return f
    end
    local function title(place) local _, id = split(place); local f = fact(id); if f and f.title ~= "" then return f.title end; if place == ui.stage and (ui.title or "") ~= "" then return ui.title end; return stage(id) end
    local function circuit(place) if not place or place == "" then return false end; local _, id = split(place); local f = fact(id); return f ~= nil and (f.circuit == true or menu.round[id:lower()] == true) end
    local function modded(place) local at, id = split(place); local f = fact(id); at = f and f.place or at; return at ~= nil and not OWN[at:lower()] end; menu.modded = modded; menu.round = {} -- stages seen on the road: goes round or not, by main.lua
    -- Is the host's stage in this game? 0 can't say, 1 yes, 2 no, 3 another version of it, 5 no, but its files are here; and what to do about it.
    local looked = 0
    local function anew() if os.time() - looked < 5 and os.time() >= looked then return end; looked = os.time(); lists = {}; for k, f in pairs(facts) do if not f then facts[k] = nil end end end -- a stage that wasn't there may be by now
    local function here(place) -- the host's stage under the place it has in this game: the same stage of a mod can stand under another one
        local at, id = split(place or ""); local p, v = list("TracksLocations"), list("TracksVariants"); if not at or not p or not v or p[at:lower()] or not v[id:lower()] then return place end; local f = fact(id); return f and f.place and f.place .. "/" .. id or place
    end
    local function lacks(place) -- for the log: which part of it isn't there, and what comes near
        local at, id = split(place); local p, v = list("TracksLocations") or {}, list("TracksVariants") or {}; local n, near = 0, {}; local k = id:lower():gsub("%W", ""):gsub("forward$", ""):gsub("reverse$", ""):gsub("full$", "")
        for l, x in pairs(v) do n = n + 1; if #k > 4 and #near < 4 and l:gsub("%W", ""):find(k:sub(1, math.max(5, #k // 2)), 1, true) then near[#near + 1] = x end end; table.sort(near)
        return "place " .. (not at and "not said" or p[at:lower()] and "there" or "missing") .. ", stage " .. (v[id:lower()] and "there" or "missing") .. " among " .. n .. (#near > 0 and ", like it: " .. table.concat(near, ", ") or "")
    end
    local function has(place)
        place = here(place); local at, id = split(place); local places, stages = list("TracksLocations"), list("TracksVariants"); if not places or not stages then return 0 end
        local there = not at or places[at:lower()]; if there and stages[id:lower()] then local mine, his = (fact(id) or { metres = 0 }).metres, tonumber(ui.metres) or 0; local off = math.abs(mine - his); if mine > 0 and his > 0 and off > (at and not OWN[at:lower()] and 50 or 0) then return 3 end; return 1, nil, mine > 0 and his > 0 and off > 0 and mine or nil end --[[ a mod's length may be measured by a tool on each PC, ACR Launcher does, and two versions of it needn't agree to the metre ]]
        if at and OWN[at:lower()] or not at then return 2, "It isn't in your version of the game. Update the game or install the mod it comes from, then restart the game" end
        -- are at least its files here? The level's name is most often the stage's without the way it is driven. Asked again now and then: it may be installed meanwhile, but the game reads its mods only when it starts
        local l = id:gsub("Forward$", ""):gsub("Reverse$", ""):gsub("Full$", ""):gsub("Cut%d+$", ""); local a, t = ui.levels[l:lower()], asked_for[l:lower()]; if a ~= 1 and (not t or a == 0 and type(t) == "number" and os.time() - t >= 30) then asked_for[l:lower()] = os.time(); order("level|" .. l) end
        local by = at:lower():find("^acrlauncher") -- ACR Launcher made the menu entry, for a stage without one of its own
        if a == 1 then return 5, by and "Its files are here, but not in the game's menu. Close the game, open ACR Launcher, and start the game again from there" or "Its files are here, but the game started without them. Close the game and start it again" end
        if by then return 2, "Close the game, install it with ACR Launcher, and start the game again" end
        return 2, there and "Your version of the mod doesn't have it. Download and install the newest version of the mod, then restart the game" or "It comes from a mod. Install it, or if you have it already, close the game and start it again"
    end
    local own -- the levels of the game's own stages: a mod may put a new stage on one of them
    local function installed(place) -- false: the stage stands in the game's lists, but its level was found in no mod. A mod packed without a list of its files looks the same, so this is a warning and never a lock
        local f = fact(select(2, split(place))); if not f or not f.level or not modded(place) then return true end; local l = f.level:lower()
        if not own then local t, n = {}, 0; for _, x in pairs(list("Tracks") or {}) do pcall(function() local r = row("Tracks", x); if OWN[r.Location.Row:ToString():lower()] then t[(level(r.Asset.Row:ToString()) or ""):lower()] = true; n = n + 1 end end) end; if n == 0 then return true end; own = t end
        if own[l] then return true end; local a = ui.levels[l]; if a == nil and not asked_for[l] then asked_for[l] = true; order("level|" .. f.level) end; return a ~= 0
    end
    local answered
    local function check_stage() -- as soon as the host has picked, wherever in the menu this player is
        if ui.state ~= "guest" and ui.state ~= "host" or not ui.stage then menu.doubt = nil end; if lost and (lost ~= ui.stage or ui.state ~= "host" and ui.state ~= "guest") then lost = nil end
        if ui.state == "host" and ui.stage then local d = (flop[ui.stage] or not installed(ui.stage)) and ui.stage or nil; if d ~= menu.doubt then menu.doubt = d; if d then log(flop[d] and d .. " could not be loaded before" or "the level of " .. d .. " was found in no mod") end; if page then page.dirty = true end end end
        if ui.state ~= "guest" then answered = nil; menu.missing = nil; menu.help = nil; menu.other = nil; return end; if not ui.stage then menu.missing = nil; menu.help = nil; menu.other = nil; answered = nil; return end
        if menu.missing then anew() end; local v, help, near = has(ui.stage); if (v == 1 or v == 3) and (flop[ui.stage] or not installed(ui.stage)) then v = 4 end; local now = ui.stage .. "|" .. v .. "|" .. (ui.metres or "") .. "|" .. (help or ""); if now == answered then return end; answered = now; menu.missing = (v == 2 or v == 5) and ui.stage or nil; menu.help = help; menu.other = v == 3; menu.doubt = v == 4 and ui.stage or nil; if v > 0 then order("have|" .. v .. "|" .. ui.stage) end
        if v == 1 and near then log("the host's stage " .. ui.stage .. " is " .. ui.metres .. " m long, here " .. near .. ": taken for the same") elseif v == 2 or v == 5 then log((v == 5 and "the files are here, but " or "") .. "this game doesn't have the host's stage " .. ui.stage .. ": " .. lacks(ui.stage)) elseif v == 4 and not flop[ui.stage] then log("the level of " .. ui.stage .. " was found in no mod") elseif v == 3 then log("the host's stage " .. ui.stage .. " is " .. ui.metres .. " m long, here " .. fact(select(2, split(ui.stage))).metres) end; if page then page.dirty = true end
    end
    local function laps() local n = tonumber(ui.laps) or 1; return n == 1 and "1 lap" or n .. " laps" end
    local locked, tried, sent, sent_at = {}, 0, "", 0
    local function unlock() for n, b in pairs(locked) do pcall(function() if ok(b) then b:SetIsEnabled(true); if b.ButtonText and b.ButtonText:ToString() == WAIT then b:SetButtonText(FText("Start Session")) end end end); locked[n] = nil end end
    local function hold(b) if b:GetIsEnabled() then b:SetIsEnabled(false); locked[b:GetFullName()] = b end end
    -- Weather and time: the host sets them, everybody else gets them.
    local function settings() for _, c in ipairs(FindAllOf("RaceEventRaceSettingsFreePracticeComponent") or {}) do if ok(c) and c:GetFullName():find("PersistentLevel") then return c.WeatherOptions end end end
    local function weather(o)
        local t = {}; for i, w in ipairs(W) do local v = o[w[1]]; if w[2] then v = v[w[2]] end; if type(v) == "boolean" then v = v and 1 or 0 end; if type(v) ~= "number" then error("no number for " .. (w[2] or w[1]), 0) end; t[i] = w.f and w.f:format(v) or ("%d"):format(math.floor(v)) end; return table.concat(t, ",")
    end
    local function set_weather(o, s)
        local v = {}; for x in s:gmatch("[^,]+") do v[#v + 1] = tonumber(x) end; if #v ~= #W then return end
        for i, w in ipairs(W) do local x = v[i]; if not w.f then x = math.floor(x) end; local at, k = o, w[1]; if w[2] then at, k = o[w[1]], w[2] end; if type(at[k]) == "boolean" then x = x ~= 0 end; if at[k] ~= x then at[k] = x end end
    end
    local refused -- a weather the library didn't take
    local same, wrote, told = false, 0, nil -- has this game the host's weather
    local function same_weather()
        if ui.state ~= "guest" or not ui.weather then same = ui.state == "guest"; wrote = 0; return end; local o = settings(); if not o then same = false; return end; if told ~= ui.weather then told = ui.weather; wrote = 0 end
        if weather(o) == ui.weather then if not same then log("the host's weather: " .. ui.weather) end; same = true; return end
        if wrote >= 10 then if wrote == 10 then wrote = 11; log("the game doesn't keep the host's weather: " .. weather(o) .. ", not " .. ui.weather) end; same = true; return end -- better a race in other weather than none
        same = false; wrote = wrote + 1; set_weather(o, ui.weather); if weather(o) == ui.weather then same = true; log("the host's weather: " .. ui.weather) end
    end
    local refusal
    local function same_stage()
        if ui.state == "host" then local now = picked(); local f = now and fact(now); if now then local g = live("GarageComponent"); if g and g:GetSelectedTrackVariantId():ToString() == now then now = g:GetSelectedTrackLocationId():ToString() .. "/" .. now elseif f and f.place then now = f.place .. "/" .. now end end; local w = ""; try("weather", function() local o = settings(); if o then w = weather(o) end end); local all = now and now .. "|" .. w .. "|" .. (f and f.title or "") .. "|" .. (f and f.metres or 0) .. "|" .. (now and circuit(now) and 1 or 0); if now and all ~= sent then sent = all; menu.mute = nil; order("stage|" .. sent); sent_at = os.time(); log("picked: " .. sent) elseif now and not ui.stage and os.time() - sent_at > 5 and menu.mute ~= now then menu.mute = now; log("the library didn't take the stage's name " .. now) elseif w ~= "" and not ui.weather and os.time() - sent_at > 5 and refused ~= w then refused = w; log("the library didn't take the weather " .. w) end; return end; sent = ""; check_stage(); if ui.state ~= "guest" or not ui.stage or menu.missing then return end
        local now = picked(); if not now then return end; local place, id = split(here(ui.stage)); if now:lower() == id:lower() then if tried ~= 0 then tried = 0; redraw(); log("the host's stage: " .. now) end; return end
        if tried ~= 0 and os.time() - tried < 3 then return end; tried = os.time(); if page then page.dirty = true end
        if place then local g = live("GarageComponent"); if not g then return end; g:SelectTrackLocation(FName(place)); g:SelectTrackVariant(FName(id)); if g:GetSelectedTrackVariantId():ToString():lower() ~= id:lower() then if refusal ~= id then refusal = id; log("this game doesn't take the host's stage " .. id) end; return end end; refusal = nil -- the game would take any name and then load nothing
        local c = live("PlayerRaceConfigurationComponent"); if c then c:ServerSetTrack(FName(id)) end
    end
    -- ACR Recce keeps its mode when its tile was pressed and then left with Back, and would lay its notebook over our race. It ends when it hears that Free Practice was pressed, so our tile says that once.
    local function end_recce() local b = pressed; if not ok(b) then return end; local name = b.ButtonName; local n = name:ToString(); deaf = true; pcall(function() b.ButtonName = FName("FreePractice"); b:HandleButtonClicked() end); b.ButtonName = FName(n); deaf = false end
    local function to_stage() if ui.state == "guest" and (not ui.stage or menu.missing) then return end; --[[ a guest may go as soon as the host has picked: there the car is chosen, and the game's button waits for the host ]] lost = nil; start = nil; went = nil; if os.time() - opened >= 2 then try("recce", end_recce) end; close(); order("note"); if os.time() - opened < 2 then return end; opened = os.time(); ours = true; local fsm = live("FSM_MainPCClient_C"); local t = { Type = 1, Value = FName("SetupFreePractice") }; if fsm and fsm:IsValidTransition(t) then fsm:Trigger(t) else log("the menu isn't ready for it") end end
    local form, last = false, { ip = "", code = "" }; do local f = io.open(link .. "last.txt", "r"); if f then last.ip = (f:read("l") or ""):gsub("[^%w%.:%-]", ""); menu.used[(f:read("l") or ""):gsub("%W", "")] = true; f:close() end end
    local function show_form(on) form = on; ui.said = ""; if page then page.dirty = true; page.state = nil; if on then page.box[1]:SetText(FText(last.ip)); page.box[2]:SetText(FText("")); page.filled = false; page.asked = nil; page.peek = os.time(); ui.found = nil; order("look") end end end
    local function typed(i) local s = ""; pcall(function() s = page.box[i]:GetText():ToString() end); return (s:gsub("[^%w%.:,%-]", "")) end
    local function join() last.ip = typed(1); last.code = typed(2):upper(); menu.used[last.code] = true; local f = io.open(link .. "last.txt", "w"); if f then f:write(last.ip .. "\n" .. last.code .. "\n"); f:close() end; order("join|" .. player() .. "|" .. last.ip .. " " .. last.code) end
    local prefs = { tags = "smart", thin = false }; local pushed = 0; do local f = io.open(link .. "prefs.txt", "r"); if f then local t = f:read("l"); prefs.thin = f:read("l") == "less"; f:close(); for _, k in ipairs(TAGS) do if t == k then prefs.tags = k end end end end
    local function keep() local f = io.open(link .. "prefs.txt", "w"); if f then f:write(prefs.tags .. "\n" .. (prefs.thin and "less" or "full") .. "\n"); f:close() end; page.dirty = true end
    local function set_tags(i) prefs.tags = TAGS[i]; keep() end
    local function dust_row() return { "Dust clouds behind cars", prefs.thin and "For all: hardly any cloud of dust or snow, so you see past the cars" or "For all: all the dust and snow, as in the game", pick = { "FULL", "LESS", now = prefs.thin and 2 or 1, set = function(i) prefs.thin = i == 2; pushed = 0; keep() end } } end -- up to 0.9 the file said thin: that isn't taken over
    local function tag_row() for i, k in ipairs(TAGS) do if k == prefs.tags then return { "Names over cars", ({ "A small mark, the name only when it helps", "The name all the time", "Nothing over the cars" })[i], pick = { "SMART", "ALWAYS", "OFF", now = i, set = set_tags } } end end end
    -- The server browser. It asks for the list when it is opened, on Refresh, and every 15 s for three minutes; closed it asks for nothing. A race keeps its row as long as nobody refreshes: a click must never hit another one than the eye saw.
    local PER = 9
    function menu.find(on) -- opens it, or looks again from the start
        if on then menu.browse = { rows = {}, at = 1, since = os.time(), asked = os.time(), clear = true, seen = ui.finds }; ui.said = ""; order("find") else menu.browse = nil; order("found") end; if page then page.dirty = true; page.aim = nil; page.rows[1].b:SetKeyboardFocus() end
    end
    function menu.found() -- what came goes into the rows
        local b = menu.browse; if not b then return end; local now = os.time(); if page and ui.state == "off" and now - b.asked >= 15 and now - b.since < 180 then b.asked = now; order("find") end; if not b.old and now - b.since >= 180 then b.old = true; if page then page.dirty = true end end
        if not ui.finds or ui.finds == b.seen then return end; b.seen = ui.finds; local _, others, why = ui.finds:match("^(%d+)|(%d+)|(.*)$"); b.others = tonumber(others) or 0; b.why = why ~= "" and why or nil; b.come = true; if page then page.dirty = true end; if b.why then return end
        local new = {}; for _, x in ipairs(ui.races) do new[x.code] = x end; if b.clear then b.clear = nil; b.rows = {} end; for i, x in ipairs(b.rows) do local y = new[x.code]; if y then b.rows[i] = y; new[x.code] = nil else x.gone = true end end
        local more = {}; for _, x in ipairs(ui.races) do if new[x.code] then more[#more + 1] = x end end; local rank = { lobby = 1, results = 2, countdown = 3, racing = 4 }; for i, x in ipairs(more) do x.i = i end; table.sort(more, function(p, q) if p.phase ~= q.phase then return rank[p.phase] < rank[q.phase] end; if p.here ~= q.here then return p.here > q.here end; return p.i < q.i end); for _, x in ipairs(more) do b.rows[#b.rows + 1] = x end
    end
    function menu.browser() -- its rows: Refresh, the races, more of them, Back
        local b = menu.browse; if ui.state == "connecting" then return { { "Cancel", "", go = function() order("leave") end } } end; local open = 0; for _, x in ipairs(b.rows) do if not x.gone then open = open + 1 end end; local old = b.others and b.others > 0 and (b.others == 1 and "1 more race needs" or b.others .. " more races need") .. " another version of this mod" or nil
        local t = { { "Refresh", b.old and "This list is a few minutes old. Press here to look again" or b.why or not b.come and "Looking for races..." or open == 0 and (old or "No public race is open now. Host one, and set it to PUBLIC") or (open == 1 and "1 race to join" or open .. " races to join") .. (old and ". " .. old or ""), go = function() menu.find(true) end } }
        for i = b.at, math.min(#b.rows, b.at + PER - 1) do local x = b.rows[i]; local now = (x.host ~= "" and "Host: " .. x.host .. ". " or "") .. (({ lobby = "In the menu, not started yet", countdown = "About to start. You can drive in the next race", racing = "Racing now. You can drive in the next race", results = "Just finished, the next race comes soon" })[x.phase] or "")
            t[#t + 1] = x.gone and { x.name ~= "" and x.name or "No stage picked yet", "Full or no longer open", go = function() end } or { x.name ~= "" and x.name or "No stage picked yet", now .. (x.laps > 1 and ". " .. x.laps .. " laps" or ""), mark = x.here .. "/" .. x.most, go = function() ui.said = ""; menu.used[x.code] = true; order("join|" .. player() .. "| " .. x.code) end } end
        if #b.rows > PER then local last = b.at + PER > #b.rows; t[#t + 1] = { last and "Back to the first races" or "More races", ("%d to %d of %d"):format(b.at, math.min(#b.rows, b.at + PER - 1), #b.rows), go = function() b.at = last and 1 or b.at + PER; page.dirty = true end } end
        t[#t + 1] = { "Back", "", go = function() menu.find(false) end }; return t
    end
    function menu.newer() return ui.new and menu.later ~= ui.new and ui.state == "off" and not form and not menu.browse end -- the question about a newer version. Its rows come after the others: none of them moves under a hand
    local function wanted() -- the rows for how things stand
        if menu.browse and (ui.state == "off" or ui.state == "connecting") then return menu.browser() end
        local st = ui.state; if form and st == "off" then return { { "IP address", "Leave it empty with a code of 8 letters", box = 1 }, { "Code", "", box = 2 }, { "Join", "The host sees the code on this page", go = join },
            { "Paste", "The code or the whole invitation you copied", go = function() page.filled = false; page.asked = true; ui.found = nil; order("look") end }, { "Back", "", go = function() show_form(false) end } } end local back = { "Back", st == "host" and "Without this page or the stage the race closes after a minute" or "", go = close }
        if st == "off" then return { { "Host a race", "The race runs in your game. You get a code for the others", go = function() order("host|" .. player()) end }, { "Join a race", "With the code from the host", go = function() show_form(true) end }, { "Server browser", "Public races you can join right now, without a code", go = function() menu.find(true) end }, back, menu.newer() and { "Get version " .. ui.new, "Opens its download page in your browser. Nothing is installed by itself", go = function() order("get") end, main = true } or nil, menu.newer() and { "Not now", "You are asked again after the next start of the game", go = function() menu.later = ui.new; page.dirty = true; page.aim = nil; page.rows[1].b:SetKeyboardFocus() end } or nil } end
        if st == "connecting" and form then return { { "Cancel", "", go = function() order("leave") end }, back } end; if st == "connecting" or st == "none" then return { back } end; local leave = { "Leave the race", st == "host" and "The race ends for everybody" or "", go = function() order("leave") end }
        local lack = st ~= "host" and menu.missing; local early = st ~= "host" and ui.ready ~= "1" and ui.stage ~= nil and not lack; local free = st == "host" or (ui.ready == "1" or early) and not lack; local round = circuit(ui.stage); local perhaps = not round and ui.stage and modded(ui.stage) and menu.round[select(2, split(ui.stage)):lower()] == nil -- a map from a mod that doesn't say it goes round: known for sure once it was driven
        local go = { lack and "You don't have the host's stage" or early and "Choose your car" or free and "To the stage" or "Wait for the host to pick the stage", st == "host" and (menu.mute and "The others can't get this stage: its name is too long or has odd signs" or ui.stage and modded(ui.stage) and "This stage comes from a mod, everybody needs it: " .. title(ui.stage) or "You pick the stage, the weather and the time for everybody. Any car") or lack and "Missing: " .. title(lack) or st ~= "host" and menu.doubt and "This stage may not be fully installed here: " .. title(menu.doubt) or menu.other and "Your version of this stage isn't the host's: " .. title(ui.stage) or early and "The host picked " .. title(ui.stage) .. (round and ", " .. laps() or "") .. ". Pick your car now: you can change it until the host starts" or not free and "You can go as soon as the host has picked the stage" or ui.stage and "The host picked " .. title(ui.stage) .. (round and ", " .. laps() or "") .. ". Any car" or "The host picks the stage. Any car", go = to_stage, main = free }; if st ~= "host" then return { go, tag_row(), leave, back } end
        if menu.ask and #ui.players < 2 then menu.ask = nil end
        if menu.ask then return { -- a new code: with the players who are here, or without them
            { "New code, the players stay", "Who is here stays in the race. Nobody new gets in with the old code", go = function() menu.ask = nil; page.dirty = true; order("code") end, main = true },
            { "New code, remove everybody", "All other players go. They can come back with the new code if you give it to them", go = function() menu.ask = nil; page.dirty = true; order("code|1") end },
            { "Keep the code", "Nothing changes", go = function() menu.ask = nil; page.dirty = true end } } end
        local gap, bots, auto = tonumber(ui.gap) or 0, tonumber(ui.bots) or 0, ui.auto == "1"
        local rows = { { "Copy the invitation", "One line with your IP address and the code, to paste into a message", go = function() order("copy") end }, go,
            { "Start by itself", auto and "When everybody is on the stage" or "You start it with F9", on = auto, set = function(v) ui.auto = v and "1" or "0"; order("auto|" .. ui.auto) end },
            { "Seconds between cars", gap == 0 and "All together from the grid" or "One after another", slide = gap, most = 60, step = 5, unit = " s", set = function(v) ui.gap = tostring(v); order("gap|" .. v) end },
            { "Starting order", ({ [0] = "The last winner starts first", "Drawn anew for each race", "Drag the players on the right" })[tonumber(ui.order) or 0], pick = { "RESULT", "RANDOM", "MY OWN", now = (tonumber(ui.order) or 0) + 1, set = function(i) ui.order = tostring(i - 1); order("order|" .. i - 1) end } },
            ui.easy == "1" and { "Who can join", ui.list == "1" and "Anybody, in the server browser. Others see your name and IP address" or "Only who gets the code. PUBLIC shows your name in the server browser", pick = { "PRIVATE", "PUBLIC", now = ui.list == "1" and 2 or 1, set = function(i) ui.list = tostring(i - 1); order("list|" .. ui.list) end } } or { "Use public IP", "To join over the internet without Tailscale", on = (ui.pub or "") ~= "", set = function(v) page.show = false; ui.pub = v and "..." or ""; order("public|" .. (v and 1 or 0)) end },
            { "New code", #ui.players > 1 and "The old one stops working at once. You are asked who stays" or "The old one stops working at once", go = function() if #ui.players > 1 then menu.ask = true; page.dirty = true else order("code") end end },
            { "Test drivers", "To try it alone", slide = bots, most = 9, step = 1, unit = "", set = function(v) ui.bots = tostring(v); order("bots|" .. v) end }, tag_row(), dust_row(), leave, back }
        if not round and not perhaps then table.insert(rows, 3, { "Laps", ui.stage and "None here: this stage runs once, from start to finish. Only circuits have laps" or "Pick a stage first. Only circuits have laps", go = function() end }) end
        if round or perhaps then table.insert(rows, 3, { "Laps", round and "Around " .. title(ui.stage) or "Only count if this map goes round, which it doesn't say", slide = tonumber(ui.laps) or 3, least = 1, most = 20, step = 1, unit = "", set = function(v) ui.laps = tostring(v); order("laps|" .. v) end }) end; return rows
    end
    local function address() -- which of the host's addresses is for whom
        local lan, net; local port = (ui.at or ""):match(":(%d+)$"); for a in (ui.at or ""):gsub(":%d+$", ""):gmatch("[^,]+") do local x, y = a:match("^(%d+)%.(%d+)%."); x, y = tonumber(x), tonumber(y); if x == 100 and y and y >= 64 and y < 128 then net = net or a else lan = lan or a end end
        port = port and ":" .. port or ""; return lan and lan .. port, net and net .. port
    end
    local function controls(r, x) -- what a row has at its right end
        local on, pick, slide = x and x.on ~= nil, x and x.pick, x and x.slide; local function see(k, v) v = v and true or false; if r.was[k] ~= v then r.was[k] = v; r[k]:SetVisibility(v and 3 or 1) end end
        see("track", on); see("knob", on); if on then r.track:SetBrushColor(rgb(x.on and GREEN or DIM, x.on and 1 or 0.6)); r.knob_at:SetPosition({ X = x.on and 781 or 749, Y = r.y + 24 }) end
        for _, k in ipairs({ "line", "full", "grip", "mark" }) do see(k, slide ~= nil and slide ~= false or k == "mark" and x ~= nil and x.mark ~= nil) end; if x and x.mark then r.mark:SetText(FText(x.mark)) end; if slide then local w = LONG * math.min(1, slide / x.most); r.full_at:SetSize({ X = math.max(1, w), Y = 6 }); r.grip_at:SetPosition({ X = FROM + w - 7, Y = r.y + 22 }); r.mark:SetText(FText(slide .. x.unit)) end
        local n = pick and #pick or 0; for i, g in ipairs(r.seg) do local v = i <= n; if g.seen ~= v then g.seen = v; g.back:SetVisibility(v and 3 or 1); g.text:SetVisibility(v and 3 or 1) end; if v then local w = WIDE / n; g.at:SetPosition({ X = LEFT + (i - 1) * w, Y = r.y + 17 }); g.at:SetSize({ X = w - 4, Y = 36 }); g.text.Slot:SetPosition({ X = LEFT + (i - 1) * w, Y = r.y + 23 }); g.text.Slot:SetSize({ X = w - 4, Y = 26 }); g.text:SetText(FText(pick[i])); g.look = nil end end
    end
    local function fill()
        if not page.dirty then return end; page.dirty = false; local st = ui.state; if page.state ~= st then page.show = false end; local function veil(a) return page.show and a or HIDDEN end; local code = (ui.code or "") ~= "" and (page.show and ui.code or "*****") or ""; page.head:SetText(FText(st == "off" and menu.browse and "Pick a race to join it. The join service gets your Steam ID, to keep out banned players" or st == "off" and "Race up to nine others on one stage. Online, the join service gets your Steam ID, to keep out banned players" or st == "connecting" and "Connecting..." or st == "none" and "The mod's network part didn't start. " .. (require("door").why or "Close the game, open Install.bat from the unpacked zip and start the game again") or (ui.note or ""))); page.said:SetText(FText(lost and "This stage could not be loaded. Is the mod installed completely?  " .. title(lost) or (ui.said or "") ~= "" and ui.said or (st == "host" or st == "guest") and menu.doubt and title(menu.doubt) .. " seems not to be fully installed here. Download and install the mod, then start the game again" or st == "guest" and menu.missing and title(menu.missing) .. " is missing. " .. (menu.help or "") or "")); page.news:SetText(FText(ui.mine and "Version " .. ui.mine .. (ui.new and ". " .. ui.new .. " is out" or "") or ""))
        local w = wanted(); page.want = w; for i, r in ipairs(page.rows) do local x = w[i]; r.look = nil; for _, k in ipairs({ "back", "title", "about" }) do r[k]:SetVisibility(x and 3 or 1) end; r.b:SetVisibility(x and 0 or 1); if x then r.title:SetText(FText(x[1])); r.about:SetText(FText(x[2])) else r.edge:SetVisibility(1) end; controls(r, x) end
        for i, b in ipairs(page.box) do b:SetVisibility(form and st == "off" and 0 or 1) end
        if form and st == "off" and ui.found and not page.filled then page.filled = true; local a, c = ui.found:match("^([^|]*)|(.*)$"); if a and menu.used[c] and not page.asked then page.filled = false elseif a then page.asked = nil; page.box[1]:SetText(FText(a)); page.box[2]:SetText(FText(c)); page.said:SetText(FText("Filled in from what you copied. Press Join")) end end
        local host, newer = st == "host", menu.newer(); for _, k in ipairs({ "card", "t1", "ip", "t2", "code", "more", "more2" }) do page[k]:SetVisibility((host or newer) and 3 or 1) end; page.cover:SetVisibility(host and 0 or 1); page.hint:SetVisibility(host and 3 or 1); page.hint:SetText(FText(page.show and "Click to hide" or "Click to show"))
        if newer then page.t1:SetText(FText("NEW VERSION")); page.ip:SetText(FText(ui.new)); page.t2:SetText(FText("YOU HAVE")); page.code:SetText(FText(ui.mine or "")); page.more:SetText(FText(ui.fits == "0" and "You can't race with players who have the new version until you install it too." or ui.fits == "1" and "You can still race with players who have the new version." or "")); page.more2:SetText(FText("Close the game before you install it."))
        elseif host and ui.easy == "1" then page.t1:SetText(FText("CODE")); page.ip:SetText(FText(code)); page.t2:SetText(FText("")); page.code:SetText(FText("")); local lan, net = address(); page.more:SetText(FText("This code is all the others need, at home or over the internet. " .. (ui.list == "1" and "Your race is public, others can also join from the server browser." or "Only give it to people you know."))); page.more2:SetText(FText((net or lan) and "Should it fail, they can try the code together with the IP address " .. veil(net or lan) .. (net and " (Tailscale)" or " (same house)") .. "." or ""))
        elseif host and (ui.pub or "") ~= "" then local lan = address(); local port = ui.port or "27960"; local good = ui.pub:find("%d"); page.t1:SetText(FText("PUBLIC IP ADDRESS")); page.ip:SetText(FText(good and veil(ui.pub .. (port ~= "27960" and ":" .. port or "")) or ui.pub == "?" and "Not found" or "Looking...")); page.t2:SetText(FText("CODE")); page.code:SetText(FText(code))
            page.more:SetText(FText("Your router must pass UDP port " .. port .. " on to " .. (page.show and lan or "this PC"):gsub(":%d+$", "") .. " (port forwarding).")); page.more2:SetText(FText("Only give it to people you know. In the same house they use " .. (lan and veil(lan) or "?") .. "."))
        elseif host then local lan, net = address(); page.t1:SetText(FText(net and "IP ADDRESS (Tailscale)" or "IP ADDRESS")); page.ip:SetText(FText((net or lan) and veil(net or lan) or "?")); page.t2:SetText(FText("CODE")); page.code:SetText(FText(code)); page.more:SetText(FText(net and lan and "In the same house they can also use " .. veil(lan) or "This address works in the same house."))
            page.more2:SetText(FText(net and "Everybody who joins from elsewhere needs Tailscale too, in the same network." or "Over the internet: all install Tailscale, or use your public IP and open the port.")) end
        page.who:SetText(FText(#ui.players > 0 and (ui.order == "1" and "PLAYERS" or host and "STARTING ORDER: DRAG A PLAYER UP OR DOWN" or "STARTING ORDER") or "")); for i, r in ipairs(page.people) do local p = ui.players[i]; for _, k in ipairs({ "back", "edge", "place", "name", "about", "ping" }) do r[k]:SetVisibility(p and 3 or 1) end; local free = p and host and #ui.players > 1; for k = 1, 3 do r["grip" .. k]:SetVisibility(free and 3 or 1) end; r.b:SetVisibility(free and 0 or 1); if p then r.edge:SetBrushColor(rgb(ui.order == "1" and GREY or COLOUR[i] or GREY)); r.place:SetText(FText(ui.order == "1" and "?" or tostring(i))); r.name:SetText(FText(p.name .. (p.me and "  (you)" or ""))); local odd = p.has == 5 and p.stage == "" and "Has to restart the game for this stage" or p.has == 2 and p.stage == "" and "Doesn't have this stage" or p.has == 4 and p.stage == "" and "May not have this stage" or p.has == 3 and "Has another version of this stage"; local car = menu.cars.name((ui.picks or {})[p.id]); r.about:SetText(FText(odd or p.stage ~= "" and "On " .. title(p.stage) .. (car ~= "" and "  ·  " .. car or "") or car ~= "" and "Car: " .. car or "In the menu")); r.about:SetColorAndOpacity({ SpecifiedColor = rgb(odd and AMBER or GREY), ColorUseRule = 0 }); r.ping:SetText(FText(p.me and "" or p.ping .. " ms")) end; local can = p and host and not p.me; local sure = can and page.sure == p.id; r.outb:SetVisibility(can and 3 or 1); r.outt:SetVisibility(can and 3 or 1); if can then r.outt:SetText(FText(sure and "SURE?" or "REMOVE")); r.outb:SetBrushColor(rgb(sure and RED or TAKE)) end end
        if page.state ~= st then if st == "host" or st == "guest" then form = false; menu.browse = nil end; local again = form and page.state == "connecting" and st == "off"; page.state = st; if again then page.box[2]:SetKeyboardFocus() else page.rows[1].b:SetKeyboardFocus() end end -- a wrong code: back to the form, not to the start
    end
    -- The mouse, in the measures of the page. The three lines about it are all the page knows of the mouse.
    local layout = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
    local function hand() local p = layout:GetMousePositionOnViewport(page.m); return p.X - page.side(), p.Y end
    local function over_it(b) return b:IsHovered() end
    local function held(b) return b:IsPressed() end
    local function change(x, by) -- one step on, or back
        if x.on ~= nil then if by == 0 then x.set(not x.on) elseif (by > 0) ~= x.on then x.set(by > 0) end elseif x.pick then local n = x.pick.now + (by == 0 and 1 or by); if by == 0 and n > #x.pick then n = 1 end; if x.pick[n] then x.pick.set(n) end elseif x.slide then local v = x.slide + (by == 0 and 1 or by) * x.step; if by == 0 and v > x.most then v = x.least or 0 end; x.set(math.max(x.least or 0, math.min(x.most, v))) end; page.dirty = true
    end
    local function click(i, x, mouse) -- with the mouse: exactly what lies under it
        if mouse then local mx = hand(); if x.pick then local k = math.floor((mx - LEFT) / (WIDE / #x.pick)) + 1; if x.pick[k] then if k ~= x.pick.now then x.pick.set(k); page.dirty = true end; return end elseif x.slide then page.sliding = i; return end end; change(x, 0)
    end
    local function slide() -- as long as the button is down the slider follows
        local i = page.sliding; if not i then return end; local x, r = page.want[i], page.rows[i]; if not x or not x.slide then page.sliding = nil; return end
        if held(r.b) then local mx = hand(); local v = math.max(x.least or 0, math.min(x.most, math.floor((mx - FROM) / LONG * x.most / x.step + 0.5) * x.step)); if v ~= x.slide then x.slide = v; x.moved = true; controls(r, x) end else page.sliding = nil; if x.moved then x.set(x.slide); page.dirty = true end end
    end
    local function arrange(n) -- six rows end where the rows on the left do; more than six are lower, so that ten do too
        local low = n > 6; if (page.low or false) == low then return end; page.low = low; STEP, TALL = low and 52 or 88, low and 48 or 80
        for i, r in ipairs(page.people) do local y = MEN + (i - 1) * STEP; r.b.Slot:SetPosition({ X = 880, Y = y }); r.b.Slot:SetSize({ X = 940, Y = TALL }); r.y = 0
            for _, p in ipairs(r.parts) do p[3] = y + (low and p.low or p.big); p[1]:SetPosition({ X = p[2], Y = p[3] }); if p.wide then p[1]:SetSize({ X = p.wide, Y = p.high or TALL }) end; if p.k then p.o:SetRenderTransformPivot({ X = 0, Y = 0 }); local k = low and p.k or 1; p.o:SetRenderScale({ X = k, Y = k }) end end end
    end
    local function move(r, y) if r.y ~= y then r.y = y; for _, p in ipairs(r.parts) do p[1]:SetPosition({ X = p[2], Y = p[3] + y }) end end end
    local function drag(dt) -- a player is taken hold of and put in another place: the others make room
        local d, n = page.drag, #ui.players; local host = ui.state == "host" and n > 1; if not d then arrange(n) end
        if not d and host then for i, r in ipairs(page.people) do if ui.players[i] and held(r.b) then if not r.down then r.down = true; local mx, y; if over_it(r.b) then mx, y = hand() end; if mx and mx >= OUT and mx <= OUT + 112 and not ui.players[i].me then local p = ui.players[i]; if page.sure == p.id and os.clock() - page.sure_at < 4 then page.sure = nil; order("kick|" .. p.id) else page.sure = p.id; page.sure_at = os.clock() end; page.dirty = true --[[ REMOVE, and once more within four seconds, as in the pause menu ]] elseif mx then d = { i = i, from = y, to = i, id = ui.players[i].id }; page.drag = d; for _, p in ipairs(r.parts) do p[1]:SetZOrder(5) end; r.back:SetBrushColor(rgb({ 0.2, 0.012, 0.012 }, 1)) elseif i > 1 then d = { i = i, to = i - 1, id = ui.players[i].id, done = true } end end else r.down = false end end end
        if d and not d.done then local r = page.people[d.i]; if host and ui.players[d.i] and ui.players[d.i].id == d.id and held(r.b) then local _, y = hand(); local by = math.max(-(d.i - 1) * STEP - 20, math.min((n - d.i) * STEP + 20, y - d.from)); d.to = math.max(1, math.min(n, d.i + math.floor(by / STEP + 0.5))); move(r, by) else d.done = true; for _, p in ipairs(r.parts) do p[1]:SetZOrder(0) end; r.lit = nil end end
        for i, r in ipairs(page.people) do if not d or i ~= d.i or d.done then local want = d and not d.done and (i > d.i and i <= d.to and -STEP or i < d.i and i >= d.to and STEP) or 0; if d and d.done then move(r, 0) else move(r, math.abs(want - r.y) < 1 and want or r.y + (want - r.y) * math.min(1, dt * 16)) end end end
        if d and d.done then page.drag = nil; if d.to ~= d.i and ui.players[d.i] then local p = table.remove(ui.players, d.i); table.insert(ui.players, d.to, p); ui.order = "2"; page.wait = os.clock() + 0.8; page.dirty = true; order("place|" .. d.id .. "|" .. d.to - 1) end end -- shown at once; what the host's list says comes a moment later
    end
    -- A controller. The game's menu may move the choice or press a row for the same button, or it may not: a move counts from the row before the button went down, and a row is pressed once.
    local pad, bits, again, asked = nil, 0, 0, 0
    local function buttons() -- what went down since the last picture; up and down, left and right again and again while held
        if not pad then if os.time() == asked then return 0 end; asked = os.time(); pad = io.open(link .. "pad.bin", "rb"); if not pad then return 0 end; pad:setvbuf("no") end
        pad:seek("set", 0); local s = pad:read(1); local now = s and s:byte() or 0; local new = now & ~bits; local t = os.clock(); bits = now; if new ~= 0 then again = t + 0.45 elseif now & 15 ~= 0 and t > again then again = t + 0.12; new = now & 15 end; return new
    end
    local function aim(i) page.aim = i; page.writing = nil; page.till = os.clock() + 0.2; page.keys = i; page.since = 0; page.rows[i].b:SetKeyboardFocus() end
    local function control()
        local new = buttons(); if new == 0 then return end; if not page then if new & PRESS ~= 0 then local t = focused(); if t then chosen(t) end end; return end; if not page.want then return end
        if new & RETREAT ~= 0 then escape = true; return end; local n = #page.want; local at = page.keys or 1; if new & (UP | DOWN) ~= 0 then if page.aim == nil and page.before and os.clock() - (page.since or 0) < 0.15 then at = page.before end; aim(math.max(1, math.min(n, at + (new & UP ~= 0 and -1 or 1)))); return end
        if new & LEFTWARD ~= 0 then nudge = -1 elseif new & RIGHTWARD ~= 0 then nudge = 1 end
        if new & PRESS ~= 0 then if page.writing then enter = true; return end; local x = page.want[at]; if not x or os.clock() - (page.hit or -1) < 0.3 then return end; page.did = os.clock(); if x.box then page.box[x.box]:SetKeyboardFocus() elseif x.go then x.go() else change(x, 0) end end
    end
    local function capitals() -- in the field for the code; and what is copied while the form is open comes in by itself, as long as nothing stands there
        if not form or ui.state ~= "off" then return end; local s = ""; pcall(function() s = page.box[2]:GetText():ToString() end); if s:upper() ~= s then page.box[2]:SetText(FText(s:upper())) end
        if s == "" and not page.asked and os.time() - (page.peek or 0) >= 2 then page.peek = os.time(); page.filled = false; order("peek") end
    end
    local function watch() -- every picture: a click is short, and the colour must follow the mouse at once
        if not (ok(page.all) and ok(page.m)) then page = nil; return end; page.fit(); local over, keys, hit
        for i, r in ipairs(page.rows) do if page.want and page.want[i] then if over_it(r.b) then over = i end; if r.b:HasKeyboardFocus() then keys = i end; if held(r.b) then hit = i end end end
        local writing; for i, b in ipairs(page.box) do if form and b:HasFocusedDescendants() or b:HasKeyboardFocus() then writing = i end end; if writing then page.writing = writing; page.wrote = os.clock() elseif page.writing and os.clock() - page.wrote > 0.4 then page.writing = nil end; hush(page.writing ~= nil or form and ui.state == "connecting", page.box[page.writing or 1]) -- Enter takes the focus out of a field before it gets here
        capitals(); local dots = writing ~= 1; if page.dots ~= dots then page.dots = dots; pcall(function() page.box[1]:SetIsPassword(dots) end) end -- the host's address can only be read while you type it
        if ui.state == "host" then local on = page.cover:IsHovered(); if page.lit ~= on then page.lit = on; page.hint:SetColorAndOpacity({ SpecifiedColor = rgb(on and WHITE or GREY), ColorUseRule = 0 }) end; local press = page.cover:IsPressed(); if press and not page.held then page.show = not page.show; page.dirty = true end; page.held = press end
        local held_to = page.aim; if held_to and os.clock() > page.till and bits & 3 == 0 then page.aim = nil; held_to = nil end; if held_to and not page.want[held_to] then page.aim = nil; held_to = nil end
        if held_to then if keys ~= held_to and not writing then page.rows[held_to].b:SetKeyboardFocus() end; keys = held_to; writing = nil elseif keys and keys ~= page.keys then page.before = page.keys; page.since = os.clock() end
        if over and over ~= page.over and not writing and not held_to then page.rows[over].b:SetKeyboardFocus(); keys = over end; if writing then keys = writing end; page.over = over; page.keys = keys or page.keys
        for i, r in ipairs(page.rows) do if page.want and page.want[i] then local x = page.want[i]; local lit = i == page.keys; if x.pick then local under; if i == over then local mx = hand(); under = math.floor((mx - LEFT) / (WIDE / #x.pick)) + 1 end; for k, g in ipairs(r.seg) do if x.pick[k] then local look = k == x.pick.now and 2 or k == under and 1 or 0; if g.look ~= look then g.look = look; g.back:SetBrushColor(look == 2 and rgb(RED) or rgb(DIM, look == 1 and 0.9 or 0.35)) end end end end; if r.look ~= lit then r.look = lit; r.back:SetBrushColor(rgb(lit and (x.main and { 0.5, 0.02, 0.02 } or { 0.2, 0.012, 0.012 }) or x.main and { 0.3, 0.012, 0.012 } or DARK, (lit or x.main) and 0.95 or 0.7)); r.edge:SetBrushColor(rgb(RED)); r.edge:SetVisibility(lit and 3 or 1) end end end
        slide(); local t = os.clock(); drag(math.min(0.1, t - (page.t or t))); page.t = t
        for i, r in ipairs(page.people) do local lit = not page.drag and ui.players[i] and ui.state == "host" and #ui.players > 1 and over_it(r.b) or false; if r.lit ~= lit and not (page.drag and page.drag.i == i) then r.lit = lit; r.back:SetBrushColor(rgb(lit and { 0.2, 0.012, 0.012 } or DARK, lit and 0.95 or 0.7)) end end
        if page.sure and os.clock() - page.sure_at >= 4 then page.sure = nil; page.dirty = true end
        if nudge ~= 0 then local by = nudge; nudge = 0; local x = page.want[page.keys or 0]; if x and not writing and (x.on ~= nil or x.pick or x.slide) then change(x, by) end end
        if hit and not page.down and page.ready and os.clock() - (page.did or -1) < 0.3 then page.down = true; return end -- the controller has pressed it already
        if hit and not page.down and page.ready then page.down = true; page.hit = os.clock(); local x = page.want[hit]; if x.box then page.box[x.box]:SetKeyboardFocus() elseif x.go then x.go() else click(hit, x, over == hit) end; return end; page.down = hit ~= nil; if not hit then page.ready = true end
    end
    local function failed() -- on the way to a stage, and back in the menu without having been there
        local s = start; start = nil; went = nil; if s and s.there and s.place then flop[s.place] = nil end; if not s or s.there or not s.place or not menu.session() then return end; lost = s.place; flop[lost] = true; menu.show = os.time() + 20; log("the stage could not be loaded: " .. lost); if ui.state == "host" then order("go|0") end; answered = nil; if page then page.dirty = true end
    end
    local function loading() if not start or start.seen then return end; for _, w in ipairs(FindAllOf("WB_LoadingScreen_C") or {}) do if ok(w) and w:GetFullName():find("Transient") and ok(w.BackgroundImage) then start.seen = true end end end
    local function show_failed() -- the page comes up by itself: it says what happened
        if page or not lost and not menu.again or os.time() > menu.show then menu.show = 0; menu.again = nil; return end; for _, m in ipairs(FindAllOf("WB_MainMenu_C") or {}) do local good, on = pcall(function() return ok(m) and m:GetFullName():find("Transient") and m:IsActivated() end); if good and on then open = true end end
    end
    local function come_back() if ui.state == "host" then menu.again = true; menu.show = os.time() + 60 end end -- the host comes from the stage, or from the way to it: back to our page, where the race is
    local out, away = nil, false -- since when the host is in the menu, but not with us; and whether the library knows
    local function outside() -- a host who does something else has no race open: it leaves the server browser at once, and soon it is closed
        if ui.state ~= "host" then out = nil; away = false; return end; if page or ours then out = nil elseif not out then out = os.time() end
        local now = out ~= nil and os.time() - out >= 4; if now ~= away then away = now; order("away|" .. (now and 1 or 0)) end -- a few seconds for the page to come up after a stage
    end
    local function turned_back() -- back on the main page after "To the stage": what is chosen there now is the game's own
        if not ours or os.time() - opened < 3 then return end; for _, m in ipairs(FindAllOf("WB_MainMenu_C") or {}) do local good, on = pcall(function() return ok(m) and m:GetFullName():find("Transient") and m:IsActivated() end); if good and on then ours = false; if start and start.seen then failed() end; start = nil; come_back() end end
    end
    local function hold_stage() if ui.state ~= "guest" then return end; for _, c in ipairs({ "WB_HubTrackButton_C", "WB_HubWeatherButton_C" }) do for _, b in ipairs(FindAllOf(c) or {}) do pcall(function() if b:GetFullName():find("Transient") then hold(b) end end) end end end
    local function may_go() if ui.state ~= "guest" then return true end; if ui.ready ~= "1" or not same or not ui.stage or menu.missing then return false end; local now = picked(); return now ~= nil and now:lower() == select(2, split(ui.stage)):lower() end -- the host is there, and stage and weather are the host's
    local function rename() -- the Free Practice pages, while a race of ours is open
        for _, h in ipairs(FindAllOf("WB_HubTextImage_C") or {}) do pcall(function() if h:GetFullName():find("Transient") and true then local is = h.TextBlock:GetText():ToString(); local want = menu.doubt and TILE .. ": this stage may not be fully installed" or (menu.missing or refusal) and ui.state == "guest" and "You don't have the host's stage" or ui.state == "guest" and ui.stage and TILE .. ": the host's stage" or ui.state == "host" and circuit(ui.stage) and TILE .. ": " .. laps() or TILE; if is ~= want and (is == "Free Practice" or is:find("^" .. TILE) or is:find("^You don't have")) then h.TextBlock:SetText(FText(want)) end end end) end
        for _, c in ipairs({ "WB_ConfirmationButtonHub_C", "WB_CommonServiceParkButton_C" }) do for _, b in ipairs(FindAllOf(c) or {}) do pcall(function() if not b:GetFullName():find("Transient") then return end; local is = b.ButtonText:ToString(); if is ~= "Start Session" and is ~= "Join the race" and is ~= WAIT then return end
            local go = may_go(); local want = go and "Join the race" or WAIT; if is ~= want then b:SetButtonText(FText(want)) end; if not go then hold(b) else local n = b:GetFullName(); if locked[n] then locked[n] = nil; b:SetIsEnabled(true) end end end) end end
    end
    local calls = 0
    -- every picture, but only in the menu
    function menu.step(frame) if page or #tiles > 0 then try("controller", control) end; if page then try("menu page", watch) end; if frame % 6 ~= 0 then return end; beat = beat + 1
        if enter then enter = false; local t = not page and focused(); if t then chosen(t) elseif page and page.writing == 1 then page.box[2]:SetKeyboardFocus() elseif page and page.writing == 2 then join() end end
        if not page then nudge = 0 end; if open then open = false; escape = false; if not page then page = build() end end; if escape then escape = false; if page then if form and ui.state == "connecting" then order("leave") elseif menu.browse and ui.state == "connecting" then order("leave") elseif menu.browse then menu.find(false) elseif form then show_form(false) else close() end end end
        if page and page.menu:GetVisibility() ~= 1 then close() end; if beat % 10 == 1 then look() end; if beat % 5 == 2 then try("back", turned_back) end; if beat % 5 == 4 then outside() end; if start and beat % 3 == 1 then try("loading screen", loading) end; if (menu.show or 0) > 0 and beat % 5 == 3 then try("failed", show_failed) end; rest(); send(); if page and page.wait then if os.clock() > page.wait or os.clock() < page.wait - 2 then page.wait = nil; ui.raw = nil end elseif page and (page.drag or page.sliding) then else if page or beat % 10 == 5 then read() end end; if beat % 10 == 6 or page and page.dirty then try("the host's stage", check_stage) end; if page then menu.found(); fill() end; if (page or #tiles > 0) and os.time() - calls >= 5 then calls = os.time(); order("pad") end
        if ui.state == "host" and ui.thin and (ui.thin == "1") ~= prefs.thin and os.time() - pushed >= 2 then pushed = os.time(); order("thin|" .. (prefs.thin and 1 or 0)) end; local soon = os.time() - opened < 12 and beat % 3 == 0
        if (beat % 10 == 8 or soon) and ours and (ui.state == "host" or ui.state == "guest") then try("stage", same_stage); try("weather", same_weather); rename(); hold_stage() elseif beat % 10 == 8 then sent = ""; unlock() end
        local on = ui.state == "host" or ui.state == "guest"; if not on then menu.car = nil; menu.moved = nil end
        if on and beat % 5 == 0 then try("car", function() local car = menu.cars.read(live("GarageComponent"), log, os.time()); if car and car ~= menu.car then menu.car = car; order("car|" .. car) end end) end -- everybody hears which car is chosen here
        if beat % 5 == 1 or not on then try("cars", function() menu.cars.step({ make = make, rgb = rgb, font = FONT, instance = U.GetGameInstance }, ui.players, ui.picks or {}, ui.ready == "1", on and ours and not page and #ui.players > 1) end) end
        if ui.state == "guest" and ui.stage and not menu.missing then if ours then menu.moved = ui.stage elseif page and not form and menu.auto ~= false and menu.moved ~= ui.stage and os.time() - opened >= 2 then menu.moved = ui.stage; log("the host has picked " .. ui.stage .. ": on to the cars"); to_stage() end end -- the host has picked: everybody goes on to choose a car, once for each stage
    end
    function menu.tags() return prefs.tags end
    function menu.thin() if start and not there then start.there = true end; if not there and os.clock() - looked > 5 then looked = os.clock(); pcall(read) end; return thin end -- the host's choice; in the menu the page keeps reading
    function menu.ours() return ours end
    function menu.world(name)
        if not name:find("^MainMenu") then pcall(menu.cars.gone) end -- the list of cars belongs to the menu
        if not name:find("^MainMenu") then if ours and menu.session() then start = start or { place = ui.stage }; start.seen = true; went = went or {}; went[name:lower()] = os.time() end
        elseif start and (went or start.seen) then went = went or {}; local f = start.place and fact(select(2, split(start.place))); local l = f and f.level; if not l or went[l:lower()] then start.there = true end; for _, t in pairs(went) do if os.time() - t >= 20 then start.there = true end end; failed() end -- the level itself, or a long time in another world: that was the stage
        local was = there; there = name:find("^MainMenu") ~= nil; if there and not was and ours then come_back() elseif not there and not ours and ui.state == "host" then log("something else than our race: it is closed"); order("leave"); pcall(send) end; out = nil; if was and not there and ours and ui.state == "host" then order("go"); pcall(send) elseif there then for i = #orders, 1, -1 do if orders[i] == "go" then table.remove(orders, i) end end end; if there then ours = false end; page = nil; tiles = {}; pressed = nil; added = 0; trouble = nil; locked = {}; same = false; sent = ""; enter = false; escape = false; return there end
    menu.cars = require("cars")
    function menu.order(s) order(s); pcall(send) end -- from the race: the host removes a player (kick.lua)
    function menu.idle() if #orders > 0 then pcall(send) end end -- away from the menu: an order that found the last one still unread
    function menu.session() return ui.state == "host" or ui.state == "guest" end
    return menu
end
