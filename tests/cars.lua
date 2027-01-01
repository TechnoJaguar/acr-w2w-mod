-- Choosing cars together: what the list says, and how the chosen car is found in the game's garage.
package.path = arg[1] .. "/?.lua;" .. package.path; package.preload.UEHelpers = function() return {} end; local C = require("cars"); local bad = false
local function is(c, what) print((c and "ok   " or "FAIL ") .. "cars: " .. what); if not c then bad = true end end
is(C.name("LanciaDeltaS4Evo2GroupS/LanciaDeltaS4Evo2GroupS") ~= "" and C.name("AlpineA110") == "Alpine A110" and C.name("") == "" and C.name(nil) == "", "a car's name, from its long or its short one; none for none")
is(C.name("SomeModCar_Evo") == "Some Mod Car Evo", "a car nobody knows: the words of its name")
local players = { { name = "Ana", stage = "", me = false, id = "0" }, { name = "Bor", stage = "", me = true, id = "1" }, { name = "Cy", stage = "Weles1", me = false, id = "2" }, { name = "Dan", stage = "Weles1", me = false, id = "3" } }
local l, foot = C.lines(players, { ["0"] = "AlpineA110", ["3"] = "AudiQuattroGr4/AudiQuattroGr4" }, false)
is(#l == 4 and l[1].car == "Alpine A110" and l[1].known and l[2].car == "choosing" and not l[2].known and l[2].name == "Bor  (you)" and l[2].me, "who has chosen, who is still choosing, and which line is this player's")
is(l[3].car == "on the stage" and l[4].car == "Audi Quattro Gr.4" and foot:find("until the host starts"), "on the stage: the car they sit in, if it is known"); is(select(2, C.lines(players, {}, true)):find("has started"), "the host has started: said below")
is(C.choose({ "GetCarList", "GetSelectedCarId", "GetSelectedCarLiveryId", "GetSelectedCarVariantId", "GetSelectedTrackVariantId", "SelectCar" }) == "GetSelectedCarId", "of the garage's functions the one that tells the car")
is(C.choose({ "GetSelectedCarCategoryId", "GetSelectedVehicle", "SelectCar" }) == "GetSelectedVehicle" and C.choose({ "SelectCar", "GetSelectedTrackVariantId" }) == nil, "one that names it otherwise; none where there is none")
local logs = {}; local function log(s) logs[#logs + 1] = s end; local function fname(s) return { ToString = function() return s end } end
local g = { GetClass = function() return { ForEachFunction = function(_, f) for _, n in ipairs({ "SelectCar", "GetSelectedCarVariantId", "GetSelectedTrackVariantId" }) do f({ GetFName = function() return fname(n) end }) end end } end, GetSelectedCarVariantId = function() return fname("AlpineA110") end }
is(C.read(g, log, 100) == "AlpineA110" and #logs == 1 and logs[1]:find("GetSelectedCarVariantId") and logs[1]:find("SelectCar"), "the chosen car is found, and the log says how, once"); g.GetSelectedCarVariantId = function() return fname("AudiQuattroGr4") end; is(C.read(g, log, 101) == "AudiQuattroGr4" and #logs == 1, "another car: read the same way, nothing more in the log")
C.st = {}; logs = {}; local old = { GetClass = function() error("no such thing") end, GetSelectedCarId = function() return "FordEscortRS" end }; is(C.read(old, log, 100) == "FordEscortRS", "a game that doesn't list its functions: the likely names are tried")
C.st = {}; logs = {}; local none = { GetClass = function() return { ForEachFunction = function() end } end }; is(C.read(none, log, 100) == nil and #logs == 1 and logs[1]:find("could not be read"), "a garage that doesn't say: no car, and the log says so"); is(C.read(none, log, 103) == nil and #logs == 1, "it isn't asked again at once, nor said twice")
g.GetSelectedCarVariantId = function() return fname("None") end; C.st = {}; is(C.read(g, log, 100) == nil, "no car chosen yet: none"); is(C.read(nil, log, 100) == nil, "no garage: none")
local ten = {}; for i = 1, 10 do ten[i] = { name = "P" .. i, stage = "", me = i == 1, id = tostring(i) } end; is(#C.lines(ten, {}, false) == 10, "ten players, ten lines")
os.exit(bad and 1 or 0)
