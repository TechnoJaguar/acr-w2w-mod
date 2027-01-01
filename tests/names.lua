-- Finds names that are used before they exist (or are misspelt): Lua takes them for globals, and the mistake only shows in the game.
local dir = arg[1] or "game/ACR W2W/Scripts"; local known = {}
for n in ("math ipairs table string pcall pairs require tostring tonumber setmetatable getmetatable os io error type rawset rawget print package next debug select load assert unpack utf8 _G _ " ..
    "StaticFindObject FindAllOf FindFirstOf FName FText StaticConstructObject RegisterKeyBind LoadAsset Key RegisterHook LoopInGameThreadAfterFrames LoopAsync ExecuteInGameThreadAfterFrames ExecuteInGameThread"):gmatch("%S+") do known[n] = true end
local bad = 0
for _, f in ipairs({ "contact", "course", "damage", "dust", "finish", "kick", "lamps", "life", "main", "menu", "motion", "notes", "replay", "screen", "tags", "trail", "watch" }) do local p = io.popen('miktex-luac -l -p "' .. dir .. "/" .. f .. '.lua"'); local s = p:read("a"); p:close(); assert(#s > 100, f .. ": could not be read")
    for line, n in s:gmatch('%[(%d+)%]%s+[GS]ETTABUP[^\n]-_ENV "([%w_]+)"') do if not known[n] then bad = bad + 1; print("BAD  " .. f .. ".lua:" .. line .. "  " .. n) end end end
-- and of main.lua's own functions, own.x and contact.x and so on, each that is called has to be there
do local function read(f) local h = assert(io.open(dir .. "/" .. f .. ".lua", "rb")); local t = h:read("a"); h:close(); return t end; local src = read("main")
    for what, file in pairs({ own = "main", contact = "contact", course = "course", dust = "dust", life = "life", lamps = "lamps", loading = "loading", scars = "damage", tape = "replay", N = "notes", F = "finish", M = "motion" }) do local text, seen = read(file), {}
        for n in src:gmatch("%f[%w_]" .. what .. "%.([%a_][%w_]*)%(") do if not seen[n] then seen[n] = true; if not text:find("function [%w_]+%." .. n .. "%f[^%w_]") and not text:find("[%.,{ ]" .. n .. " *= *") then bad = bad + 1; print("BAD  main.lua calls " .. what .. "." .. n .. ", which isn't there") end end end end end
assert(bad == 0, bad .. " unknown names"); print("ok   names: all exist where they are used")
