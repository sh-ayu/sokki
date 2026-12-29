// ローカルの workerd + D1 に対する結合テスト。
import assert from "node:assert/strict";
import { spawn, execSync } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const state = mkdtempSync(join(tmpdir(), "sokki-"));
const port = 8799, token = "test-token";
execSync(`npx wrangler d1 migrations apply sokki --local --persist-to "${state}"`, { stdio: "pipe", env: { ...process.env, CI: "1" } });
const dev = spawn(`npx wrangler dev --local --port ${port} --persist-to "${state}" --var SOKKI_TOKEN:${token}`, { shell: true, stdio: "pipe" });
let log = ""; dev.stdout.on("data", (d) => (log += d)); dev.stderr.on("data", (d) => (log += d));
const raw = (body, auth = `Bearer ${token}`) => fetch(`http://127.0.0.1:${port}/sync`, { method: "POST", headers: { authorization: auth }, body });
let epoch = "";
const sync = async (since, items = []) => { const r = await raw(JSON.stringify({ since, epoch, items })); assert.equal(r.status, 200, await r.clone().text()); return r.json(); };
const item = (id, text, updated, o = {}) => ({ id, text, created: 1, updated, done: false, deleted: false, archived: false, ...o });
try {
  for (let i = 0; ; i++) { try { await raw("{}"); break; } catch (e) { if (i > 120) throw e; await new Promise((r) => setTimeout(r, 250)); } }
  assert.equal((await raw("{}", "")).status, 401);
  assert.equal((await raw("{}", "Bearer nope")).status, 401);
  assert.equal((await raw("{bad")).status, 400);
  assert.equal((await raw(JSON.stringify({ since: 0, epoch, items: [item("short", "x", 1)] }))).status, 400);
  assert.equal((await raw(JSON.stringify({ since: 0, epoch, items: [item("aaaaaaaa", "あ".repeat(6000), 1)] }))).status, 400);
  assert.equal((await raw("x".repeat(1024 * 1024 + 1))).status, 413);

  const a = await sync(0, [item("aaaaaaaa", "鳥の詩を\"ピアノ\"🩸\n二行目", 10)]);
  assert.equal(a.items[0].text, "鳥の詩を\"ピアノ\"🩸\n二行目");
  // 印が違う端末には、位置を無視して最初から返す。
  assert.equal((await sync(a.rev)).items.length, 1);
  epoch = a.epoch; assert.match(epoch, /^[0-9a-f]{16}$/);
  assert.equal((await sync(a.rev)).items.length, 0);
  const old = await sync(a.rev, [item("aaaaaaaa", "古い", 9)]);
  assert.equal(old.items.length, 0);
  const b = await sync(a.rev, [item("aaaaaaaa", "新しい", 11, { done: true })]);
  assert.deepEqual([b.items[0].text, b.items[0].done], ["新しい", true]);

  for (let k = 0; k < 5; k++) await sync(0, Array.from({ length: 200 }, (_, i) => item(`bulk-${k}-${i}`, `m${i}`, 1)));
  let since = 0, seen = new Set(), pages = 0;
  for (;;) { const r = await sync(since); r.items.forEach((x) => seen.add(x.id)); pages++; since = r.rev; if (!r.more) break; }
  assert.equal(seen.size, 1001); assert.ok(pages > 1);
  console.log(`ok: ${seen.size} items in ${pages} pages`);
} catch (e) { console.error(log.slice(-3000)); throw e; } finally {
  if (process.platform === "win32") execSync(`taskkill /pid ${dev.pid} /T /F`, { stdio: "ignore" }); else dev.kill();
  await new Promise((r) => setTimeout(r, 500));
  try { rmSync(state, { recursive: true, force: true }); } catch {}
}
