-- The very lines of main.lua that decide whether this is a race of ours: in the pause menu the game takes some of its parts away for a while, and the others must stay in sight.
local f = assert(io.open(arg[1] .. "/main.lua", "rb")); local src = f:read("a"):gsub("\r\n", "\n"); f:close(); local part = assert(src:match("\n(local WATCH, turn, found = .-\nend)\nlocal function step"), "the part of main.lua about the race isn't where it was")
local bad = 0; local function is(good, what) print((good and "ok   " or "FAIL ") .. "pause: " .. what); if not good then bad = bad + 1 end end
local function thing(name) return { IsValid = function() return true end, GetFName = function() return { ToString = function() return name end } end, GetClass = function() return { GetFullName = function() return "X /Game/Data/Vehicles/A/BC_B.BC_B_C" end } end, IsInProgress = function() return false end, RacePenaltyPolicies = {}, GetAddress = function() return 7 end, K2_GetActorLocation = function() return { X = 0, Y = 0, Z = 0 } end } end
function ok(o) return o and o:IsValid() or false end; function try(_, g) return pcall(g) end; function log(s) said[#said + 1] = s end; function live(k) return there[k] and thing(k) or nil end; function FindAllOf() return {} end; function build_hud() return {} end; function other_laps() end; function at_home() return false end; function free_road() end
function start()
    said = {}; there = { BC_RaceEventFreePractice_C = true, FSM_PlayerDrivingClient_C = true }; paused = false; replay = false; left = nil; world = "Stage"; active = false; own = {}; app = { on = true, phase = 2 }; in_at = 0; race = 1; road = {}; for i = 1, 100 do road[i] = 0 end; quiet = 0; stage = "S"; others = {}; pc = { Pawn = thing("Pawn") }
    G = { IsGamePaused = function() return paused end }; K = { IsStandalone = function() return true end }; tape = { playing = function() return replay end, clear = function() end }; menu = { ours = function() return true end, world = function() return false end }; course = { put = function() end }; function leave(keep) active = false; left = own.why; kept = keep end
    look = assert(load(part .. "\nreturn look"))(); now = 0
end
function run(n) for _ = 1, n do now = now + 0.25; in_at = now; look(thing("Stage"), now) end end
start(); run(8); is(active, "a race is seen as ours")
there.FSM_PlayerDrivingClient_C = nil; paused = true; run(40); is(active and not left, "paused, and the game's driving part is gone for 10 s: nothing is put away"); is(#said > 0 and said[#said]:find("FSM_PlayerDrivingClient_C", 1, true), "the log says what was missing")
paused = false; there.FSM_PlayerDrivingClient_C = true; run(10); is(active and not left, "and after it the race just goes on")
start(); run(8); paused = true; pc.Pawn = nil; run(20); is(active and not left, "paused without a car of yours: the same")
paused = false; run(1); is(not active and left == "no car of yours" and kept, "not paused, no car: a restart, the others wait unseen")
start(); run(8); there.FSM_PlayerDrivingClient_C = nil; run(12); is(not active and left == "no FSM_PlayerDrivingClient_C", "not paused: put away as before, and the log says why")
start(); run(8); paused = true; replay = true; there.FSM_PlayerDrivingClient_C = nil; run(12); is(not active, "a replay from the pause menu: the race's cars make way")
start(); run(8); paused = true; app.on = false; run(1); is(not active and left == "the race is not on", "the race is closed while you are paused: over")
start(); run(8); paused = true; world = "Other"; run(1); is(left ~= nil, "another place: over")
assert(bad == 0, bad .. " failed")
