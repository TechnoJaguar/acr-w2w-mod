// Introduces the players of a race to each other, so that nobody has to open a port. It carries no race traffic.
// Text in, text out, one thing per line, because the mod reads it with nothing but .NET 4. All data fields are percent-encoded.
//   POST /v1/rooms                       -> room|CODE, key|KEY            the host opens a room
//   POST /v1/rooms/CODE/join             -> peer|N, key|KEY, ice|...      a guest
//   POST /v1/rooms/CODE/send   (Key: ..) <- to|type|data                  a few lines at once; a guest only reaches the host (0)
//   POST /v1/rooms/CODE/poll?after=N     -> m|seq|from|type|data          waits until there is something, 20 s at most
//   POST /v1/rooms/CODE/status           <- phase|stage|laps|players|max|open|wire|version|peers|ways|name   the host. open 1: in the public list, with the code, so that anybody can join. Otherwise only the admin sees that there is a race
//                                           laps 0: the stage doesn't go round. wire: which versions can race together. peers: 1,3 the guests who are here now. ways: direct.relay.none, how the lines went so far. name: the host's, for the public list; it may be missing, and it is only kept while the race is public. Only "off": out of the list
//   POST /v1/rooms/CODE/close
//   POST /v1/rooms/CODE/handover         the host leaves and the race goes on: whoever has the heir's word may take the room at once
//   POST /v1/rooms/CODE/take   (Key: the heir's word) -> key|KEY, heir|WORD, listed|N   a guest becomes the host of a race whose host is gone. The word comes with the room (heir|WORD) and the host passes it to its guests
//   GET  /v1/races                       -> race|CODE|phase|stage|laps|players|max|wire|name   the public races with a free seat, for the server browser in the mod. name: the host's, or nothing. Never an address or an ID
// Opening, joining and taking over carry two IDs of the player, so that somebody can be kept out: Pc, 32 hex digits the mod makes from this PC's number, and Steam, the number of the Steam account, as the mod says it. Both may be missing.
//   /admin                               the admin's page, and only with a sign-in through Cloudflare Access: see admin.js
import { DurableObject } from "cloudflare:workers";
import { admin } from "./admin.js";

const LETTERS = "ABCDEFGHJKMNPQRSTUVWXYZ23456789", CODE = /^[A-HJKMNP-Z2-9]{8}$/;
const MOST_BODY = 24000, MOST_DATA = 1500, MOST_WAITING = 200, MOST_FROM_ONE = 40, MOST_PEERS = 40, WAIT = 20000;
// AWAY: a host not heard for so long lets nobody in and is in no list. KEEP: after so long its room is gone. Between the two it can come back, as after a router's restart
const QUIET = 15000, PROBE = 4000, // a race may be taken over when its host hasn't asked for so long, and then doesn't ask again within so long after it was woken
  AWAY = 60e3, ROOM_LIFE = 12 * 3600e3, PEER_LIFE = 120e3, PEERS_EACH = 8, TURN_LIFE = 4 * 3600, PHASES = ["lobby", "countdown", "racing", "results"];

/** Anything of a player's that others read: letters, digits and a few signs, and no web address. */
const plain = (s, signs, most) => [...s.replace(/[./]+(?=\D|$)/g, " ").replace(signs, "").replace(/ +/g, " ")].slice(0, most).join("").trim();

/** One line for the log, written only inside the objects: the log keeps the address of a request next to what is written during it, and there the code stands.
  Never a code, a key, an address or a relay login: a race is named by the number it has in the public list, a player by its number in the race. */
