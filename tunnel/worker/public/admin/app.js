// The admin's page. Everything that comes from players is set as text, never as markup.
const $ = id => document.getElementById(id), EVERY = 10000;
const el = (tag, cls, ...kids) => { const e = document.createElement(tag); if (cls) e.className = cls; e.append(...kids.filter(k => k != null && k !== false)); return e; };
const PHASE = { lobby: "In the menu", countdown: "Countdown", racing: "Racing", results: "Finished" };
const COLS = [["races", "Races opened"], ["most", "Most at once"], ["joins", "Joins"], ["line direct", "Direct"], ["line relay", "Relayed"], ["line none", "No way through", 1], ["refused 503", "Host away", 1], ["refused 409", "Too many joins", 1], ["refused 429", "Too many from one address", 1], ["banned refused", "Banned"], ["limits", "Rate limited", 1], ["no relay login", "Relay login failed", 1], ["relay budget spent", "Relay budget spent", 1]];
let data = null, busy = false, last = 0, timer;

const ago = t => { const s = Math.max(0, Math.round((data.now + (Date.now() - last) - t) / 1000)); return s < 60 ? s + " s" : s < 3600 ? Math.floor(s / 60) + " min" : Math.floor(s / 3600) + " h " + Math.floor(s % 3600 / 60) + " min"; };
const when = t => new Date(t).toLocaleString([], { dateStyle: "medium", timeStyle: "short" });
function button(text, act, quiet) { const b = el("button", quiet ? "quiet" : "", text); b.type = "button"; b.addEventListener("click", act); return b; }
function idents(p) {
  if (!p || !p.pc && !p.steam) return el("span", "facts", "No ID, mod before RC3"); const o = el("span", "ids"); if (p.pc) o.append(el("span", "", "ID ", el("span", "id", p.pc)));
  if (p.steam) { const a = el("a", "id", p.steam); a.href = "https://steamcommunity.com/profiles/" + p.steam; a.rel = "noreferrer"; a.target = "_blank"; o.append(el("span", "", "Steam ", a)); } return o;
}
function ask(title, text, yes, note) {
  $("ask-t").textContent = title; $("ask-p").textContent = text; $("ask-y").textContent = yes; const n = $("ask-n"), i = n.querySelector("input"); n.hidden = !note; i.value = ""; const d = $("ask"); d.returnValue = "no"; d.showModal(); if (note) i.focus();
  return new Promise(done => d.addEventListener("close", () => done(d.returnValue === "yes" ? i.value : null), { once: true }));
}
function person(s, p, n, role, name) {
  const can = p && (p.pc || p.steam), b = button("Ban", async () => { const note = await ask("Ban this " + (n ? "guest" : "host") + "?", n ? "They are taken out of this race, and can't host or join online until you lift the ban." : "Their race is closed for everybody in it, and they can't host or join online until you lift the ban.", "Ban", true); if (note !== null) act("ban", { race: s.id, n, note }); }, true);
  b.disabled = !can; b.setAttribute("aria-label", "Ban " + role + " of " + (s.stage || "this race")); return el("li", "", el("span", "role", role), el("div", "who", name && el("span", "name", name), idents(p)), b);
}
function race(s) {
  const quiet = data.now - s.updated > data.away, name = s.stage || "No stage picked yet", h = el("h3", "", name, el("span", "tag" + (s.open ? " open" : ""), s.open ? "Public" : "Private"));
  const facts = [quiet ? "Host silent for " + ago(s.updated) : PHASE[s.phase] || s.phase, s.max ? s.players + " of " + s.max + " players" : null, s.laps > 0 ? s.laps + (s.laps === 1 ? " lap" : " laps") : null, s.started && s.phase === "racing" ? "racing for " + ago(s.started) : null, "open for " + ago(s.born), s.version ? "mod " + s.version + " (wire " + s.wire + ")" : "mod version unknown", s.ways ? s.ways[0] + " direct, " + s.ways[1] + " relayed" + (s.ways[2] ? ", " + s.ways[2] + " with no way through" : "") : null].filter(Boolean).join(", ");
  const close = button("Close race", async () => { if (await ask("Close this race?", name + ": the code stops working, and the host's mod ends the race for everybody in it. A changed mod could ignore that.", "Close race") !== null) act("close", { id: s.id }); });
  const people = el("ul", "people", person(s, s.host, 0, "Host", s.name), ...(s.guests || []).map(g => person(s, g, g.n, g.here ? "Guest" : "Joining or left"))); const r = el("article", "race", el("div", "top", el("div", "", h, el("p", "facts", facts)), close), people); r.dataset.id = s.id; return r;
}
function draw() {
  const list = [...data.sessions].sort((a, b) => b.born - a.born); $("sessions").replaceChildren(...(list.length ? list.map(race) : [el("p", "none", "No race is open.")]));
  const days = Object.entries(data.days).sort().reverse().slice(0, 14).map(([d, x]) => [d, { ...x, limits: Object.keys(x).filter(k => k.startsWith("limit ")).reduce((n, k) => n + x[k], 0) }]), cols = COLS.filter(([k], i) => i < 6 || days.some(([, x]) => x[k]));
  $("days").replaceChildren(el("thead", "", el("tr", "", ...["Day", ...cols.map(c => c[1])].map(t => { const h = el("th", "", t); h.scope = "col"; return h; }))), el("tbody", "", ...days.map(([d, x]) => { const h = el("th", "", d); h.scope = "row"; return el("tr", "", h, ...cols.map(([k, , bad]) => el("td", bad && x[k] ? "bad" : "", String(x[k] || 0)))); })));
  const off = [data.listOff && "The server browser is switched off.", data.turnOff && "The relay is switched off."].filter(Boolean).join(" "); if (off) tell(off);
  $("bans").replaceChildren(...(data.bans.length ? data.bans.sort((a, b) => b.at - a.at).map(b => { const u = button("Unban", async () => { if (await ask("Lift this ban?", "The player can host and join online again.", "Unban") !== null) act("unban", { id: b.id }); }, true); return el("div", "ban", el("div", "", idents(b), el("p", "facts", when(b.at) + (b.note ? ": " + b.note : ""))), u); }) : [el("p", "none", "Nobody is banned.")]));
  $("log").replaceChildren(...(data.log.length ? data.log.slice(0, 30).map(l => { const t = el("time", "", when(l.at)); t.dateTime = new Date(l.at).toISOString(); return el("li", "", t, " ", { closed: "Closed the race " + (l.stage || "without a stage"), banned: "Banned " + [l.pc, l.steam].filter(Boolean).join(" / "), unbanned: "Lifted the ban of " + [l.pc, l.steam].filter(Boolean).join(" / ") }[l.what] || l.what, l.note || l.why ? " (" + (l.note || l.why) + ")" : ""); }) : [el("li", "none", "Nothing yet.")]));
}
function tell(s) { $("problem").textContent = s; $("problem").hidden = !s; }
async function call(path, body) {
  const r = await fetch("/admin/api/" + path, body === undefined ? { cache: "no-store", redirect: "manual" } : { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body), redirect: "manual" });
  if (r.type === "opaqueredirect" || r.status === 401) throw new Error("Your sign-in has run out. Load the page again to sign in"); const t = await r.text(); let j; try { j = JSON.parse(t); } catch { throw new Error(r.status === 404 ? "Your sign-in has run out. Load the page again to sign in" : "The service answered with an error (" + r.status + ")"); } if (!r.ok) throw new Error(j.error || "The service answered with an error (" + r.status + ")"); return j;
}
function took(j) { data = j; last = Date.now(); tell(""); draw(); $("fresh").textContent = "Updated " + new Date().toLocaleTimeString(); }
const open = () => $("ask").open || document.activeElement?.closest?.("#sessions, #bans");
async function look() {
  clearTimeout(timer); if (document.hidden) return; if (!busy) { busy = true; try { const j = await call("state"); if (data && open()) { data.now = j.now; last = Date.now(); } else took(j); } catch (e) { tell(e.message); $("fresh").textContent = "Not up to date"; } busy = false; } clearTimeout(timer); timer = setTimeout(look, EVERY); // while somebody is on a button or a question is open, nothing moves under their hand
}
async function act(what, o) { document.activeElement?.blur?.(); while (busy) await new Promise(d => setTimeout(d, 50)); busy = true; let ok = false; try { took(await call(what, o)); ok = true; } catch (e) { tell(e.message); } busy = false; return ok; }
$("ask-no").addEventListener("click", () => $("ask").close("no"));
$("add").addEventListener("submit", async e => { e.preventDefault(); const f = e.target, ident = f.ident.value.trim(), note = f.note.value; if (await ask("Ban " + ident + "?", "They can't host or join online until you lift the ban. A race they host now is closed.", "Ban") !== null && await act("ban", { ident, note })) f.reset(); });
document.addEventListener("visibilitychange", () => { if (!document.hidden) look(); });
look();
