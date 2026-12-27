// webshot.mjs <cartella web> <out.png> <w> <h> <scala> <iso> : cattura di BCW per il web nella demo, con l'ora fissa.
import { spawn } from 'node:child_process'; import { createServer } from 'node:http'; import { mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os'; import { extname, join, normalize } from 'node:path';
const [root, out, w, h, scale, iso, hash = ''] = process.argv.slice(2);
const types = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.woff2': 'font/woff2', '.json': 'application/json', '.webmanifest': 'application/manifest+json' };
const server = createServer((q, r) => { let p = normalize(decodeURIComponent(new URL(q.url, 'http://x').pathname)); if (p.endsWith('/')) p += 'index.html';
  try { const d = readFileSync(join(root, p)); r.writeHead(200, { 'content-type': types[extname(p)] ?? 'application/octet-stream' }); r.end(d); } catch { r.writeHead(404); r.end(); } }).listen(0, '127.0.0.1');
await new Promise((r) => server.on('listening', r)); const base = `http://127.0.0.1:${server.address().port}/`;
const port = 9900 + Math.floor(Math.random() * 90), sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const chrome = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', ['--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${mkdtempSync(join(tmpdir(), 'bcwweb-'))}`, '--no-first-run', '--no-default-browser-check', '--force-color-profile=srgb', '--lang=it', 'about:blank'], { stdio: 'ignore' });
let t; for (let i = 0; i < 100 && !t; i++) { try { t = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((x) => x.type === 'page'); } catch {} if (!t) await sleep(150); }
const ws = new WebSocket(t.webSocketDebuggerUrl); await new Promise((r) => ws.addEventListener('open', r)); let n = 0; const wait = new Map();
ws.addEventListener('message', (e) => { const m = JSON.parse(e.data); if (m.id) { wait.get(m.id)?.(m); wait.delete(m.id); } else if (m.method === 'Runtime.exceptionThrown') console.error(m.params.exceptionDetails.exception?.description ?? m.params.exceptionDetails.text); });
const send = (method, params = {}) => new Promise((r) => { const i = ++n; wait.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
await send('Page.enable'); await send('Runtime.enable');
await send('Emulation.setTimezoneOverride', { timezoneId: 'Europe/Rome' }); await send('Emulation.setLocaleOverride', { locale: 'it-IT' });
await send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-color-scheme', value: 'dark' }] });
await send('Emulation.setDeviceMetricsOverride', { width: +w, height: +h, deviceScaleFactor: +scale, mobile: false });
const prefs = JSON.stringify({ accentColor: '#6750A4', colorScheme: 'dark' });
await send('Page.addScriptToEvaluateOnNewDocument', { source: `{ const D = Date, off = new D(${JSON.stringify(iso)}).getTime() - D.now(); window.Date = class extends D { constructor(...a) { if (a.length) super(...a); else super(D.now() + off); } static now() { return D.now() + off; } };
  localStorage.setItem('bcw.onboardingCompleted', '1'); localStorage.setItem('bcw.demoMode', 'true'); const p = JSON.parse(localStorage.getItem('bcw.preferences') || '{}'); localStorage.setItem('bcw.preferences', JSON.stringify({ ...p, ...${prefs} })); }` });
await send('Page.navigate', { url: base + hash }); await sleep(7000);
const s = await send('Page.captureScreenshot', { format: 'png' }); writeFileSync(out, Buffer.from(s.result.data, 'base64'));
ws.close(); chrome.kill(); server.close(); process.exit(0);
