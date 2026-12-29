import wireModule from "./wire.wasm";

const MAX_BODY = 1024 * 1024;
const PAGE = 500; // 1回の push は最大200件で同じ rev を共有するため、PAGE は必ずそれより大きくする
let wire;

function start() {
  const e = new WebAssembly.Instance(wireModule).exports;
  e.__wasm_call_ctors?.();
  return e;
}

// 検証は端末と同じ Blood のコードで行う。
function checkPush(body) {
  wire ??= start();
  const cap = body.length * 2 + 1024;
  let p = 0;
  try {
    p = wire.blood_alloc(body.length + cap, 16) >>> 0;
    if (!p) throw new Error("wasm allocation failed");
    new Uint8Array(wire.memory.buffer, p, body.length).set(body);
    const n = Number(wire.sokki_check_push(p, body.length, p + body.length, cap));
    const out = n ? new TextDecoder().decode(new Uint8Array(wire.memory.buffer, p + body.length, n)) : null;
    wire.blood_free(p, body.length + cap);
    return out && JSON.parse(out);
  } catch (e) {
    wire = undefined; // trap 後のインスタンスは使い回さない
    throw e;
  }
}

async function authorized(request, secret) {
  if (!secret) return false;
  const given = (request.headers.get("authorization") ?? "").replace(/^Bearer /, "");
  const hash = (s) => crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  const [a, b] = await Promise.all([hash(given), hash(secret)]);
  return crypto.subtle.timingSafeEqual(a, b);
}

async function readBody(request) {
  const chunks = [];
  let size = 0;
  for await (const c of request.body ?? []) {
    size += c.byteLength;
    if (size > MAX_BODY) return null;
    chunks.push(c);
  }
  const out = new Uint8Array(size);
  let at = 0;
  for (const c of chunks) { out.set(c, at); at += c.byteLength; }
  return out;
}

// (updated, flags, text) の比較は sokkicore.wins と同じ順序。
const UPSERT = `
INSERT INTO items (id, text, created, updated, flags, rev)
SELECT value->>'id', value->>'text', value->>'created', value->>'updated',
  (value->>'done') + 2 * (value->>'archived') + 4 * (value->>'deleted'),
  (SELECT rev FROM meta)
FROM json_each(?1) WHERE true
ON CONFLICT (id) DO UPDATE SET
  text = excluded.text, updated = excluded.updated, flags = excluded.flags, rev = excluded.rev
WHERE (excluded.updated, excluded.flags, excluded.text) > (items.updated, items.flags, items.text)`;

async function sync(request, env) {
  const body = await readBody(request);
  if (!body) return Response.json({ error: "too large" }, { status: 413 });
  const push = checkPush(body);
  if (!push) return Response.json({ error: "bad request" }, { status: 400 });

  const select = env.DB.prepare("SELECT * FROM items WHERE rev > iif((SELECT epoch FROM meta) = ?3, ?1, 0) ORDER BY rev, id LIMIT ?2").bind(push.since, PAGE + 1, push.epoch);
  const meta = env.DB.prepare("SELECT epoch FROM meta");
  const results = await env.DB.batch(push.items.length
    ? [env.DB.prepare("UPDATE meta SET rev = rev + 1"), env.DB.prepare(UPSERT).bind(JSON.stringify(push.items)), select, meta]
    : [select, meta]);
  const { epoch } = results.at(-1).results[0];
  let rows = results.at(-2).results;
  const more = rows.length > PAGE;
  // 途中で切る場合、同じ rev の組を分断しない。
  if (more) { const cut = rows.at(-1).rev; rows = rows.filter((r) => r.rev < cut); }
  return Response.json({
    rev: rows.at(-1)?.rev ?? (epoch === push.epoch ? push.since : 0),
    epoch,
    more,
    items: rows.map((r) => ({
      id: r.id, text: r.text, created: r.created, updated: r.updated,
      done: !!(r.flags & 1), deleted: !!(r.flags & 4), archived: !!(r.flags & 2),
    })),
  });
}

// スマホで QR を読んだときのページ。合言葉は URL の # 以降にあり、サーバーには届かない。
const PAIR = `<!doctype html><html lang="ja"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>sokki</title>
<style>body{margin:0;min-height:100vh;display:flex;flex-direction:column;justify-content:center;gap:24px;padding:0 28px;background:#0f3a33;color:#e3f1e8;font:500 24px/1.5 sans-serif}p{margin:0}small{font-size:14px;color:#9cc3b5}a{align-self:start;background:#ff8a5b;color:#0f3a33;font-size:17px;font-weight:700;padding:13px 26px;border-radius:27px;text-decoration:none}</style>
<p id="t">このスマホを sokki につなぐ</p><a id="a">sokki で開く</a><small>先に sokki のアプリを入れてください。</small>
<script>const t=location.hash.slice(1),a=document.getElementById("a");if(/^[0-9a-f]{32,}$/.test(t))a.href="sokki://pair?u="+encodeURIComponent(location.origin)+"&t="+t;else{a.remove();document.getElementById("t").textContent="QR をもう一度読み取ってください"}history.replaceState(null,"","/pair")</script></html>`;
const PAIR_HEADERS = {
  "content-type": "text/html; charset=utf-8", "cache-control": "no-store", "referrer-policy": "no-referrer",
  "content-security-policy": "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; frame-ancestors 'none'",
};

export default {
  async fetch(request, env) {
    const { pathname } = new URL(request.url);
    if (pathname === "/pair" && request.method === "GET") return new Response(PAIR, { headers: PAIR_HEADERS });
    if (pathname !== "/sync") return new Response("not found", { status: 404 });
    if (request.method !== "POST") return new Response(null, { status: 405, headers: { allow: "POST" } });
    if (!(await authorized(request, env.SOKKI_TOKEN))) return Response.json({ error: "unauthorized" }, { status: 401 });
    return sync(request, env);
  },
};
