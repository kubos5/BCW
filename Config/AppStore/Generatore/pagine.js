// Le pagine di BCW: ogni id di immagini.json ha qui la sua composizione.
import { light, wave } from './kit.js';

const statusIcons = `<svg viewBox="0 0 78 14" fill="#fff"><rect x="0" y="8.500" width="3.200" height="4.500" rx="1"/><rect x="4.900" y="6" width="3.200" height="7" rx="1"/><rect x="9.800" y="3.300" width="3.200" height="9.700" rx="1"/><rect x="14.700" y=".5" width="3.200" height="12.500" rx="1"/><path d="M32.400 3.200c2.400 0 4.600.9 6.300 2.500.1.100.3.100.4 0l1.200-1.200c.1-.1.1-.3 0-.4a11.600 11.600 0 0 0-15.800 0c-.1.100-.1.300 0 .4l1.200 1.200c.1.100.3.100.4 0a9.100 9.100 0 0 1 6.300-2.500Zm0 4c1.300 0 2.600.5 3.600 1.400.1.100.3.100.4 0l1.200-1.200c.1-.1.1-.3 0-.4a7.600 7.600 0 0 0-10.400 0c-.1.100-.1.300 0 .4l1.200 1.200c.1.100.3.100.4 0 1-.9 2.300-1.400 3.600-1.400Zm2.400 2.700c.1.100.1.300 0 .4l-2.200 2.200c-.1.100-.3.100-.4 0L30 10.300c-.1-.1-.1-.3 0-.4a3.700 3.700 0 0 1 4.800 0Z"/><rect x="47.500" y=".5" width="25" height="13" rx="4.200" fill="none" stroke="#fff" stroke-opacity=".4"/><rect x="49" y="2" width="22" height="10" rx="2.800"/><path d="M74 4.800v4.400c.9-.4 1.500-1.200 1.500-2.200S74.900 5.200 74 4.800Z" opacity=".5"/></svg>`;
/** Il marchio (scritta e barra), con il riquadro stretto attorno. */
const INK = 'M-302.01 63.40Q-316.72 63.40 -327.32 52.80Q-337.92 42.20 -337.92 27.49L-337.92 -112.10Q-337.92 -126.81 -327.32 -137.36Q-316.72 -147.91 -302.01 -147.91L-229.65 -147.91Q-200.93 -147.91 -184.40 -132.89Q-167.87 -117.86 -167.72 -94.49L-167.72 -94.49Q-167.72 -76.00 -176.11 -63.87Q-184.50 -51.75 -199.30 -45.90L-199.30 -45.90Q-180.51 -41.17 -170.72 -28.06Q-160.93 -14.95 -160.93 4.33L-160.93 4.33Q-160.93 29.02 -177.86 46.21Q-194.78 63.40 -224.44 63.40ZM-272.69 17.26L-246.97 17.26Q-236.88 17.26 -230.46 11.46Q-224.05 5.65 -224.05 -3.69L-224.05 -3.69Q-224.05 -12.89 -230.64 -18.40Q-237.23 -23.91 -247.71 -23.91L-285.09 -23.91L-285.09 -61.59L-250.76 -61.59Q-240.97 -61.59 -235.21 -67.34Q-229.46 -73.10 -229.46 -81.61L-229.46 -81.61Q-229.46 -90.61 -235.48 -96.09Q-241.51 -101.58 -252.18 -101.58L-272.69 -101.58ZM-44.13 66.60Q-92.92 66.60 -125.45 35.66Q-157.98 4.72 -157.98 -42.40L-157.98 -42.40Q-157.98 -89.66 -125.40 -120.41Q-92.82 -151.16 -44.56 -151.16Q-30.04 -151.16 -16.88 -148.11Q-3.73 -145.06 5.84 -140.22Q15.41 -135.37 21.85 -129.27Q33.41 -119.24 34.84 -105.27Q36.27 -91.30 27.90 -82.44L27.90 -82.44Q18.95 -73.19 7.93 -72.60Q-3.09 -72.01 -12.28 -78.51Q-16.42 -82.29 -21.26 -84.85Q-26.11 -87.41 -31.12 -88.76Q-36.14 -90.12 -42.75 -90.12Q-62.95 -90.12 -76.77 -76.96Q-90.59 -63.80 -90.59 -42.58L-90.59 -42.58Q-90.59 -21.29 -76.79 -7.91Q-63.00 5.46 -43.47 5.46Q-36.93 5.46 -31.64 3.93Q-26.35 2.41 -21.68 -0.27Q-17.01 -2.95 -13.76 -6.15Q-3.78 -14.66 7.29 -14.66Q18.36 -14.66 27.66 -6.05L27.66 -6.05Q36.96 2.56 36.66 15.96Q36.37 29.36 27.61 39.06Q19.74 47.81 9.06 54.01Q-1.61 60.21 -14.91 63.40Q-28.21 66.60 -44.13 66.60ZM122.00 67.88Q109.85 67.88 99.89 59.72Q89.93 51.55 86.34 40.19L39.32 -112.15Q34.35 -127.84 43.64 -139.50Q52.94 -151.16 68.44 -151.16L68.44 -151.16Q79.75 -151.16 87.42 -144.32Q95.10 -137.48 98.10 -128.29L125.50 -36.26L129.02 -25.19L129.14 -25.19L132.19 -36.35L158.16 -127.11Q161.26 -138.22 169.72 -144.59Q178.18 -150.96 189.69 -150.96L189.69 -150.96Q202.08 -150.96 210.69 -144.35Q219.30 -137.73 222.20 -126.12L246.50 -36.55L249.04 -25.88L249.11 -25.88L252.36 -36.55L278.92 -128.29Q281.53 -137.39 288.85 -144.22Q296.18 -151.06 307.30 -151.06L307.30 -151.06Q322.99 -151.06 331.99 -139.95Q341.00 -128.83 336.32 -113.92L288.56 40.24Q284.97 51.60 275.06 59.74Q265.15 67.88 252.01 67.88L252.01 67.88Q240.06 67.88 229.97 59.89Q219.89 51.89 216.69 40.97L188.90 -54.35L187.25 -61.93L187.18 -61.93L185.31 -54.40L157.57 40.78Q154.37 51.80 144.24 59.84Q134.10 67.88 122.00 67.88Z';
const BAR = 'M162.33 174.08L162.33 174.08C162.33 186.31 152.42 196.22 140.19 196.22L-140.19 196.22C-152.42 196.22 -162.33 186.31 -162.33 174.08L-162.33 174.08C-162.33 161.86 -152.42 151.95 -140.19 151.95L140.19 151.95C152.42 151.95 162.33 161.86 162.33 174.08Z';
const logo = (w, extra = '') => `<svg class="logo" viewBox="-338 -152 676 349" style="width:${w}px;${extra}"><path fill="#fff" d="${INK}"/><path fill="#d0bcff" d="${BAR}"/></svg>`;
const shot = (n) => `catture/${n}`;
const phone = (img, w, extra = '') => `<div class="device phone" style="--w:${w}px;${extra}"><div class="screen"><img src="${shot(img)}"></div></div>`;
const tablet = (img, w, bar = '#1b181f') => `<div class="device tablet" style="--w:${w}px;--bar:${bar}"><div class="screen"><div class="ipad-bar"><b>09:41</b><span>mer 3 feb</span><svg viewBox="18 0 58 14" fill="#fff">${statusIcons.replace(/^<svg[^>]*>|<\/svg>$/g, '')}</svg></div><img src="${shot(img)}"></div></div>`;
const watch = (img, w, extra = '') => `<div class="device watch" style="--w:${w}px;${extra}"><div class="screen"><img src="${shot(img)}"></div></div>`;
const title = (a, b, cls = '') => `<h2 class="center ${cls}">${a}<br>${b}</h2>`;
const TABS = ['Oggi', 'Voti', 'Orario', 'Bacheca', 'Widget'];
const tabs = (on) => `<div class="group">${TABS.map((t) => `<span class="${t === on ? 'on' : ''}">${t}</span>`).join('')}</div>`;
const check = '<svg viewBox="0 0 24 24"><path d="m5.500 12.500 4.500 4.500 9-10" fill="none" stroke="#2b2930" stroke-width="3.200" stroke-linecap="round" stroke-linejoin="round"/></svg>';
const COLORS = ['#cfbdfe', '#a5c8ff', '#80d4da', '#92d5ab', '#e3c36c', '#ffb786', '#ffb4a7', '#ffb1c6'];
const swatches = (size = 60, on = 0, extra = '') => `<div class="swatches" style="${extra}">${COLORS.map((c, i) => `<span class="swatch${i === on ? ' on' : ''}" style="background:${c};${size !== 60 ? `width:${size}px;height:${size}px;border-radius:${i === on ? size * .3 : size / 2}px` : ''}">${i === on ? check : ''}</span>`).join('')}</div>`;

