# Generatore delle immagini

Compone tutte le immagini di `Config/AppStore` con lo stile della landing page (bcw.kubos5.com): sfondo scuro con la luce viola,
titoli in Google Sans Flex, sotto il dispositivo con la sua cornice vera.

```bash
node Config/AppStore/Generatore/render.mjs Config/AppStore
```

Con un secondo argomento compone solo le immagini il cui nome lo contiene (per esempio `"iPad"` o `"6,9 pollici/02"`). Servono
Node 22 e Google Chrome. L'elenco dei file, con le misure, è in `immagini.json`; testi e composizioni sono in `pagine.js`.

## Cornici

iPhone, iPad e Apple Watch usano le cornici ufficiali di Apple (Apple Design Resources › Product Bezels,
https://developer.apple.com/design/resources/). La licenza permette di usarle nelle immagini, non di ridistribuire i file: non
sono nel repository (`cornici/` è ignorata da git) e vanno scaricate da lì, copiando questi PNG in `cornici/`:

- `iphone.png`: Bezel-iPhone-18.dmg, `iPhone 18 Pro Max - Silver - Portrait.png`
- `ipad.png`: Bezel-iPad-Pro-(M5).dmg, `iPad Pro (M5) 13" - Silver - Landscape.png`
- `watch.png`: Bezel-Apple-Watch-Series-11-2025.dmg, `Apple Watch S11 - 46mm - Aluminum Silver + Sport Band Purple Fog.png`

La posizione dello schermo in ogni file è in `base.css`: con un'altra cornice va misurata di nuovo. Niente ombre o riflessi
aggiunti alle cornici (regole di Apple).

## Angoli

Nelle immagini di iOS gli angoli sono supercerchi come quelli di iOS (`corner-shape: superellipse()` con la classe `apple`); in
quelle della versione web restano normali. Isola espansa, attività sulla schermata di blocco, widget e Dock hanno misure e raggi
presi dal simulatore dell'iPhone 18 Pro Max (sono in `pagine.js`).

## Catture

Stanno in `catture/` e vengono tutte dalla demo, con il colore `#6750A4`, il tema scuro e l'ora ferma a mercoledì 3 febbraio 2027,
09:41 (`strumenti/orologio.c`, caricato nell'app dal simulatore).

- iPhone e iPad: `strumenti/cattura.sh ios <udid> dashboard.png 8`, con gli argomenti della pagina (`-BCWTab grades`,
  `-BCWOpenPage bacheca`, `-BCWTab timetable -BCWTimetableDemo YES`; vedi CLAUDE.md). iPhone 18 Pro Max e iPad Pro 13" girato in
  orizzontale. La barra di stato dell'iPhone si imposta con `simctl status_bar … override`; quella dell'iPad la disegna il generatore.
- Widget e attività in diretta: ritagliati dalla galleria dell'app (`-BCWWidgetGallery YES`). Nella galleria l'attività
  comincia sempre da 20 minuti: per vederla alle 09:41 con la lezione dalle 09:00 l'app parte alle 09:20 e l'ora salta avanti dopo
  qualche secondo (`FAKE_JUMP` e `FAKE_JUMP_AFTER` di `orologio.c`).
- Icone del Dock: ritagliate dalla Home del simulatore.
- Apple Watch: `strumenti/cattura.sh watch <udid> adesso.png 9`, con Apple Watch da 46 mm. `WatchThemes.json` non ha ancora
  `#6750A4`: per le catture il tema è stato aggiunto a una copia dell'app già compilata. L'ora in alto la scrive watchOS e non si può
  cambiare: la riscrive `strumenti/ora-watch.swift` (`swiftc`, poi `ora-watch <in> <out> 09:41`).
- Web: `node strumenti/cattura-web.mjs <cartella di BCW-web> web.png 1440 900 2 2027-02-03T09:41:00+01:00`.

Le catture si salvano in WebP senza perdita: `cwebp -lossless -z 6 dashboard.png -o catture/iphone-dashboard.webp`.
