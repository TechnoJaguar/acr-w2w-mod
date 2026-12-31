// The service on this PC (wrangler's own local mode), with a stand-in for Cloudflare's relay logins.
import { test, before, after } from "node:test"; import assert from "node:assert/strict"; import http from "node:http"; import crypto from "node:crypto"; import fs from "node:fs"; import os from "node:os"; import path from "node:path"; import { unstable_startWorker } from "wrangler";
let worker, base, turn, asked = 0, team; const keys = crypto.generateKeyPairSync("rsa", { modulusLength: 2048 }), other = crypto.generateKeyPairSync("rsa", { modulusLength: 2048 }), AUD = "a".repeat(64);
const post = (p, b = "", key = "", ip = "") => fetch(base + p, { method: "POST", body: b, headers: { ...(key && { key }), ...(ip && { "cf-connecting-ip": ip }) } });
const field = (t, n) => t.split("\n").find(l => l.startsWith(n + "|"))?.slice(n.length + 1);
async function open() { const t = await (await post("/v1/rooms")).text(); return { code: field(t, "room"), key: field(t, "key"), heir: field(t, "heir") }; }
async function join(code) { const r = await post(`/v1/rooms/${code}/join`); const t = await r.text(); return { status: r.status, id: field(t, "peer"), key: field(t, "key"), t }; }
before(async () => {
  turn = http.createServer((q, r) => { if (q.url === "/cdn-cgi/access/certs") { r.writeHead(200, { "content-type": "application/json" }); return r.end(JSON.stringify({ keys: [{ ...keys.publicKey.export({ format: "jwk" }), kid: "k1", alg: "RS256", use: "sig" }] })); } asked++; q.resume(); r.writeHead(201, { "content-type": "application/json" }); r.end(JSON.stringify({ iceServers: [{ urls: ["stun:s.example:3478", "stun:s.example:443"] }, { urls: ["turn:t.example:3478?transport=udp", "turn:t.example:3478?transport=tcp", "turns:t.example:5349?transport=tcp", "turn:t.example:443?transport=udp"], username: "u|1", credential: "p" }] })); });
  await new Promise(d => turn.listen(0, "127.0.0.1", d));
  team = `http://127.0.0.1:${turn.address().port}`; const c = JSON.parse(fs.readFileSync("wrangler.jsonc", "utf8").replace(/^\s*\/\/.*$/gm, "")); delete c.routes; c.vars = { ACCESS_TEAM: team, ACCESS_AUD: AUD, TURN_API: `http://127.0.0.1:${turn.address().port}`, TURN_KEY_ID: "k", TURN_KEY_API_TOKEN: "t", TURN_OFF: "", RELAY_DAY: "500", RELAY_DAY_EACH: "38", AWAY_MS: "1500", KEEP_MS: "6000", SHUT_MS: "2500", FEED_SECONDS: "0", PROBE_MS: "700", QUIET_MS: "900" }; for (const r of c.ratelimits) r.simple.limit = r.name === "CALLS" ? 300 : 60;
  fs.writeFileSync("wrangler.test.json", JSON.stringify(c)); worker = await unstable_startWorker({ config: "wrangler.test.json", dev: { server: { port: 0 }, persist: fs.mkdtempSync(path.join(os.tmpdir(), "w2w-")), watch: false } }); base = (await worker.url).origin;
});
after(async () => { await worker?.dispose(); turn.close(); fs.rmSync("wrangler.test.json", { force: true }); });

