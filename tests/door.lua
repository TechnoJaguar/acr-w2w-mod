-- Why the library didn't start, in words for the page: arg[1] the Scripts folder, arg[2] an empty folder.
package.path = arg[1] .. "/?.lua;" .. package.path; local D = require("door"); local bad = 0; local function is(good, what) print((good and "ok   " or "FAIL ") .. "door: " .. what); if not good then bad = bad + 1 end end
local net = arg[2] .. "/"; local function put(n, s) local f = assert(io.open(net .. n, "wb")); f:write(s); f:close() end; os.remove(net .. "W2WNet.dll"); put("W2WDoor.dll", "x")
is(D.reason(net):find("W2WNet.dll is missing", 1, true), "a file that is gone"); put("W2WNet.dll", "x"); is(D.reason(net, nil, "module not found"):find(".NET Framework", 1, true), "the first library can't be opened"); is(D.reason(net):find("no reason", 1, true), "no reason given")
is(D.reason(net, "System.IO.FileLoadException: Could not load 'W2WNet' (Exception from HRESULT: 0x80131515) ---> System.NotSupportedException: x\r\n   at y"):find("Unblock", 1, true), "the mark of a download")
is(D.reason(net, "System.Reflection.TargetInvocationException: a ---> System.UnauthorizedAccessException: Access to the path 'C:\\Users\\Ana\\link' is denied.\r\n"):find("write into", 1, true), "a folder that can't be written")
is(D.reason(net, "System.Reflection.TargetInvocationException: a ---> System.IO.IOException: The disk is full: C:\\Users\\Ana\\link\\out.bin\r\n   at z\r\n--- End") == "The disk is full: out.bin", "anything else in its own words, without folders"); is(#D.reason(net, ("é"):rep(200)) < 150 and utf8.len(D.reason(net, ("é"):rep(200))), "and not too long")
-- the whole way: the library isn't there, and the game's part goes on
local said = {}; D.open(arg[1] .. "/", function(s) said[#said + 1] = s end); is(D.why and said[1]:find("didn't start: " .. D.why, 1, true), "said in the log, and kept for the page")
os.remove(net .. "W2WNet.dll"); os.remove(net .. "W2WDoor.dll"); assert(bad == 0, bad .. " failed")
