// Discord のエクスポート（JSON）を「過去ログ」としてログに足す。何度実行しても増えない。
// node tools/import-discord.mjs <export.json> <log.jsonl> --author 名前
import { appendFileSync, existsSync, readFileSync } from "node:fs";

const [src, log] = process.argv.slice(2);
const at = process.argv.indexOf("--author");
const author = at > 0 ? process.argv[at + 1] : "";
if (!src || !log || !author) { console.error("使い方: node tools/import-discord.mjs <export.json> <log.jsonl> --author 名前"); process.exit(2); }

const known = new Set();
if (existsSync(log)) for (const line of readFileSync(log, "utf8").split("\n")) {
  try { for (const i of JSON.parse(line).item) known.add(i.id); } catch {}
}

const count = { 取り込み: 0, 取り込み済み: 0, 他の人の投稿: 0, 本文なし: 0, ログイン情報らしき投稿: 0, 長すぎる: 0 };
const lines = [];
for (const m of JSON.parse(readFileSync(src, "utf8")).messages) {
  if (m.author !== author) { count.他の人の投稿++; continue; }
  // 「(編集済)」と、その次の行の編集日時は Discord の表示で、本文ではない。
  const text = (m.content ?? "").replace(/\s*\(編集済\)(\n\d{4}年.*)?\s*$/, "").trim();
  if (!text) { count.本文なし++; continue; }
  if (/[^\s:]+:[^\s:]+@[^\s:]+:\S+|\S+@\S+\.\S+[:\s]+\S*[^\w\s]\S*\d/.test(text)) { count.ログイン情報らしき投稿++; continue; }
  if (Buffer.byteLength(text) > 16384) { count.長すぎる++; continue; }
  const id = `discord-${m.id}`;
  if (known.has(id)) { count.取り込み済み++; continue; }
  const t = Date.parse(m.timestamp);
  if (!Number.isFinite(t)) throw new Error(`日時が読めません: ${m.id}`);
  lines.push(JSON.stringify({ item: [{ id, text, created: t, updated: t, done: false, deleted: false, archived: true }], dirty: true, rev: 0, epoch: "" }));
  count.取り込み++;
}
if (lines.length) appendFileSync(log, "\n" + lines.join("\n") + "\n");
console.log(Object.entries(count).filter(([, n]) => n).map(([k, n]) => `${k} ${n}件`).join("、"));