const say = (what, more = {}) => console.log(JSON.stringify({ what, ...more }));
const text = (s, status = 200) => new Response(s, { status, headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "no-store" } });
const OUT = "This player is banned from the online service.\n";
const GONE = 410, SHUT = 600e3; // a race the admin closed: for so long its host is told so
const MOST_RACES = 2000, MOST_LISTED = 200, LISTED_EACH = 4, DAYS = 30, MOST_BANS = 1000, MOST_LOG = 100;
/** The IDs a player comes with. The mod's own is only kept as a hash: whoever sees the admin's page can't come in as that player. */
async function ids(request) {
  const pc = request.headers.get("pc") || "", steam = request.headers.get("steam") || ""; let p = null;
  if (/^[0-9a-f]{32}$/.test(pc)) { const h = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode("acr-w2w " + pc))); p = [...h.slice(0, 10)].map(b => LETTERS[b % 31]).join(""); }
  return { pc: p, steam: /^7656119\d{10}$/.test(steam) ? steam : null };
}
function pick(n) { // without the bias of a plain %
  let s = ""; while (s.length < n) for (const b of crypto.getRandomValues(new Uint8Array(n * 2))) if (b < 248 && s.length < n) s += LETTERS[b % 31]; return s;
}
const secret = () => [...crypto.getRandomValues(new Uint8Array(16))].map(b => b.toString(16).padStart(2, "0")).join("");
async function body(request) { // the length header can lie, so count
  if (!request.body) return ""; let n = 0; const parts = [];
  for await (const c of request.body) { n += c.length; if (n > MOST_BODY) return null; parts.push(c); }
  const all = new Uint8Array(n); let at = 0; for (const c of parts) { all.set(c, at); at += c.length; } return new TextDecoder().decode(all);
}

/** Whose limits: an IPv4 address, or the /64 of an IPv6 one, because every home has all of that. */
function net(ip) {
  if (!ip.includes(":") || /^::ffff:\d+\./i.test(ip)) return ip; const [a, b] = ip.split("::"), left = a ? a.split(":") : [], right = b ? b.split(":") : [];
  const all = b === undefined ? left : [...left, ...Array(Math.max(0, 8 - left.length - right.length)).fill("0"), ...right]; return all.slice(0, 4).map(x => (parseInt(x, 16) || 0).toString(16)).join(":") + "::/64";
}

/** Short-lived logins for Cloudflare's relay. Without a key it still works, but only for players who can reach each other directly. */
const cap = (v, otherwise) => v === undefined || v === "" || !(+v >= 0) ? otherwise : +v; // 0 is 0
async function ice(env, who, ctx) {
  const out = ["ice|stun.cloudflare.com|3478"];
  const t = Date.now(); if (env.TURN_KEY_ID && env.TURN_KEY_API_TOKEN && !env.TURN_OFF && await list(env).relay(who, cap(env.RELAY_DAY, 500), cap(env.RELAY_DAY_EACH, 60))) try {
    const r = await fetch(`${env.TURN_API}/v1/turn/keys/${env.TURN_KEY_ID}/credentials/generate-ice-servers`, {
      method: "POST", signal: AbortSignal.timeout(5000), headers: { authorization: `Bearer ${env.TURN_KEY_API_TOKEN}`, "content-type": "application/json" }, body: JSON.stringify({ ttl: TURN_LIFE }) });
    if (!r.ok) throw new Error("status " + r.status);
    const servers = (await r.json()).iceServers; let stun = false;
    for (const s of Array.isArray(servers) ? servers : [servers]) for (const u of [].concat(s.urls)) {
      const m = /^(stun|turn):([a-z0-9.-]+):(\d+)(?:\?transport=(\w+))?$/i.exec(u); if (!m || (m[4] && m[4] !== "udp")) continue; // the mod's library speaks UDP to a relay
      if (m[1] === "stun") { if (!stun) { stun = true; out[0] = `ice|${m[2]}|${m[3]}`; } }
      else if (out.length < 3) out.push(["ice", m[2], m[3], encodeURIComponent(s.username), encodeURIComponent(s.credential)].join("|"));
    }
    note(env, ctx, "relay login", { relays: out.length - 1, ms: Date.now() - t });
  } catch (e) { note(env, ctx, "no relay login", { why: String(e.message).slice(0, 80), ms: Date.now() - t }); }
  return out.join("\n") + "\n";
}