/** Un widget vero (catture a 3 px per punto) in punti dello schermo da 440. */
const widget = (name, x, y, w, h, r = 26) => `<div class="widget" style="left:calc(var(--pt)*${x});top:calc(var(--pt)*${y});width:calc(var(--pt)*${w});height:calc(var(--pt)*${h});border-radius:calc(var(--pt)*${r});overflow:hidden"><img src="${shot(name)}"></div>`;
const statusBar = (time) => `<div class="bar"><b>${time}</b>${statusIcons}</div>`;

const homeScreen = (w) => `<div class="device phone" style="--w:${w}px"><div class="screen live"><canvas class="wall" data-light='{"time":3,"scroll":0.1}'></canvas>${statusBar('09:41')}
  ${widget('widget-orario-m.png', 26, 74, 388, 181.8, 27)}
  ${widget('widget-adesso.png', 26, 276, 183.5, 183.5, 27)}${widget('widget-media.png', 230.5, 276, 183.5, 183.5, 27)}
  ${widget('widget-agenda-l.png', 26, 480, 388, 404.6, 27)}</div></div>`;
const lockScreen = (w) => `<div class="device phone" style="--w:${w}px"><div class="screen live"><canvas class="wall" data-light='{"time":6,"scroll":0.35}'></canvas>
  <div class="clock"><small>Mercoledì 3 febbraio</small><b>9:41</b></div></div></div>`;