test("a guest and the host reach each other, and only each other", async () => {
  const r = await open(), g = await join(r.code), h = await join(r.code); assert.match(r.code, /^[A-HJKMNP-Z2-9]{8}$/); assert.equal(g.id, "1");
  assert.match(g.t, /^ice\|s\.example\|3478$/m); assert.match(g.t, /^ice\|t\.example\|3478\|u%7C1\|p$/m); assert.match(g.t, /^ice\|t\.example\|443\|/m); assert.doesNotMatch(g.t, /5349/);
  let t = await (await post(`/v1/rooms/${r.code}/poll?after=0`, "", r.key)).text(); assert.match(t, /^m\|1\|1\|join\|ice%7Cs\.example/); assert.equal(t.trim().split("\n").length, 2);
  assert.equal((await post(`/v1/rooms/${r.code}/send`, "0|desc|a%0Ab\n0|cand|c", g.key)).status, 200); assert.equal((await post(`/v1/rooms/${r.code}/send`, `${h.id}|desc|x`, g.key)).status, 403);
  t = await (await post(`/v1/rooms/${r.code}/poll?after=2`, "", r.key)).text(); assert.equal(t, "m|3|1|desc|a%0Ab\nm|4|1|cand|c\n");
  const waits = post(`/v1/rooms/${r.code}/poll?after=0`, "", g.key).then(x => x.text()); setTimeout(() => post(`/v1/rooms/${r.code}/send`, "1|desc|hi", r.key), 200); assert.match(await waits, /\|0\|desc\|hi\n$/);
});
test("wrong codes and keys get nothing, and no relay login is made for them", async () => {
  const was = asked; assert.equal((await join("ABCDEFGH")).status, 404); assert.equal((await join("../../x")).status, 404); assert.equal(asked, was); for (const what of ["poll", "send", "status", "close"]) assert.equal((await post(`/v1/rooms/ABCDEFGH/${what}`, "", "0".repeat(32))).status, 403 + (what === "poll"), what);
  const r = await open(), g = await join(r.code); for (const what of ["poll", "send", "status", "close"]) assert.equal((await post(`/v1/rooms/${r.code}/${what}`, "0|x|y", "nope")).status, 403, what);
  assert.equal((await post(`/v1/rooms/${r.code}/close`, "", g.key)).status, 403); assert.equal((await post(`/v1/rooms/${r.code}/status`, "racing|x|1|1|4", g.key)).status, 403);
});
test("bad and large messages are refused", async () => {
  const r = await open(), g = await join(r.code), send = b => post(`/v1/rooms/${r.code}/send`, b, g.key).then(x => x.status);
  assert.equal(await send("0|join|x"), 413); assert.equal(await send("0|desc|a b"), 413); assert.equal(await send("0|desc|" + "a".repeat(7000)), 413); assert.equal(await send("x".repeat(30000)), 413);
  let s = 200; for (let i = 0; i < 5 && s === 200; i++) s = await send(Array(40).fill("0|cand|c").join("\n")); assert.equal(s, 429);
});
const races = async () => (await (await fetch(base + "/v1/races")).text()).split("\n").filter(l => l.startsWith("race|")).map(l => { const [, code, phase, stage, laps, players, max, wire, name] = l.split("|"); return { code, phase, stage: decodeURIComponent(stage), laps: +laps, players: +players, max: +max, wire: +wire, name: decodeURIComponent(name) }; });
const find = async stage => (await races()).find(m => m.stage === stage);
test("the public list: only who asks for it, and only what can be joined", async () => {
  const quiet = await open(), r = await open(), st = b => post(`/v1/rooms/${r.code}/status`, b, r.key).then(x => x.status); await join(r.code); assert.equal((await races()).length, 0);
  assert.equal(await st("lobby|Alsace%20%3Cb%3E|3|1|4|1|9|0.9.3||0.0.0"), 200); assert.deepEqual(await races(), [{ code: r.code, phase: "lobby", stage: "Alsace b", laps: 3, players: 1, max: 4, wire: 9, name: "" }]);
  await st("racing|Alsace|3|4|4|1|9|0.9.3||"); assert.equal((await races()).length, 0, "full"); await st("racing|Alsace|3|3|4|1|9|0.9.3||"); assert.equal((await races())[0].phase, "racing"); await st("racing|Alsace|3|3|4|0|9|0.9.3||"); assert.equal((await races()).length, 0, "private");
  await st("racing|Alsace|3|3|4|1|9|0.9.3||"); const all = await (await fetch(base + "/v1/races")).text(); assert.ok(!all.includes(quiet.code) && !all.includes(r.key) && all.endsWith("end\n")); assert.equal(await st("party|x|1|1|4"), 413);
  const w = post(`/v1/rooms/${r.code}/poll?after=99`, "", r.key); await new Promise(d => setTimeout(d, 200)); assert.equal((await post(`/v1/rooms/${r.code}/close`, "", r.key)).status, 200); assert.equal((await w).status, 404); assert.equal((await races()).length, 0); assert.equal((await join(r.code)).status, 404);
});
test("the host's name: only with a public race, only as plain text, and never the old host's", async () => {
  const r = await open(), says = (b, key = r.key) => post(`/v1/rooms/${r.code}/status`, b, key).then(x => x.status), mine = async () => (await races()).find(x => x.code === r.code), admin = async () => (await state()).sessions.find(x => x.stage === "Named"); const st = (open, name) => `lobby|Named|0|1|4|${open}|10|0.10.0-rc.4||0.0.0|${encodeURIComponent(name)}`;
  assert.equal(await says(st(1, "Zoë K-1")), 200); assert.equal((await mine()).name, "Zoë K-1"); let a = await admin(); assert.equal(a.name, "Zoë K-1"); assert.equal(a.version, "0.10.0-rc.4");
  await says(st(1, "<b>\u202eA|b\n www.evil.example/x " + "é".repeat(200))); let n = (await mine()).name; assert.match(n, /^bAb www evil example x$|^bAb www evil example ?x? ?é*$/); assert.ok([...n].length <= 23); await says(st(1, "J. Smith")); assert.equal((await mine()).name, "J Smith");
  assert.equal(await says("lobby|Named|0|1|4|1|10|0.10.0-rc.4||0.0.0|%zz"), 413); await says(st(0, "Zoë")); assert.equal(await mine(), undefined); assert.equal((await admin()).name, "", "private: not kept, even when it is sent"); await says(st(1, "Zoë")); await says("off"); assert.equal((await admin()).name, "");
  await says(st(1, "Zoë")); assert.equal((await post(`/v1/rooms/${r.code}/handover`, "", r.key)).status, 200); const t = await (await post(`/v1/rooms/${r.code}/take`, "", r.heir)).text(), key = field(t, "key"); assert.equal((await mine()).name, "", "after a takeover"); assert.equal(await says("lobby|Named|0|1|4|1|10|0.9.3||0.0.0", key), 200, "RC3 sends no name"); assert.equal((await mine()).name, "");
});
test("one address can't try codes for ever", async () => { let last; for (let i = 0; i < 70 && last !== 429; i++) last = (await post("/v1/rooms/ABCDEFGH/join", "", "", "9.9.9.9")).status; assert.equal(last, 429); });
const pause = ms => new Promise(d => setTimeout(d, ms));
test("a host that was away for a while gets its room back, with the same code", async () => {
  const r = await open(); await pause(1700); assert.equal((await join(r.code)).status, 503); post(`/v1/rooms/${r.code}/poll?after=0`, "", r.key).catch(() => {}); await pause(100); assert.equal((await join(r.code)).status, 200);
  const s = await open(); await pause(6300); assert.equal((await post(`/v1/rooms/${s.code}/poll`, "", s.key)).status, 404); assert.equal((await join(s.code)).status, 404);
});
test("one guest can't fill the host's box for the others", async () => {
  const r = await open(), bad = await join(r.code), good = await join(r.code); assert.equal((await post(`/v1/rooms/${r.code}/send`, Array(120).fill("0|cand|x").join("\n"), bad.key)).status, 429);
  assert.equal((await post(`/v1/rooms/${r.code}/send`, "0|desc|mine", good.key)).status, 200); assert.equal((await join(r.code)).status, 200); assert.equal((await post(`/v1/rooms/${r.code}/send`, "77|desc|x", r.key)).status, 200, "who has left holds nobody up");
});
test("a whole IPv6 /64 counts as one address, and relay logins run out before the money does", async () => {
  const from = i => `2001:db8:1:2:${i.toString(16)}::1`; let last = 200, n = 0; for (; n < 70 && last === 200; n++) last = (await post("/v1/rooms", "", "", from(n + 1))).status; assert.equal(last, 429); assert.equal((await post("/v1/rooms", "", "", "2001:db8:1:3::1")).status, 200);
  const relay = async (k, n) => { let got = 0, plain = 0, r; for (let i = 0; i < n; i++) { if (i % 8 === 0) r = await open(); const x = await post(`/v1/rooms/${r.code}/join`, "", "", `2001:db8:${k}:9::${i}`); assert.equal(x.status, 200); /u%7C1/.test(await x.text()) ? got++ : plain++; } return [got, plain]; };
  assert.deepEqual(await relay(0, 42), [38, 4]); assert.deepEqual(await relay(1, 8), [8, 0]); // the rest still join, without the relay
});
test("the public list takes no web addresses and four races from one place at most", async () => {
  const rooms = []; for (let i = 0; i < 6; i++) { const t = await (await post("/v1/rooms", "", "", "7.7.7.7")).text(); rooms.push({ code: field(t, "room"), key: field(t, "key") }); }
  for (const r of rooms) assert.equal((await post(`/v1/rooms/${r.code}/status`, "racing|" + encodeURIComponent("\u202eRing-1.2 www.evil.example/x: é"), r.key)).status, 413);
  for (const r of rooms) assert.equal((await post(`/v1/rooms/${r.code}/status`, "racing|" + encodeURIComponent("\u202eRing-1.2 www.evil.example/x: é") + "|1|1|4|1", r.key)).status, 200);
  const m = (await races()).filter(x => x.stage.includes("Ring")); assert.equal(m.length, 4); assert.equal(m[0].stage, "Ring-1.2 www evil example x: é"); assert.ok(!JSON.stringify(m).includes("7.7.7.7"));
});
test("a race is public only while the host wants it and is heard", async () => {
  const r = await open(), seen = async more => { assert.equal((await post(`/v1/rooms/${r.code}/status`, "lobby|Open house|1|1|4" + more, r.key)).status, 200); return find("Open house"); };
  assert.equal(await seen(""), undefined); assert.equal(await seen("|0"), undefined); assert.equal((await seen("|1")).code, r.code); assert.equal(await seen("|0"), undefined); await seen("|1"); assert.equal((await post(`/v1/rooms/${r.code}/status`, "off", r.key)).status, 200); assert.equal(await find("Open house"), undefined);
  assert.ok(await seen("|1")); await pause(1700); assert.equal(await find("Open house"), undefined, "a host that went quiet");
});
test("one address can't take every seat", async () => {
  const r = await open(); let ok = 0; for (let i = 0; i < 12; i++) if ((await post(`/v1/rooms/${r.code}/join`, "", "", "5.5.5.5")).status === 200) ok++; assert.equal(ok, 8); assert.equal((await post(`/v1/rooms/${r.code}/join`, "", "", "8.8.4.4")).status, 200);
});
test("a web page can't open or join a race, and a message is passed on whole or not at all", async () => {
  const r = await open(), was = asked; for (const h of [{ origin: "https://evil.example" }, { "sec-fetch-site": "cross-site" }]) { assert.equal((await fetch(base + "/v1/rooms", { method: "POST", headers: h })).status, 403); assert.equal((await fetch(base + `/v1/rooms/${r.code}/join`, { method: "POST", headers: h })).status, 403); } assert.equal(asked, was);
  const g = await join(r.code); await post(`/v1/rooms/${r.code}/poll?after=0`, "", r.key); assert.equal((await post(`/v1/rooms/${r.code}/send`, "0|desc|good\n0|desc|a b", g.key)).status, 413); assert.equal((await post(`/v1/rooms/${r.code}/send`, "0|cand|only", g.key)).status, 200);
  const t = await (await post(`/v1/rooms/${r.code}/poll?after=1`, "", r.key)).text(); assert.match(t, /^m\|2\|1\|cand\|only\n$/);
});

