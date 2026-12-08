// 泰语代聊 token 服务：校验口令后，发放本服务账号的短期 OAuth token（约 1 小时），
// 网页用它直连 Vertex AI。服务账号只有 Vertex AI User 权限。
import http from "node:http";
import crypto from "node:crypto";

const PASSPHRASE = process.env.PASSPHRASE || "";
const ALLOWED_ORIGINS = (process.env.ALLOWED_ORIGINS || "https://lgccrush.github.io").split(",");
const PROJECT = process.env.VERTEX_PROJECT;
const LOCATION = process.env.VERTEX_LOCATION || "us-central1";
const PORT = Number(process.env.PORT || 8080);

if (!PASSPHRASE || !PROJECT) {
  console.error("PASSPHRASE and VERTEX_PROJECT must be set");
  process.exit(1);
}

const expected = crypto.createHash("sha256").update(PASSPHRASE).digest();
const passOk = (p) => crypto.timingSafeEqual(crypto.createHash("sha256").update(String(p || "")).digest(), expected);

let cached = null; // { token, expiresAt }
async function getToken() {
  if (cached && cached.expiresAt - Date.now() > 10 * 60 * 1000) return cached;
  const res = await fetch(
    "http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token",
    { headers: { "Metadata-Flavor": "Google" } },
  );
  if (!res.ok) throw new Error("metadata " + res.status);
  const j = await res.json();
  cached = { token: j.access_token, expiresAt: Date.now() + j.expires_in * 1000 };
  return cached;
}

// 简单防暴力猜口令：每个 IP 每分钟最多 10 次失败
const failures = new Map();
function tooMany(ip) {
  const now = Date.now();
  const list = (failures.get(ip) || []).filter((t) => now - t < 60_000);
  failures.set(ip, list);
  return list.length >= 10;
}

http.createServer(async (req, res) => {
  const origin = req.headers.origin;
  if (origin && ALLOWED_ORIGINS.includes(origin)) {
    res.setHeader("Access-Control-Allow-Origin", origin);
    res.setHeader("Vary", "Origin");
    res.setHeader("Access-Control-Allow-Headers", "x-passphrase");
    res.setHeader("Access-Control-Allow-Methods", "POST, OPTIONS");
  }
  res.setHeader("Cache-Control", "no-store");
  if (req.method === "OPTIONS") return res.writeHead(204).end();
  if (req.method !== "POST" || req.url !== "/token") return res.writeHead(404).end();

  const ip = String(req.headers["x-forwarded-for"] || req.socket.remoteAddress).split(",")[0].trim();
  if (tooMany(ip)) return res.writeHead(429).end("too many attempts");
  if (!passOk(req.headers["x-passphrase"])) {
    failures.get(ip).push(Date.now());
    return res.writeHead(401).end("bad passphrase");
  }
  try {
    const t = await getToken();
    res.writeHead(200, { "Content-Type": "application/json" });
    res.end(JSON.stringify({
      access_token: t.token,
      expires_at: t.expiresAt,
      project: PROJECT,
      location: LOCATION,
    }));
  } catch (e) {
    console.error(e);
    res.writeHead(500).end("token error");
  }
}).listen(PORT, () => console.log("listening on", PORT));