/** La stessa schermata in cinque colori, a fasce oblique. */
const BANDS = ['verde', 'blu', 'viola', 'rosa', 'arancio'];
const slices = (kind, w, from, lean = 9) => {
  const cut = (i) => (i <= 0 ? -20 : i >= BANDS.length ? 120 : i * 100 / BANDS.length);
  return `<div class="device ${kind}" style="--w:${w}px"><div class="screen" data-clock="09:41   Mer 3 feb">${BANDS.map((n, i) => `<img src="${shot(`${from}-orario-${n}.webp`)}" style="${i ? 'position:absolute;inset:0;' : ''}clip-path:polygon(${cut(i) + lean}% 0,${cut(i + 1) + lean}% 0,${cut(i + 1) - lean}% 100%,${cut(i) - lean}% 100%)">`).join('')}</div></div>`;
};

const iphone = (html, options = {}) => ({ base: 440, cls: 'iphone', light: options, html });
const panelSlide = (a, b, tab, img, options) => iphone(`${title(a, b)}${tabs(tab)}<div class="stage panel">${phone(img, 336)}</div>`, options);

const ipad = (head, img, options) => ({ base: 1376, cls: 'ipad', light: options, html: `${head}${tablet(img, 1216)}` });

const awatch = (head, img, options) => ({ base: 208, cls: 'awatch', light: options, html: `<h2 class="center">${head}</h2><div style="left:12px;top:46px">${watch(img, 184)}</div>` });

