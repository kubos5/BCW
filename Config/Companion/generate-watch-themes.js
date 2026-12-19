// Genera BCWCompanion/Resources/WatchThemes.json: i ruoli scuri di Material 3 di ogni tema proposto in
// Aspetto (10 colori d'accento × 7 stili × 3 contrasti), con gli stessi script dell'app per iPhone. Apple
// Watch non ha JavaScriptCore, quindi BCW Companion li legge già calcolati. Da rifare se cambiano i temi:
//   node Config/Companion/generate-watch-themes.js BCW/Resources/Scripts | python3 -c "import json,sys; \
//     json.dump(json.load(sys.stdin), open('BCWCompanion/Resources/WatchThemes.json','w'), separators=(',',':'), sort_keys=True)"
const fs = require('fs');
const dir = process.argv[2];
let lib = fs.readFileSync(dir + '/material-color-utilities.js', 'utf8');
const idx = lib.lastIndexOf('export{');
const end = lib.indexOf('}', idx);
const names = lib.slice(idx + 7, end).split(',').map(p => { const parts = p.split(' '); return parts.length === 3 ? `${parts[2]}:${parts[0]}` : `${p}:${p}`; });
lib = lib.slice(0, idx) + `var MCU={${names.join(',')}};` + lib.slice(end + 1);
const theme = fs.readFileSync(dir + '/bcw-theme.js', 'utf8');
const vm = require('vm');
const ctx = {}; vm.createContext(ctx);
vm.runInContext(lib, ctx); vm.runInContext(theme, ctx);
const accents = ["#a23e2f","#c0661b","#9a7b12","#2f7d55","#1f7a80","#2f6db5","#5b5bb0","#8a4fb0","#b8456f","#5f6b7a"];
const styles = ["tonalSpot","vibrant","expressive","fidelity","neutral","rainbow","fruitSalad"];
const contrasts = ["standard","medium","high"];
const out = {};
for (const a of accents) for (const s of styles) for (const c of contrasts) {
  const r = JSON.parse(vm.runInContext(`BCWTheme.build('${a}','${s}','${c}')`, ctx));
  out[`${a}|${s}|${c}`] = r.dark;
}
process.stdout.write(JSON.stringify(out));
