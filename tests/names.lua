-- Finds names that are used before they exist (or are misspelt): Lua takes them for globals, and the mistake only shows in the game.
local dir = arg[1] or "game/ACR W2W/Scripts"; local known = {}
for n in ("math ipairs table string pcall pairs require tostring tonumber setmetatable getmetatable os io error type rawset rawget print package next debug select load assert unpack utf8 _G _ " ..
    "StaticFindObject FindAllOf FindFirstOf FName FText StaticConstructObject RegisterKeyBind LoadAsset Key RegisterHook LoopInGameThreadAfterFrames LoopAsync ExecuteInGameThreadAfterFrames ExecuteInGameThread"):gmatch("%S+") do known[n] = true end
local bad = 0
for _, f in ipairs({ "contact", "course", "damage", "dust", "finish", "kick", "life", "main", "menu", "motion", "notes", "replay", "screen", "tags" }) do local p = io.popen('miktex-luac -l -p "' .. dir .. "/" .. f .. '.lua"'); local s = p:read("a"); p:close(); assert(#s > 100, f .. ": could not be read")
    for line, n in s:gmatch('%[(%d+)%]%s+[GS]ETTABUP[^\n]-_ENV "([%w_]+)"') do if not known[n] then bad = bad + 1; print("BAD  " .. f .. ".lua:" .. line .. "  " .. n) end end end
assert(bad == 0, bad .. " unknown names"); print("ok   names: all exist where they are used")