export const pages = {
  'iphone-registro': iphone(`${title('Il registro,', 'migliorato.')}<p class="center sub">Compiti, verifiche ed eventi di domani, appena apri l'app.</p>
    <div style="left:44px;top:304px">${phone('iphone-dashboard.webp', 352)}</div>`, { time: 0 }),
  'iphone-voti': panelSlide('Le medie', 'che ti servono.', 'Voti', 'iphone-voti.webp', { time: 4, scroll: .5, power: .8 }),
  'iphone-prendessi': iphone(`<h2 class="center">E se prendessi<br>un <span class="accent">9</span>?</h2>
    <div class="slider" style="left:28px;right:28px;top:226px"><i class="done"></i><i class="rest"></i><i class="handle"></i></div>
    <p class="big center" style="top:328px;font-size:112px;line-height:1">7,08</p>
    <p class="center sub" style="top:452px">Scopri come cambia la media</p>
    <div class="shadow" style="left:20px;top:516px;width:400px;border-radius:40px;overflow:hidden"><img src="${shot('scheda-prendessi.png')}" style="width:100%"></div>`, { time: 9, scroll: .15 }),
  'iphone-orario': panelSlide("L'orario", 'si scrive da sé.', 'Orario', 'iphone-orario.webp', { time: 14, scroll: .6, power: .8 }),
  'iphone-diretta': iphone(`<div style="left:20px;top:18px;width:400px;border-radius:62px;overflow:hidden"><img src="${shot('isola-estesa.png')}" style="width:100%"></div>
    <h2 class="center" style="top:226px">La lezione,<br>in diretta.</h2>
    <div style="left:50px;top:372px">${lockScreen(340)}</div>
    <div class="shadow" style="left:18px;top:706px;width:404px;border-radius:28px;overflow:hidden"><img src="${shot('diretta-blocco.png')}" style="width:100%"></div>`, { time: 6, scroll: .1 }),
  'iphone-widget': iphone(`${title('La giornata', 'sulla Home.')}${tabs('Widget')}<div style="left:36px;top:296px">${homeScreen(368)}</div>`, { time: 18, scroll: .4 }),
  'iphone-studiare': iphone(`${title('Sai già', 'cosa studiare.')}<p class="center sub">Argomenti, compiti e materiale della prossima verifica, tutti insieme.</p>
    <div style="left:44px;top:304px">${phone('iphone-studiare.webp', 352)}</div>`, { time: 22, scroll: .2 }),
  'iphone-bacheca': panelSlide('Letto,', 'e firmato.', 'Bacheca', 'iphone-bacheca.webp', { time: 27, scroll: .55, power: .8 }),
  'iphone-colore': iphone(`${title('Il colore,', 'lo scegli tu.')}${swatches(40, 0, 'left:0;right:0;top:218px;gap:9px')}
    <div style="left:44px;top:304px">${slices('phone', 352, 'iphone')}</div>`, { time: 31, scroll: .2 }),

  // iPad, in orizzontale
  'ipad-registro': ipad(title('Il registro,', 'migliorato.'), 'ipad-dashboard.webp', { time: 0 }),
  'ipad-orario': ipad(title('Tutta la settimana,', 'davanti a te.'), 'ipad-orario.webp', { time: 9, scroll: .1 }),
  'ipad-voti': ipad(title('Le medie', 'che ti servono.'), 'ipad-voti.webp', { time: 4, scroll: .3 }),
  'ipad-studiare': ipad(title('Sai già', 'cosa studiare.'), 'ipad-piano.webp', { time: 22, scroll: .15 }),
  'ipad-bacheca': ipad(title('Letto,', 'e firmato.'), 'ipad-bacheca.webp', { time: 14, scroll: .25 }),
  'ipad-colore': ipad(title('Il colore,', 'lo scegli tu.'), 'ipad-aspetto.webp', { time: 31, scroll: .2 }),

  // Apple Watch e BCW Companion
  'watch-adesso': awatch('La lezione, ora.', 'watch-adesso.webp', { time: 0 }),
  'watch-orario': awatch("L'orario, sempre.", 'watch-orario2.webp', { time: 9 }),
  'watch-compiti': awatch('Compiti, fatti.', 'watch-agenda.webp', { time: 18 }),
  'watch-voti': awatch('Le medie, subito.', 'watch-grades.webp', { time: 27 }),
  'watch-anno': awatch("L'anno, a metà.", 'watch-calendario.webp', { time: 36 }),
  'iphone-polso': iphone(`${title('Anche', 'al polso.')}<p class="center sub">BCW Companion porta orario, compiti e voti su Apple Watch.</p>
    <div style="left:26px;top:292px">${watch('watch-adesso.webp', 268)}</div>
    <div style="left:146px;top:622px">${watch('watch-grades.webp', 268)}</div>`, { time: 36, scroll: .2 }),

  // Marchio
  'icona': { base: 1024, light: { time: 0 }, html: logo(676, 'left:174px;top:360px') },
  'icona-piatta': { base: 1024, light: { power: 0, time: 0 }, html: logo(676, 'left:174px;top:360px') },
  'icona-tonda': { base: 1024, html: `<div style="inset:0;border-radius:230px;overflow:hidden"><canvas class="light" data-light='{"time":0}' style="position:absolute;width:100%;height:100%"></canvas>${logo(676, 'position:absolute;left:174px;top:360px')}</div>`, clear: true },
  'plus': { base: 1024, light: { time: 5, scroll: .1 }, html: `<p class="brand" style="left:0;right:0;top:386px;text-align:center;font-size:252px;white-space:nowrap">BCW<span class="accent" style="margin-left:.03em">+</span></p>` },
  'header': { base: 1920, light: { time: 0 }, html: logo(600, 'left:660px;top:256px') },
  'ricerca': { base: 1920, light: { time: 0 }, html: `<h2 class="center" style="top:388px;font-size:156px">Il registro,<br>migliorato.</h2>
    <div style="left:330px;top:850px">${phone('iphone-voti.webp', 400)}</div><div style="left:1190px;top:850px">${phone('iphone-orario.webp', 400)}</div>
    <div style="left:745px;top:770px"><div class="shadow" style="border-radius:68px">${phone('iphone-dashboard.webp', 430)}</div></div>` },
  'universale': { base: 2622, light: { time: 0 }, html: `<h2 class="center" style="top:336px;font-size:106px">Il registro,<br>migliorato.</h2>
    <div style="left:631px;top:640px">${tablet('ipad-dashboard.webp', 1360)}</div>
    <div class="shadow" style="left:486px;top:800px;border-radius:62px">${phone('iphone-voti.webp', 390)}</div>
    <div style="left:1790px;top:960px"><div class="shadow" style="border-radius:117px">${watch('watch-adesso.webp', 390)}</div></div>` },
  'evento-scheda': { base: 1920, light: { time: 0 }, html: `<h2 style="left:150px;top:300px;font-size:132px">Ora,<br>anche<br>al polso.</h2>
    <div style="left:1060px;top:130px">${watch('watch-adesso.webp', 560)}</div>` },
  'evento-dettagli': { base: 1080, light: { time: 0 }, html: `<h2 class="center" style="top:170px;font-size:132px">Ora, anche<br>al polso.</h2>
    <div style="left:240px;top:560px">${watch('watch-adesso.webp', 600)}</div>` },

  'revisione': { base: 440, html: `<img src="${shot('iphone-paywall.webp')}" style="inset:0;width:100%">` },

  // Repository e anteprime
  'banner-ios': { base: 1920, light: { time: 0 }, html: `<h2 style="left:120px;top:104px;font-size:104px">Il registro,<br>migliorato.</h2>
    <p class="sub" style="left:124px;top:346px;font-size:30px;text-wrap:nowrap">Per iPhone, iPad e Apple Watch.</p>
    <div style="left:1000px;top:70px">${tablet('ipad-dashboard.webp', 760)}</div>
    <div class="shadow" style="left:900px;top:130px;border-radius:38px">${phone('iphone-voti.webp', 240)}</div>
    <div style="left:1610px;top:190px">${watch('watch-adesso.webp', 220)}</div>` },
  'banner-web': { base: 1920, light: { time: 0 }, html: `<h2 style="left:120px;top:104px;font-size:104px">Il registro,<br>nel browser.</h2>
    <p class="sub" style="left:124px;top:346px;font-size:30px;text-wrap:nowrap">Nulla da installare.</p>
    <div class="window" style="left:930px;top:70px;width:880px"><img src="${shot('web.webp')}"></div>` },
  'social-ios': { base: 1280, light: { time: 0 }, html: `<h2 class="center" style="top:104px;font-size:104px">Il registro,<br>migliorato.</h2>
    <div style="left:300px;top:380px">${tablet('ipad-dashboard.webp', 680)}</div>
    <div class="shadow" style="left:216px;top:420px;border-radius:32px">${phone('iphone-voti.webp', 200)}</div>
    <div style="left:880px;top:440px">${watch('watch-adesso.webp', 190)}</div>` },
  'social-web': { base: 1280, light: { time: 0 }, html: `<h2 class="center" style="top:104px;font-size:104px">Il registro,<br>nel browser.</h2>
    <div class="window" style="left:200px;top:380px;width:880px"><img src="${shot('web.webp')}"></div>` },
};

const id = location.hash.slice(1);
const page = pages[id];
if (!page) throw new Error('Pagina sconosciuta: ' + id);
const zoom = innerWidth / page.base;
const art = document.createElement('div');
art.className = `art ${page.cls ?? ''}`;
art.style.cssText = `width:${page.base}px;height:${innerHeight / zoom}px;zoom:${zoom}`;
if (page.clear) { art.style.background = 'none'; document.documentElement.style.background = document.body.style.background = 'none'; }
art.innerHTML = (page.light ? '<canvas class="light"></canvas>' : '') + page.html;
document.body.append(art);
await document.fonts.load('820 40px "Google Sans Flex"'); await document.fonts.ready;
await Promise.all([...document.images].map((i) => i.decode()));
if (page.light) light(art.querySelector('canvas.light'), page.light);
for (const c of art.querySelectorAll('canvas[data-light]')) light(c, JSON.parse(c.dataset.light));
for (const s of art.querySelectorAll('svg[data-wave]')) wave(s, +s.dataset.wave);
page.after?.(art);
await new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)));
window.ready = true;
