// The service's admin in the lab. serve KEYFILE: stands in for Cloudflare Access and hands out its public key. close, ban, state KEYFILE: signs in with it and closes the first race, bans its first guest, or shows what the admin sees.
import http from "node:http"; import fs from "node:fs"; import crypto from "node:crypto";
const [what, file] = process.argv.slice(2), base = "http://203.0.113.10:8787", team = "http://127.0.0.1:9100", b64 = o => Buffer.from(JSON.stringify(o)).toString("base64url");
if (what === "serve") {
  const k = crypto.generateKeyPairSync("rsa", { modulusLength: 2048 }); fs.writeFileSync(file, k.privateKey.export({ type: "pkcs8", format: "pem" }), { mode: 0o600 });
  http.createServer((q, r) => { r.writeHead(200, { "content-type": "application/json" }); r.end(JSON.stringify({ keys: [{ ...k.publicKey.export({ format: "jwk" }), kid: "lab" }] })); }).listen(9100, "127.0.0.1");
} else {
  const now = Date.now() / 1000, t = b64({ alg: "RS256", kid: "lab" }) + "." + b64({ iss: team, aud: ["lab"], exp: now + 60, email: "admin@lab" }), sign = t + "." + crypto.sign("RSA-SHA256", Buffer.from(t), fs.readFileSync(file)).toString("base64url"), headers = { "cf-access-jwt-assertion": sign, origin: base, "content-type": "application/json" };
  const state = await (await fetch(base + "/admin/api/state", { headers })).json(), race = state.sessions.at(-1); if (what === "state") console.log(JSON.stringify(state, null, 1));
  else { const g = race.guests?.[0], r = await fetch(base + "/admin/api/" + what, { method: "POST", headers, body: JSON.stringify(what === "close" ? { id: race.id } : { race: race.id, n: g.n, note: "lab" }) }); console.log("[admin] " + what + ": " + r.status + (what === "ban" ? " guest " + g.n : "") + ", ways " + race.ways + ", guests here " + race.guests?.filter(x => x.here).length); }
}
