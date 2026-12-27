# Generatore delle immagini

Compone tutte le immagini di `Config/AppStore` con lo stile della landing page (bcw.kubos5.com): sfondo scuro con la luce viola,
titoli in Google Sans Flex, gruppo di pulsanti, pannelli, telefono, tablet e orologio disegnati in CSS.

```bash
node Config/AppStore/Generatore/render.mjs Config/AppStore
```

Con un secondo argomento compone solo le immagini il cui nome lo contiene (per esempio `"iPad"` o `"6,9 pollici/02"`). Servono
Node 22 e Google Chrome. L'elenco dei file, con le misure, è in `immagini.json`; testi e composizioni sono in `pagine.js`.

## Catture

Stanno in `catture/` e vengono tutte dalla demo, con il colore `#6750A4`, il tema scuro e l'ora ferma a mercoledì 3 febbraio 2027,
09:41 (`strumenti/orologio.c`, caricato nell'app dal simulatore).

- iPhone e iPad: `strumenti/cattura.sh ios <udid> dashboard.png 8`, con gli argomenti della pagina (`-BCWTab grades`,
  `-BCWOpenPage bacheca`, `-BCWTab timetable -BCWTimetableDemo YES`; vedi CLAUDE.md). iPhone 18 Pro Max e iPad Pro 13" girato in
  orizzontale. La barra di stato dell'iPhone si imposta con `simctl status_bar … override`; quella dell'iPad la disegna il generatore.
- Widget e attività in diretta: ritagliati dalla galleria dell'app (`-BCWWidgetGallery YES`). Nella galleria l'attività
  comincia sempre da 20 minuti: per vederla alle 09:41 con la lezione dalle 09:00 l'app parte alle 09:20 e l'ora salta avanti dopo
  qualche secondo (`FAKE_JUMP` e `FAKE_JUMP_AFTER` di `orologio.c`).
- Apple Watch: `strumenti/cattura.sh watch <udid> adesso.png 9`, con Apple Watch da 46 mm. `WatchThemes.json` non ha ancora
  `#6750A4`: per le catture il tema è stato aggiunto a una copia dell'app già compilata. L'ora in alto la scrive watchOS e non si può
  cambiare: la riscrive `strumenti/ora-watch.swift` (`swiftc`, poi `ora-watch <in> <out> 09:41`).
- Web: `node strumenti/cattura-web.mjs <cartella di BCW-web> web.png 1440 900 2 2027-02-03T09:41:00+01:00`.

Le catture si salvano in WebP senza perdita: `cwebp -lossless -z 6 dashboard.png -o catture/iphone-dashboard.webp`.
