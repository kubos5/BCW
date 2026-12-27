// Compone le immagini di BCW con Chrome headless (Chrome DevTools Protocol, senza dipendenze).
// Uso: node render.mjs <cartella di uscita> [filtro sul nome]
// L'elenco (nome, misure, pagina) sta in immagini.json; ogni pagina è `pagine.html#<id>`.
import { spawn } from 'node:child_process';
import { createServer } from 'node:http';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
import { deflateSync, inflateSync } from 'node:zlib';

const root = dirname(fileURLToPath(import.meta.url));
const [out, filter = ''] = process.argv.slice(2);
const jobs = JSON.parse(readFileSync(join(root, 'immagini.json'))).filter((j) => j.file.includes(filter) || j.id.includes(filter));
// Le cornici di Apple non si possono pubblicare nel repository: vanno scaricate a parte (vedi LEGGIMI.md).
const missing = ['iphone', 'ipad', 'watch'].filter((n) => !existsSync(join(root, 'cornici', `${n}.png`)));
if (missing.length) { console.error(`Mancano le cornici ${missing.map((n) => `cornici/${n}.png`).join(', ')}: vedi LEGGIMI.md.`); process.exit(1); }
const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.webp': 'image/webp', '.woff2': 'font/woff2' };
const server = createServer((req, res) => {
  const path = normalize(decodeURIComponent(new URL(req.url, 'http://x').pathname));
  try { const data = readFileSync(join(root, path)); res.writeHead(200, { 'content-type': types[extname(path)] ?? 'application/octet-stream', 'cache-control': 'no-store' }); res.end(data); }
  catch { res.writeHead(404); res.end(); if (!path.includes('favicon')) console.error('manca', path); }
}).listen(0, '127.0.0.1');
await new Promise((r) => server.on('listening', r));
const base = `http://127.0.0.1:${server.address().port}`;
const port = 9300 + Math.floor(Math.random() * 500);
const chrome = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', [
  '--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${mkdtempSync(join(tmpdir(), 'bcwimg-'))}`,
  '--hide-scrollbars', '--no-first-run', '--no-default-browser-check', '--force-color-profile=srgb', 'about:blank'], { stdio: 'ignore' });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let target;
for (let i = 0; i < 100 && !target; i++) {
  try { target = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === 'page'); } catch {}
  if (!target) await sleep(150);
}
const ws = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((r) => ws.addEventListener('open', r));
let id = 0; const pending = new Map();
ws.addEventListener('message', (e) => { const m = JSON.parse(e.data); if (m.id) { pending.get(m.id)?.(m); pending.delete(m.id); } else if (m.method === 'Runtime.exceptionThrown') console.error(m.params.exceptionDetails.exception?.description ?? m.params.exceptionDetails.text); });
const send = (method, params = {}) => new Promise((r) => { const i = ++id; pending.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
await send('Page.enable'); await send('Runtime.enable');

/** PNG RGBA o RGB a 8 bit → PNG RGB senza canale alfa (App Store Connect rifiuta l'alfa). `alpha` lo tiene. */
function opaque(png) {
  let at = 8; const idat = []; let w, h, kind;
  while (at < png.length) { const n = png.readUInt32BE(at), type = png.toString('latin1', at + 4, at + 8), data = png.subarray(at + 8, at + 8 + n);
    if (type === 'IHDR') { w = data.readUInt32BE(0); h = data.readUInt32BE(4); kind = data[9]; } if (type === 'IDAT') idat.push(data); at += n + 12; }
  if (kind === 2) return png;
  const raw = inflateSync(Buffer.concat(idat)), line = w * 4, rgb = Buffer.alloc((w * 3 + 1) * h); let prev = Buffer.alloc(line);
  let last = Buffer.alloc(w * 3);
  for (let y = 0; y < h; y++) {
    const f = raw[y * (line + 1)], row = Buffer.from(raw.subarray(y * (line + 1) + 1, (y + 1) * (line + 1)));
    for (let i = 0; i < line; i++) { const a = i > 3 ? row[i - 4] : 0, b = prev[i], c = i > 3 ? prev[i - 4] : 0; let p = 0;
      if (f === 1) p = a; else if (f === 2) p = b; else if (f === 3) p = (a + b) >> 1;
      else if (f === 4) { const q = a + b - c, x = Math.abs(q - a), z = Math.abs(q - b), v = Math.abs(q - c); p = x <= z && x <= v ? a : z <= v ? b : c; }
      row[i] = row[i] + p; }
    prev = row; const cur = Buffer.alloc(w * 3); for (let x = 0; x < w; x++) { cur[x * 3] = row[x * 4]; cur[x * 3 + 1] = row[x * 4 + 1]; cur[x * 3 + 2] = row[x * 4 + 2]; }
    const o = y * (w * 3 + 1); rgb[o] = 4;
    for (let i = 0; i < w * 3; i++) { const a = i > 2 ? cur[i - 3] : 0, b = last[i], c = i > 2 ? last[i - 3] : 0, q = a + b - c, x = Math.abs(q - a), z = Math.abs(q - b), v = Math.abs(q - c);
      rgb[o + 1 + i] = cur[i] - (x <= z && x <= v ? a : z <= v ? b : c); }
    last = cur; }
  const table = opaque.table ??= Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n >>> 0; });
  const crc = (b) => { let c = 0xffffffff; for (const v of b) c = table[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
  const chunk = (t, d) => { const b = Buffer.concat([Buffer.from(t, 'latin1'), d]), o = Buffer.alloc(b.length + 8); o.writeUInt32BE(d.length, 0); b.copy(o, 4); o.writeUInt32BE(crc(b), b.length + 4); return o; };
  const head = Buffer.alloc(13); head.writeUInt32BE(w, 0); head.writeUInt32BE(h, 4); head[8] = 8; head[9] = 2;
  return Buffer.concat([png.subarray(0, 8), chunk('IHDR', head), chunk('sRGB', Buffer.from([0])), chunk('IDAT', deflateSync(rgb, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

for (const { file, id: page, size: [w, h], scale, alpha } of jobs) {
  await send('Emulation.setDeviceMetricsOverride', { width: w / scale, height: h / scale, deviceScaleFactor: scale, mobile: false });
  if (alpha) await send('Emulation.setDefaultBackgroundColorOverride', { color: { r: 0, g: 0, b: 0, a: 0 } });
  await send('Page.navigate', { url: `${base}/pagine.html?${Date.now()}#${page}` });
  for (let i = 0; i < 100; i++) { const { result } = await send('Runtime.evaluate', { expression: 'window.ready === true' }); if (result.result?.value) break; await sleep(100); if (i === 99) console.error('non pronta', page); }
  const shot = await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: false });
  const png = Buffer.from(shot.result.data, 'base64'); const path = join(out, file);
  mkdirSync(dirname(path), { recursive: true }); writeFileSync(path, alpha ? png : opaque(png));
  if (alpha) await send('Emulation.setDefaultBackgroundColorOverride', {});
  console.log('OK', file, `${png.readUInt32BE(16)}×${png.readUInt32BE(20)}`);
}
ws.close(); chrome.kill(); server.close(); process.exit(0);
