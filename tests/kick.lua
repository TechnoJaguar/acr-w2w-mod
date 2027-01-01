-- Removing a player from the pause menu: the key twice, in time, and for the player it was pressed for.
package.path = arg[1] .. "/?.lua;" .. package.path; local K = require("kick"); local bad = false
local function is(c, what) print((c and "ok   " or "FAIL ") .. "remove: " .. what); if not c then bad = true end end
local cars = { { id = 3, name = "Cy" }, { id = 1, name = "Bor" } }; local st = {}
local l, out = K.think(st, cars, nil, 10); is(#l == 2 and l[1].key == "F5" and l[1].name == "Bor" and l[2].name == "Cy" and not out and not l[1].sure, "the players in the order of their numbers, a key for each")
l, out = K.think(st, cars, 2, 11); is(not out and l[2].sure and not l[1].sure, "one press only asks"); l, out = K.think(st, cars, 1, 12); is(not out and l[1].sure and not l[2].sure, "another key is another question")
l, out = K.think(st, cars, 1, 13); is(out == 1 and not l[1].sure, "the same key again removes that player"); l, out = K.think(st, cars, nil, 14); is(not out, "and only once")
K.think(st, cars, 2, 20); l, out = K.think(st, cars, 2, 24.5); is(not out and l[2].sure, "too late: it asks again"); l, out = K.think(st, cars, nil, 29); is(not l[2].sure, "and forgets the question")
K.think(st, cars, 2, 30); l, out = K.think(st, { cars[2] }, 1, 31); is(not out and l[1].name == "Bor", "the player has left meanwhile: the key isn't taken for the next one"); l, out = K.think(st, cars, 4, 32); is(not out, "a key without a player does nothing")
l, out = K.think({}, {}, 1, 1); is(#l == 0 and not out, "nobody there")
local many = {}; for i = 1, 11 do many[i] = { id = i, name = "P" .. i } end; l = K.think({}, many, nil, 1); is(#l == #K.KEYS, "never more lines than keys"); many[10] = nil; many[11] = nil; l = K.think({}, many, nil, 1); local once = {}; for _, x in ipairs(l) do assert(not once[x.key], "a key twice"); once[x.key] = true end; is(#l == 9 and l[9].name == "P9", "nine others: each has a key of their own"); local st9 = {}; K.think(st9, many, 9, 1); l, out = K.think(st9, many, 9, 2); is(out == 9, "the ninth can be removed")
os.exit(bad and 1 or 0)