export const list = env => env.LIST.get(env.LIST.idFromName("all")); const note = (env, ctx, what, more) => ctx.waitUntil(list(env).note(what, more));

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url), p = url.pathname.split("/").filter(Boolean), who = net(request.headers.get("cf-connecting-ip") || "local");
    if (p[0] === "admin") return admin(request, env, url, p);
    if (p[0] !== "v1") return text("not here\n", 404);
    if (p[1] === "races" && p.length === 2 && request.method === "GET") { // kept for a few seconds, so that a hundred open browsers ask the list once and not a hundred times
      const keep = cap(env.FEED_SECONDS, 5), at = new Request(url.origin + "/v1/races"); let r = keep ? await caches.default.match(at) : null; if (r) { r = new Response(r.body, r); r.headers.set("cache-control", "public, max-age=" + keep); return r; } // the zone may write its own, far longer time over what comes out of the cache
      r = new Response(env.LIST_OFF ? "end\n" : await list(env).races(), { headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "public, max-age=" + (keep || 5) } });
      if (keep) ctx.waitUntil(caches.default.put(at, r.clone())); return r;
    }
    if (p[1] !== "rooms" || request.method !== "POST") return text("not here\n", 404);
    if (request.headers.get("origin") || request.headers.get("sec-fetch-site")) return text("Not allowed\n", 403); // a web page that makes its visitors' browsers join: each has an address of its own, so no limit per address would stop it. The mod sends neither
    if (p.length === 2) {
      if (!(await env.OPENS.limit({ key: who })).success) { note(env, ctx, "limit", { of: "opens" }); return text("Too many races opened. Wait a minute.\n", 429); }
      const me = await ids(request); if (await list(env).banned(me, "open")) return text(OUT, 403);
      for (let i = 0; i < 5; i++) { const code = pick(8), r = await env.ROOMS.get(env.ROOMS.idFromName(code)).open(code, who, me); if (r) return text(`room|${code}\nkey|${r.key}\nheir|${r.heir}\n`); }
      return text("Try again\n", 503);
    }
    const code = (p[2] || "").toUpperCase(), what = p[3]; if (p.length !== 4 || !CODE.test(code)) return text("No race has this code.\n", 404);
    if ((what === "join" || what === "take") && !(await env.JOINS.limit({ key: who })).success) { note(env, ctx, "limit", { of: "joins" }); return text("Too many tries. Wait a minute.\n", 429); }
    const room = env.ROOMS.get(env.ROOMS.idFromName(code)), key = request.headers.get("key") || "";
    if (what !== "join") { if (!/^[0-9a-f]{32}$/.test(key)) return text("Not allowed\n", 403); if (!(await env.CALLS.limit({ key: who })).success) { note(env, ctx, "limit", { of: "calls", call: ["send", "poll", "status", "close", "handover", "take"].includes(what) ? what : "?" }); return text("Too many calls. Wait a minute.\n", 429); } } // before a room is woken for it
    let r, me;
    if (what === "join" || what === "take") me = await ids(request);
    if (what === "join") { r = await room.canJoin(who); if (r === 200 && await list(env).banned(me, "join")) return text(OUT, 403); if (r === 200) r = await room.join(await ice(env, who, ctx), who, me); if (typeof r === "string") ctx.waitUntil(list(env).count("joins")); if (typeof r !== "string" && r !== 404) note(env, ctx, "join refused", { status: r }); } // 404: anybody's guess at a code, not worth a line // a login for the relay is only made for a race that exists
    else if (what === "send" || what === "status") { const b = await body(request); r = b === null ? 413 : await room[what](key, b); }
    else if (what === "poll") r = await room.poll(key, Math.max(0, parseInt(url.searchParams.get("after"), 10) || 0));
    else if (what === "close" || what === "handover") r = await room[what](key);
    else if (what === "take") r = await list(env).banned(me, "take") ? 403 : await room.take(key, who, me, cap(env.QUIET_MS, QUIET), cap(env.PROBE_MS, PROBE));
    else r = 404;
    return typeof r === "string" ? text(r) : text({ 200: "", 403: "Not allowed\n", 404: "No race has this code. Is it still open?\n", [GONE]: "This race was closed by the admin of the service.\n", 409: what === "take" ? "The host is still there.\n" : "The race is full.\n", 413: "Too much\n", 429: what === "join" ? "Too many players from one address are in this race.\n" : "Too much is waiting\n", 503: "The host is away at the moment. Try again in a minute.\n" }[r] ?? "", r);
  }
};

const same = (a, b) => !!a && !!b && (!!a.pc && a.pc === b.pc || !!a.steam && a.steam === b.steam);

