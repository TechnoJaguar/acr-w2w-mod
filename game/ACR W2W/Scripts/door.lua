-- Starts the library in the net folder, and finds out in plain words why, when it doesn't start: the page in the menu says so, and the mod loader's log.
local D = {}
local function there(f) local h = io.open(f, "rb"); if h then h:close() end; return h ~= nil end
local function say(name) return "The file net\\" .. name .. " is missing. An antivirus program may have taken it away. Let it keep the mod's folder" end
-- told: what .NET said, from net\why.txt; e: what the mod loader said about W2WDoor.dll
function D.reason(net, told, e)
    for _, n in ipairs({ "W2WDoor.dll", "W2WNet.dll" }) do if not there(net .. n) then return say(n) end end
    if e then return "Windows can't open net\\W2WDoor.dll. Is .NET Framework 4.8 there, and does an antivirus program block it?" end
    if not told or told == "" then return "Windows gave no reason. An antivirus program may block net\\W2WNet.dll, or the mod's folder can't be written" end
    if told:find("0x80131515", 1, true) or told:find("NotSupportedException", 1, true) then return "Windows blocks the mod's files, because they were downloaded. Right-click the zip, Properties, Unblock" end
    if told:find("UnauthorizedAccessException", 1, true) then return "Windows doesn't let the game write into the mod's folder" end
    local s = told:gsub("\r", ""):gsub("^.* %-%-%-> ", ""):match("^[^\n]*"):gsub("[A-Za-z]:[\\/][^\n\"']*[\\/]", ""):gsub("^[%w%.]+Exception: ", ""); return #s > 140 and s:sub(1, 140):gsub("[\xC0-\xFF]?[\x80-\xBF]*$", "") .. "..." or s
end
function D.open(here, log)
    local net = here .. "../net/"; os.remove(net .. "why.txt"); local door, e = package.loadlib((net .. "W2WDoor.dll"):gsub("/", "\\"), "start")
    if not door or door(true) then
        local f = io.open(net .. "why.txt", "rb"); local told = f and f:read("a"); if f then f:close() end; D.why = D.reason(net, told, not door and tostring(e)); log("the network part didn't start: " .. D.why); if not door then log(tostring(e)) end; if told then log(told) end
    elseif not there(here .. "../w2w.log") then log("w2w.log can't be written in the mod's folder; it is in the link folder instead, if that works") end
end
return D