test("a guest with a public code, or a stranger, can't close a race, change what is said of it, or speak as its host", async () => {
  const r = await open(), g = await join(r.code), h = await join(r.code), st = (b, k = r.key) => post(`/v1/rooms/${r.code}/status`, b, k), mine = () => find("Mine");
  assert.equal((await st("lobby|Mine|3|3|4|1")).status, 200); const id = "0123456789ab";
  for (const key of [g.key, h.key, id, id.repeat(3).slice(0, 32), r.code, "0".repeat(32), "f".repeat(32), r.key.toUpperCase() + "0", ""]) {
    for (const [what, b] of [["close", ""], ["status", "off"], ["status", "results|Closed|1|1|4"], ["status", "lobby|Mine|3|3|4|0"]]) assert.equal((await post(`/v1/rooms/${r.code}/${what}`, b, key)).status, 403, what);
  }
  for (const b of [`${h.id}|desc|evil`, `0|desc|ok\n${h.id}|desc|evil`, "0|join|x"]) assert.notEqual((await post(`/v1/rooms/${r.code}/send`, b, g.key)).status, 200, b);
  assert.equal((await post(`/v1/rooms/${r.code}/send`, `0|desc|0%7Cclose`, g.key)).status, 200); const t = await (await post(`/v1/rooms/${r.code}/poll?after=0`, "", r.key)).text(); assert.ok(t.trim().split("\n").every(l => l.split("|")[2] !== "0"), "nothing reaches the host in the host's name"); assert.ok(!t.includes("evil"));
  await post(`/v1/rooms/${r.code}/send`, `${h.id}|desc|real`, r.key); assert.match(await (await post(`/v1/rooms/${r.code}/poll?after=0`, "", h.key)).text(), /^m\|\d+\|0\|desc\|real\n$/);
  const other = await open(); assert.equal((await post(`/v1/rooms/${r.code}/close`, "", other.key)).status, 403, "the host of another race"); assert.equal((await mine()).code, r.code); assert.equal((await post(`/v1/rooms/${r.code}/close`, "", r.key)).status, 200); assert.equal(await mine(), undefined);
});
test("a guest takes over a race whose host is gone, and not one whose host is there", async () => {
  const r = await open(), g = await join(r.code), take = word => post(`/v1/rooms/${r.code}/take`, "", word); assert.match(r.heir, /^[0-9a-f]{32}$/);
  await post(`/v1/rooms/${r.code}/status`, "racing|Alsace|3|2|4|1", r.key); await post(`/v1/rooms/${r.code}/poll?after=0`, "", r.key);
  assert.equal((await take("0".repeat(32))).status, 403); assert.equal((await take(g.key)).status, 403);
  let stop = false; const host = (async () => { let after = 1; while (!stop) { const t = await (await post(`/v1/rooms/${r.code}/poll?after=${after}`, "", r.key)).text(); for (const l of t.split("\n")) if (l.startsWith("m|")) after = Math.max(after, +l.split("|")[1]); } })(); // a host that lives asks again at once
  await new Promise(d => setTimeout(d, 200)); let t0 = Date.now(); assert.equal((await take(r.heir)).status, 409); assert.ok(Date.now() - t0 < 500, "heard a moment ago: no need to wake it"); await new Promise(d => setTimeout(d, 1000)); t0 = Date.now(); assert.equal((await take(r.heir)).status, 409); assert.ok(Date.now() - t0 >= 600, "silent for long, woken, and it asked again"); stop = true; await post(`/v1/rooms/${r.code}/send`, "0|x|y", g.key); await host;
  const late = await join(r.code); assert.equal(late.status, 200); assert.equal((await take(r.heir)).status, 409); await new Promise(d => setTimeout(d, 950)); // who joins while there is no host waits for the next one
  const t = await take(r.heir), now = await t.text(); assert.equal(t.status, 200); const key = field(now, "key"), heir = field(now, "heir"); assert.match(key, /^[0-9a-f]{32}$/); assert.notEqual(heir, r.heir); assert.equal(field(now, "listed"), "2");
  assert.equal((await post(`/v1/rooms/${r.code}/poll?after=0`, "", r.key)).status, 403); assert.equal((await take(r.heir)).status, 403);
  const box = await (await post(`/v1/rooms/${r.code}/poll?after=1`, "", key)).text(); assert.match(box, new RegExp(`^m\\|\\d+\\|${late.id}\\|join\\|`, "m")); assert.equal((await post(`/v1/rooms/${r.code}/send`, `${late.id}|desc|hi`, key)).status, 200);
  assert.equal((await post(`/v1/rooms/${r.code}/handover`, "", r.key)).status, 403); assert.equal((await post(`/v1/rooms/${r.code}/handover`, "", key)).status, 200); assert.equal((await post(`/v1/rooms/${r.code}/poll?after=0`, "", key)).status, 403);
  const again = await take(heir); assert.equal(again.status, 200); assert.equal((await post(`/v1/rooms/${r.code}/close`, "", field(await again.text(), "key"))).status, 200);
});