/** One race. The code is its name. */
export class Room extends DurableObject {
  constructor(ctx, env) { super(ctx, env); this.waiting = new Map(); this.s = ctx.storage.kv.get("s") || null; if (this.s) this.s.guests ??= []; /* opened before RC3 */ this.shut = ctx.storage.kv.get("shut") || null; /* the key of a host whose race the admin closed */ }
  save() { this.ctx.storage.kv.put("s", this.s); }
  keep() { return +this.env.KEEP_MS || 600e3; }
  live() { return this.s && Date.now() < this.s.until && Date.now() - this.s.heard < this.keep(); }
  away() { return Date.now() - this.s.heard > (+this.env.AWAY_MS || AWAY); }
  peer(key) { if (!this.live() || !key) return -1; for (const id in this.s.peers) if (this.s.peers[id].key === key) return +id; return -1; }
  put(to, from, type, data) {
    const p = this.s.peers[to]; if (!p) return true; // has left: nobody waits for it
    if (type !== "join" && (p.box.length >= MOST_WAITING || p.box.filter(m => m[1] === from).length >= MOST_FROM_ONE)) return false; // nobody fills the box for the others
    p.box.push([++this.s.seq, from, type, data]); return true;
  }
  wake(to) { const f = this.waiting.get(to); if (f) { this.waiting.delete(to); f(); } }
  async open(code, who, me) {
    if (this.live() || this.shut) return null; const key = secret(), now = Date.now(), heir = secret();
    this.s = { code, who, me, guests: [], heir, id: secret().slice(0, 12), until: now + ROOM_LIFE, born: now, heard: now, seq: 0, next: 1, open: false, peers: { 0: { key, box: [], heard: now } } };
    this.save(); await this.ctx.storage.setAlarm(now + this.keep()); say("room opened", { room: this.s.id }); await this.tell({ phase: "lobby", stage: "", players: 1 }); return { key, heir };
  }
  /** What the list knows of this race. The admin sees all of them, the public only those whose host wants it. */
  tell(m) { const s = this.s; if (m) s.m = { ...m, updated: Date.now() }; return s.m ? list(this.env).put(s.id, { ...s.m, name: s.open && s.m.name || "", code: s.code, who: s.who, born: s.born, open: !!s.open, host: s.me, guests: s.guests }) : null; }
  canJoin(who) {
    if (!this.live()) return 404; if (this.away()) return 503; const old = Date.now() - PEER_LIFE; // a guest only asks here until its line stands
    for (const id in this.s.peers) if (id !== "0" && this.s.peers[id].heard < old && !this.waiting.has(+id)) delete this.s.peers[id]; 
    if (Object.values(this.s.peers).filter(p => p.who === who).length >= PEERS_EACH) return 429; // one address doesn't take all the seats of a race with a public code
    return Object.keys(this.s.peers).length > MOST_PEERS || this.s.next > 99999 ? 409 : 200;
  }
  join(servers, who, me) {
    const ok = this.canJoin(who); if (ok !== 200) return ok;
    const id = this.s.next, key = secret(); this.s.peers[id] = { who, key, box: [], heard: Date.now() };
    this.s.guests = [...this.s.guests.filter(g => g.here || Date.now() - g.at < PEER_LIFE), { n: id, ...me, at: Date.now() }].slice(-MOST_PEERS); this.put(0, id, "join", encodeURIComponent(servers)); this.s.next++; this.save(); this.ctx.waitUntil(this.tell()); const hostWaiting = this.waiting.has(0); this.wake(0); say("joined", { room: this.s.id, peer: id, peers: Object.keys(this.s.peers).length - 1, hostWaiting }); return `peer|${id}\nkey|${key}\n${servers}`;
  }
  send(key, b) {
    const from = this.peer(key); if (from < 0) return 403; const woken = new Set(), lines = []; let full = false;
    for (const line of b.split("\n")) { // all of it is looked at before any of it is passed on: the mod sends a refused message again, whole
      const [to, type, data] = line.trim().split("|"); if (!type) continue;
      if (!/^\d{1,5}$/.test(to) || !/^[a-z]{1,8}$/.test(type) || type === "join" || (data || "").length > MOST_DATA || !/^[\w.~!*'()%-]*$/.test(data || "")) return 413;
      if (from !== 0 && to !== "0") return 403; lines.push([+to, type, data || ""]);
    }
    for (const [to, type, data] of lines) if (this.put(to, from, type, data)) woken.add(to); else full = true;
    this.save(); for (const to of woken) this.wake(to); if (full) say("box full", { room: this.s.id, from }); return full ? 429 : 200;
  }
  async poll(key, after) {
    const id = this.peer(key); if (id < 0) return this.none(key); const p = this.s.peers[id]; this.seen(id); if (id === 0) this.asks = (this.asks || 0) + 1;
    const had = p.box.length; p.box = p.box.filter(m => m[0] > after); if (p.box.length !== had) this.save(); // what it has read, it won't need again
    if (!p.box.length) {
      this.wake(id); // an older question of the same player: its line broke
      await new Promise(done => { const t = setTimeout(() => { if (this.waiting.get(id) === f) this.waiting.delete(id); done(); }, WAIT); const f = () => { clearTimeout(t); done(); }; this.waiting.set(id, f); });
      if (!this.s || !this.s.peers[id] || this.s.peers[id] !== p) return this.shut === key ? GONE : 404; if (id !== 0) this.seen(id); // the host is only heard when it asks: an old question that ends here says nothing about a host that may be gone
    }
    return p.box.map(m => "m|" + m.join("|")).join("\n") + "\n";
  }
  none(key) { return this.shut && this.shut === key ? GONE : this.live() ? 403 : 404; }
  seen(id) { const now = Date.now(); this.s.peers[id].heard = now; if (id === 0) { this.s.heard = now; this.s.until = now + ROOM_LIFE; if (now - (this.saved || 0) > 30e3) { this.saved = now; this.save(); } } } // written down twice a minute, not twice for every question: while the room is awake it knows it anyway
  async status(key, b) {
    const from = this.peer(key); if (from !== 0) return this.shut === key ? GONE : 403; const f = b.trim().split("|"), s = this.s;
    if (f[0] === "off") { if (s.open) { s.open = false; if (s.m) s.m.name = ""; this.save(); await this.tell(); } return 200; }
    if (f.length < 5 || f.length > 11 || !PHASES.includes(f[0])) return 413;
    let stage, name; try { stage = plain(decodeURIComponent(f[1]), /[^\p{L}\p{M}\p{N} '(),.:&+_-]/gu, 60); name = f[5] === "1" ? plain(decodeURIComponent(f[10] || ""), /[^\p{L}\p{N} ._-]/gu, 23) : ""; } catch { return 413; }
    const n = (x, most) => Math.max(0, Math.min(most, parseInt(x, 10) || 0)), now = Date.now(); if (f[0] === "racing") s.started ??= now; else if (f[0] !== "results") s.started = null; s.open = f[5] === "1";
    const here = new Set((f[8] || "").split(",").slice(0, MOST_PEERS).map(Number)); for (const g of s.guests) g.here = here.has(g.n);
    const ways = (f[9] || "").split(".").map(x => n(x, 999)), was = s.ways || [0, 0, 0], more = [0, 1, 2].map(i => Math.max(0, (ways[i] || 0) - was[i])); if (ways.length === 3) s.ways = ways; if (ways.length === 3 && more.some(x => x)) await list(this.env).lines(more);
    await this.tell({ phase: f[0], stage, laps: n(f[2], 99), players: n(f[3], 16), max: n(f[4], 16), started: s.started ?? null, wire: n(f[6], 255), version: (f[7] || "").replace(/[^\w.-]/g, "").slice(0, 16), name, ways: s.ways || null }); this.save(); return 200;
  }
  /** The admin ends this race: the code is dead, and its host hears why the next time it asks. */
  async shutDown(why) { if (!this.live()) return false; await this.end(why, true); this.ctx.storage.kv.put("shut", this.shut); await this.ctx.storage.setAlarm(Date.now() + (+this.env.SHUT_MS || SHUT)); return true; }
  /** The host is told to let this guest go. */
  out(n) { if (!this.live()) return; delete this.s.peers[n]; this.s.guests = this.s.guests.filter(g => g.n !== n); this.put(0, 0, "out", String(n)); this.save(); this.wake(0); return this.tell(); }
  /** The host goes and leaves the race to its guests. */
  handover(key) { if (this.peer(key) !== 0) return 403; this.s.vacant = true; this.s.peers[0].key = secret(); /* the old key is worth nothing from now on */ this.save(); this.wake(0); say("host left the race to the others", { room: this.s.id }); return 200; }
  /** A guest takes the host's place. Only with the word the host gave its guests, and only when the host is gone: it left, or it doesn't ask again within a few seconds of being woken. */
  async take(word, who, me, quiet, probe) {
    if (!this.live()) return 404; const s = this.s; if (!s.heir || word !== s.heir) return 403; if (this.taking) return 409;
    if (!s.vacant) { if (Date.now() - s.peers[0].heard < quiet) return 409; // is the host there? A host that lives has a question waiting here, or asks again at once
      this.taking = true; try { const was = this.asks || 0; this.wake(0); await new Promise(done => setTimeout(done, probe)); if (this.s !== s) return 404; if ((this.asks || 0) !== was) return 409; } finally { this.taking = false; }
    }
    const key = secret(), now = Date.now(); s.peers[0] = { key, box: s.peers[0].box, heard: now }; s.heard = now; s.until = now + ROOM_LIFE; s.who = who; s.me = me; s.guests = s.guests.filter(g => !same(g, me)); s.ways = null; s.heir = secret(); s.vacant = false; if (s.m) s.m.name = ""; /* the old host's */ s.taken = (s.taken || 0) + 1; this.saved = now; this.save();
    say("room taken over", { room: s.id, times: s.taken, guests: Object.keys(s.peers).length - 1 }); await this.tell(); return `key|${key}\nheir|${s.heir}\nlisted|${s.open ? 2 : 0}\n`;
  }
  async close(key) { if (this.peer(key) !== 0) return this.shut === key ? GONE : 403; await this.end("closed by the host"); return 200; }
  async end(why, quiet) {
    const s = this.s; this.s = null; if (quiet) this.shut = s.peers[0].key; /* before those who wait are woken */ if (s) say("room ended", { room: s.id, why, minutes: s.born ? Math.round((Date.now() - s.born) / 60e3) : null, joins: s.next - 1 }); for (const id of [...this.waiting.keys()]) this.wake(id);
    await this.ctx.storage.deleteAlarm(); await this.ctx.storage.deleteAll(); if (s && !quiet) await list(this.env).gone(s.id);
  }
  async alarm() { if (this.shut) { this.shut = null; await this.ctx.storage.deleteAll(); } else if (!this.live()) await this.end("host not heard"); else await this.ctx.storage.setAlarm(Date.now() + this.keep()); }
}

/** Every race there is, who is kept out, and how the service is doing. Only races() is for everybody; the rest is for the rooms, and for the admin (admin.js). */
export class List extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env); const kv = ctx.storage.kv, all = prefix => Object.fromEntries([...kv.list({ prefix })].map(([k, v]) => [k.slice(prefix.length), v]));
    this.all = all("race:"); this.bans = all("ban:"); this.days = all("day:"); this.log = kv.get("log") || []; this.day = kv.get("relays") || { day: "", all: 0, each: {} };
    for (const k of ["all", "day"]) kv.delete(k); // from before RC3
  }
  alarm() { } // from before RC3 one may still be set
  /** One more of something, for the day's numbers. */
  count(what, n = 1) {
    const d = new Date().toISOString().slice(0, 10), kv = this.ctx.storage.kv; if (!this.days[d]) { this.days[d] = {}; for (const old of Object.keys(this.days).sort().slice(0, -DAYS)) { delete this.days[old]; kv.delete("day:" + old); } }
    this.days[d][what] = (this.days[d][what] || 0) + n; kv.put("day:" + d, this.days[d]);
  }
  note(what, more) { say(what, more); this.count(what === "limit" ? "limit " + more.of : what === "join refused" ? "refused " + more.status : what); }
  lines(more) { ["direct", "relay", "none"].forEach((k, i) => { if (more[i]) this.count("line " + k, more[i]); }); }
  put(id, m) {
    const old = this.all[id]; if (!old) { this.tidy(); if (Object.keys(this.all).length >= MOST_RACES) return; this.count("races"); }
    this.all[id] = m; this.ctx.storage.kv.put("race:" + id, m); const n = Object.keys(this.all).length, d = this.days[new Date().toISOString().slice(0, 10)]; if (!old && n > (d?.most || 0)) this.count("most", n - (d?.most || 0));
  }
  gone(id) { if (this.all[id]) { delete this.all[id]; this.ctx.storage.kv.delete("race:" + id); } }
  /** A room takes itself off when it ends. This is for one that couldn't. */
  tidy() { for (const id in this.all) if (Date.now() - this.all[id].born > ROOM_LIFE && Date.now() - this.all[id].updated > ROOM_LIFE) this.gone(id); }
  /** The public races somebody could join now: the host is heard, and there is a free seat. */
  races() {
    const each = {}, out = []; for (const x of Object.values(this.all)) {
      if (!x.open || Date.now() - x.updated > (+this.env.AWAY_MS || AWAY) || x.players >= x.max) continue; if ((each[x.who] = (each[x.who] || 0) + 1) > LISTED_EACH) continue;
      out.push(["race", x.code, x.phase, encodeURIComponent(x.stage), x.laps, x.players, x.max, x.wire, encodeURIComponent(x.name || "")].join("|")); if (out.length >= MOST_LISTED) break;
    }
    return out.concat("end\n").join("\n");
  }
  /** Is this player kept out? One of the two IDs is enough. */
  banned(me, what) { const hit = Object.values(this.bans).some(b => same(b, me)); if (hit) { say("banned player refused", { call: what }); this.count("banned refused"); } return hit; }

  // ---- for the admin only
  /** Never a code, a key or an address. */
  state() {
    this.tidy(); return { now: Date.now(), away: +this.env.AWAY_MS || AWAY, listOff: !!this.env.LIST_OFF, turnOff: !!this.env.TURN_OFF, days: this.days, log: this.log, bans: Object.entries(this.bans).map(([id, b]) => ({ id, ...b })),
      sessions: Object.entries(this.all).map(([id, { code, who, ...m }]) => ({ id, ...m })) };
  }
  did(what, by, more) { this.log = [{ at: Date.now(), what, by, ...more }, ...this.log].slice(0, MOST_LOG); this.ctx.storage.kv.put("log", this.log); say("admin " + what); }
  async shut(id, by, why) {
    const x = this.all[id]; if (!x) return false; const was = await this.env.ROOMS.get(this.env.ROOMS.idFromName(x.code)).shutDown("closed by the admin"); this.gone(id); this.did("closed", by, { race: id, stage: x.stage, why }); return was;
  }
  async ban(me, text, by) {
    if (!me.pc && !me.steam || Object.keys(this.bans).length >= MOST_BANS) return false; const old = Object.entries(this.bans).find(([, b]) => (b.pc || null) === me.pc && (b.steam || null) === me.steam);
    const id = old ? old[0] : secret().slice(0, 12), b = { pc: me.pc, steam: me.steam, note: text, at: Date.now() }; this.bans[id] = b; this.ctx.storage.kv.put("ban:" + id, b); this.did("banned", by, { pc: me.pc, steam: me.steam, note: text });
    for (const [race, x] of Object.entries(this.all)) if (same(x.host, b)) await this.shut(race, by, "its host was banned"); else for (const g of x.guests || []) if (same(g, b)) await this.env.ROOMS.get(this.env.ROOMS.idFromName(x.code)).out(g.n);
    return true;
  }
  unban(id, by) { const b = this.bans[id]; if (!b) return false; delete this.bans[id]; this.ctx.storage.kv.delete("ban:" + id); this.did("unbanned", by, { pc: b.pc, steam: b.steam }); return true; }
  /** May one more login for the relay be made today? Whoever has one can send a lot through it, and the account pays. Beyond that, players still find each other directly. */
  relay(who, most, each) {
    const day = new Date().toISOString().slice(0, 10); if (this.day.day !== day) this.day = { day, all: 0, each: {} }; const d = this.day, n = d.each[who] || 0;
    if (d.all >= most || n >= each) { this.count("relay budget spent"); console.warn("no more relay logins today: " + (d.all >= most ? "all" : "one address")); return false; } d.all++; d.each[who] = n + 1; this.ctx.storage.kv.put("relays", d); return true;
  }
}
