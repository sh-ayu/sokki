// 標準入力の URL を端末に QR で表示する。合言葉を引数に出さないため標準入力で受け取る。
import QRCode from "qrcode";
let url = "";
for await (const c of process.stdin) url += c;
console.log(await QRCode.toString(url.trim(), { type: "utf8", errorCorrectionLevel: "L", margin: 2 }));