// ---- the admin
const b64 = x => Buffer.from(typeof x === "string" ? x : JSON.stringify(x)).toString("base64url");
function token(more = {}, key = keys.privateKey, head = {}) { const t = b64({ alg: "RS256", kid: "k1", ...head }) + "." + b64({ iss: team, aud: [AUD], exp: Date.now() / 1000 + 60, nbf: Date.now() / 1000 - 5, email: "admin@example.com", ...more }); return t + "." + crypto.sign("RSA-SHA256", Buffer.from(t), key).toString("base64url"); }
const state = async () => (await fetch(base + "/admin/api/state", { headers: { "cf-access-jwt-assertion": token() } })).json();
const act = (what, o, more = {}) => fetch(base + "/admin/api/" + what, { method: "POST", body: JSON.stringify(o), headers: { "cf-access-jwt-assertion": token(), origin: base, "content-type": "application/json", ...more } });
const as = (p, pc, steam, ip = "", key = "") => fetch(base + p, { method: "POST", headers: { ...(pc && { pc }), ...(steam && { steam }), ...(ip && { "cf-connecting-ip": ip }), ...(key && { key }) } });
test("the admin's page and its data are only there for who has signed in", async () => {
  for (const p of ["/admin", "/admin/", "/admin/index.html", "/admin/app.js", "/admin/api/state"]) {
    const no = async (h, why) => { const r = await fetch(base + p, { headers: h, redirect: "manual" }); assert.equal(r.status, 404, p + ": " + why); assert.equal(await r.text(), "not here\n"); }, j = t => ({ "cf-access-jwt-assertion": t });
    await no({}, "nobody"); await no(j("x.y.z"), "nonsense"); await no(j(token({}, other.privateKey)), "another key"); await no(j(token({ aud: ["b".repeat(64)] })), "another application"); await no(j(token({ iss: "https://else.cloudflareaccess.com" })), "another team"); await no(j(token({ exp: Date.now() / 1000 - 5 })), "too old"); await no(j(token({ email: undefined })), "a service without an address");
    await no(j(b64({ alg: "none", kid: "k1" }) + "." + token().split(".")[1] + "."), "no signature"); await no(j(token({}, keys.privateKey, { alg: "HS256" })), "another way to sign"); await no({ cookie: "CF_Authorization=" + token() }, "only the cookie");
    const r = await fetch(base + p, { headers: j(token()), redirect: "manual" }); assert.equal(r.status, p === "/admin" ? 302 : 200, p); assert.equal(r.headers.get("cache-control"), "no-store"); assert.match(r.headers.get("content-security-policy"), /frame-ancestors 'none'/); await r.arrayBuffer();
  }
  for (const h of [{ origin: "https://evil.example" }, { origin: "" }, { "content-type": "text/plain" }]) assert.equal((await act("unban", { id: "x" }, h)).status, 403); assert.equal((await fetch(base + "/", { headers: { "cf-access-jwt-assertion": token() } })).status, 404); assert.equal((await fetch(base + "/index.html")).status, 404);
});
test("the admin sees every race, without codes, keys and addresses, and closes one", async () => {
  const pc = "1".repeat(32), r = await (async () => { const t = await (await as("/v1/rooms", pc, "76561197960265729", "12.34.56.78")).text(); return { code: field(t, "room"), key: field(t, "key"), heir: field(t, "heir") }; })(), g = await (await as(`/v1/rooms/${r.code}/join`, "2".repeat(32), "nonsense", "98.76.54.32")).text();
  await post(`/v1/rooms/${r.code}/status`, "racing|Hidden one|3|2|4|0|9|0.9.3|1|1.0.2", r.key); let s = await state(), x = s.sessions.find(x => x.stage === "Hidden one"); assert.equal(x.open, false); assert.equal(x.host.steam, "76561197960265729"); assert.match(x.host.pc, /^[A-HJKMNP-Z2-9]{10}$/); assert.equal(x.guests[0].steam, null); assert.equal(x.guests[0].here, true); assert.equal(x.version, "0.9.3"); assert.deepEqual(x.ways, [1, 0, 2]); assert.ok(x.started);
  const all = JSON.stringify(s); for (const no of [r.code, r.key, r.heir, field(g, "key"), pc, "2".repeat(32), "12.34.56.78", "98.76.54.32"]) assert.ok(!all.includes(no), no); const d = Object.values(s.days).at(-1); assert.ok(d.races > 0 && d.joins > 0 && d["line direct"] >= 1 && d["line none"] >= 2);
  const w = post(`/v1/rooms/${r.code}/poll?after=99`, "", r.key); await pause(200); assert.equal((await act("close", { id: x.id })).status, 200); const told = await w; assert.equal(told.status, 410); assert.match(await told.text(), /closed by the admin/);
  for (const what of ["poll?after=0", "status", "close"]) assert.equal((await post(`/v1/rooms/${r.code}/${what}`, "lobby|x|1|1|4|1", r.key)).status, 410, what); assert.equal((await join(r.code)).status, 404); assert.equal((await post(`/v1/rooms/${r.code}/take`, "", r.heir)).status, 404, "and nobody takes it over"); s = await state(); assert.ok(!s.sessions.some(y => y.id === x.id)); assert.equal(s.log[0].what, "closed"); assert.equal(s.log[0].by, "admin@example.com");
  assert.equal((await act("close", { id: x.id })).status, 404); await pause(3000); assert.equal((await post(`/v1/rooms/${r.code}/poll?after=0`, "", r.key)).status, 404, "after a while nothing is left of it");
});
test("who is banned can't host, join or take over, by either ID, until the ban is lifted", async () => {
  const bad = "3".repeat(32), steam = "76561197960265999", r = await open(), sees = async () => (await state()).sessions.find(x => x.stage === "Banning"); await as(`/v1/rooms/${r.code}/join`, bad, steam); await post(`/v1/rooms/${r.code}/status`, "racing|Banning|0|2|4|1|9|0.9.3|1|1.0.0", r.key);
  await post(`/v1/rooms/${r.code}/poll?after=0`, "", r.key); const w = post(`/v1/rooms/${r.code}/poll?after=1`, "", r.key); await pause(200); const x = await sees(); assert.equal((await act("ban", { race: x.id, n: 1, note: "rams <b>\n everybody" })).status, 200); assert.match(await (await w).text(), /^m\|\d+\|0\|out\|1\n$/, "the host lets go of the guest"); assert.equal((await sees()).guests.length, 0);
  for (const [a, b] of [[bad, steam], [bad, ""], ["", steam], ["4".repeat(32), steam], [bad, "76561197960265111"]]) { const t = await as(`/v1/rooms/${r.code}/join`, a, b); assert.equal(t.status, 403); assert.match(await t.text(), /banned/); assert.equal((await as("/v1/rooms", a, b, "44.4.4.4")).status, 403); } assert.equal((await as(`/v1/rooms/${r.code}/take`, bad, steam, "", r.heir)).status, 403);
  assert.equal((await as(`/v1/rooms/${r.code}/join`, "4".repeat(32), "76561197960265111")).status, 200); assert.equal((await join(r.code)).status, 200, "a mod from before RC3 says nothing about itself");
  let s = await state(); assert.equal(s.bans.length, 1); assert.equal(s.bans[0].note, "rams <b>  everybody"); assert.equal((await act("unban", { id: s.bans[0].id })).status, 200); assert.equal((await as(`/v1/rooms/${r.code}/join`, bad, steam)).status, 200); assert.equal((await state()).bans.length, 0);
  assert.equal((await act("ban", { ident: "hello" })).status, 400); assert.equal((await act("ban", { race: x.id, n: 77 })).status, 404); assert.equal((await act("ban", { race: x.id, n: 0 })).status, 409, "a host without an ID"); assert.equal((await act("ban", { ident: " 76561197960265999 ", note: "by hand" })).status, 200); assert.equal((await as("/v1/rooms", "", steam, "44.4.4.5")).status, 403); s = await state(); await act("unban", { id: s.bans[0].id });
  const t = await (await as("/v1/rooms", bad, "", "44.4.4.6")).text(); await post(`/v1/rooms/${field(t, "room")}/status`, "lobby|His own|0|1|4|1|9|0.9.3||", field(t, "key")); const y = (await state()).sessions.find(x => x.stage === "His own"); assert.equal((await act("ban", { race: y.id, n: 0 })).status, 200); assert.equal((await post(`/v1/rooms/${field(t, "room")}/poll?after=0`, "", field(t, "key"))).status, 410, "a banned host's race is closed"); assert.equal(await find("His own"), undefined);
});
