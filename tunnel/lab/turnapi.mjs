// Stands in for Cloudflare's credential API: the same answer, but it points at the lab's own relay.
import http from "node:http";
http.createServer((q, r) => { q.resume(); const ok = q.method === "POST" && /^\/v1\/turn\/keys\/lab\/credentials\/generate-ice-servers$/.test(q.url) && q.headers.authorization === "Bearer labtoken";
  r.writeHead(ok ? 201 : 401, { "content-type": "application/json" }); r.end(ok ? JSON.stringify({ iceServers: [{ urls: ["stun:203.0.113.20:3478"] }, { urls: ["turn:203.0.113.20:3478?transport=udp", "turn:203.0.113.20:3478?transport=tcp", "turns:203.0.113.20:5349?transport=tcp"], username: "lab", credential: "labpass" }] }) : "{}"); }).listen(9099, "127.0.0.1");
