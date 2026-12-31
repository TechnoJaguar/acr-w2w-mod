// The admin's page and what it can do. Cloudflare Access asks for the sign-in before a request gets here; this looks at its proof again, so that a wrong setting there opens nothing.
//   GET  /admin                          the page (public/admin)
//   GET  /admin/api/state                every race, who is kept out, the numbers of the last days, what was done here
//   POST /admin/api/close   {id}         ends a race
//   POST /admin/api/ban     {race, n, note}  n 0: its host, otherwise the guest with this number. Or {ident, note}: an ID as the page shows it, or a Steam ID
//   POST /admin/api/unban   {id}
import { list } from "./index.js";

const SAFE = { "cache-control": "no-store", "x-content-type-options": "nosniff", "referrer-policy": "no-referrer", "x-frame-options": "DENY",
  "content-security-policy": "default-src 'none'; script-src 'self'; style-src 'self'; font-src 'self'; img-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'" };
const say = (o, status = 200) => Response.json(o, { status, headers: SAFE });
const from64 = s => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/")), c => c.charCodeAt(0));
let keys = null, keysAt = 0;
async function key(team, kid) { // Access changes its keys every few weeks
  const have = () => keys?.find(k => k.kid === kid); if (Date.now() - keysAt > 3600e3 || !have() && Date.now() - keysAt > 30e3) { const r = await fetch(team + "/cdn-cgi/access/certs", { signal: AbortSignal.timeout(5000) }); if (r.ok) { keys = (await r.json()).keys; keysAt = Date.now(); } }
  const k = have(); return k && crypto.subtle.importKey("jwk", k, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]);
}
/** The address of whoever has signed in, or null. */
export async function signedIn(request, env) {
  const team = (env.ACCESS_TEAM || "").replace(/\/+$/, ""), aud = env.ACCESS_AUD || ""; if (!team || !aud) return null;
  try {
    const [h, b, sig, more] = (request.headers.get("cf-access-jwt-assertion") || "").split("."); if (!sig || more !== undefined) return null; const head = JSON.parse(new TextDecoder().decode(from64(h))); if (head.alg !== "RS256") return null;
    const k = await key(team, head.kid); if (!k || !await crypto.subtle.verify("RSASSA-PKCS1-v1_5", k, from64(sig), new TextEncoder().encode(h + "." + b))) return null;
    const c = JSON.parse(new TextDecoder().decode(from64(b))), now = Date.now() / 1000; return c.iss === team && [].concat(c.aud).includes(aud) && c.exp > now && !(c.nbf > now + 60) && typeof c.email === "string" && c.email ? c.email : null;
  } catch { return null; }
}
export async function admin(request, env, url, p) {
  const nothing = () => new Response("not here\n", { status: 404, headers: SAFE }), by = await signedIn(request, env); if (!by) return nothing();
  if (p[1] !== "api") {
    if (request.method !== "GET") return nothing(); if (p.length === 1 && !url.pathname.endsWith("/")) return new Response(null, { status: 302, headers: { ...SAFE, location: "/admin/" } });
    const r = await env.ASSETS.fetch(new Request(url.origin + (p.length === 1 ? "/admin/index.html" : url.pathname))); if (!r.ok) return nothing(); const o = new Response(r.body, r); for (const k in SAFE) o.headers.set(k, SAFE[k]); return o;
  }
  const what = p[2], l = list(env); if (p.length !== 3) return nothing(); if (what === "state" && request.method === "GET") return say(await l.state());
  if (request.method !== "POST" || !["close", "ban", "unban"].includes(what)) return nothing();
  if (request.headers.get("origin") !== url.origin || !(request.headers.get("content-type") || "").startsWith("application/json")) return say({ error: "Not from this page" }, 403); // another web site can't press these buttons in the admin's browser
  let q; try { const t = await request.text(); if (t.length > 2000) throw 0; q = JSON.parse(t); } catch { return say({ error: "Not understood" }, 400); } if (!q || typeof q !== "object") return say({ error: "Not understood" }, 400);
  const id = typeof q.id === "string" ? q.id : "", text = (typeof q.note === "string" ? q.note : "").replace(/\p{C}/gu, " ").trim().slice(0, 200); let ok;
  if (what === "close") ok = await l.shut(id, by, text); else if (what === "unban") ok = await l.unban(id, by);
  else if (typeof q.ident === "string" && q.ident) {
    const s = q.ident.toUpperCase().replace(/[\s-]/g, ""), me = { pc: /^[A-HJKMNP-Z2-9]{10}$/.test(s) ? s : null, steam: /^7656119\d{10}$/.test(s) ? s : null }; if (!me.pc && !me.steam) return say({ error: "That is neither a player ID (10 letters and digits) nor a Steam ID (17 digits that begin with 7656119)" }, 400); ok = await l.ban(me, text, by);
  } else {
    const x = (await l.state()).sessions.find(x => x.id === q.race), who = x && (q.n === 0 ? x.host : (x.guests || []).find(g => g.n === q.n)); if (!who) return say({ error: "That player is no longer there" }, 404);
    if (!who.pc && !who.steam) return say({ error: "This player's mod is too old to send an ID" }, 409); ok = await l.ban({ pc: who.pc || null, steam: who.steam || null }, text, by);
  }
  return ok ? say(await l.state()) : say({ error: what === "ban" ? "The ban list is full" : "It is no longer there" }, 404);
}
