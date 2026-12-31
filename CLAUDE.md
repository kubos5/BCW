# CLAUDE.md — BCW (Better ClasseViVa)

Contesto del progetto per Claude Code. Rispondi all'utente in **italiano**.

## Cos'è
App nativa per iPhone e iPad (SwiftUI, iOS 26+, Xcode 26) per il registro elettronico **Classeviva** di Spaggiari.
Nome: **BCW** = Better ClasseViVa (W al posto di VV). Ispirata a https://github.com/Gabboxl/ClassevivaPCTO (client Windows).

## Requisiti dell'utente (da rispettare)
- **Dashboard**: lista *o* vista calendario dei prossimi compiti ed eventi; si apre di default sul **giorno dopo**.
  Mostra assenze/ritardi/uscite anticipate se presenti; per i **giorni passati** mostra anche le **lezioni**
  del giorno, in una sezione separata da compiti ed eventi.
- **Voti**: media generale + medie dei singoli periodi (trimestre/pentamestre, quadrimestri…); sotto, lista
  degli ultimi voti con info rilevanti, **espandibile** e **filtrabile per materia e periodo**. Oltre al voto necessario
  per un obiettivo (`GoalCalculator`), "E se prendessi…" (`GradeSimulator`, 3.3) mostra come cambierebbero media della
  materia e generale con uno o più voti ipotetici (`HypotheticalGrade`, `GradeBook.adding`; non si salvano); nei Voti,
  comprimibile, si sceglie la materia di ogni voto tra tutte quelle dell'anno (`model.subjects`, anche senza voti, più
  quelle che compaiono solo nei voti; richiesta dell'utente). Il campo della materia prende il resto della riga e va a
  capo su due righe (`SelectButton(expands:lineLimit:)`): prima l'etichetta "Materia" veniva schiacciata lettera per
  lettera. Lo spazio tra intestazione e modulo sta dentro `CollapsibleContent`: da chiusa la card ha lo stesso margine
  sopra e sotto (prima lo spazio del `VStack` restava sotto l'intestazione).
  Nella pagina di una materia (4.0, richiesta dell'utente) "Obiettivo" (`GoalCalculator`) ed "E se prendessi…" sono
  comprimibili, chiusi all'inizio, e collegati (`SubjectGradeTools`: due card a 2 punti, angoli ampi all'esterno e
  `radii.xs` all'interno, `connectedCard`); da chiuso il sottotitolo di "Obiettivo" riassume il risultato.
- **Orario** (scheda tra Dashboard e Voti): orario settimanale dell'utente in tre viste (Lista, Calendario,
  Giorno), con note/file/verifiche per giorno o ricorrenza, verifiche automatiche da Classeviva (nascondibili),
  modifiche estese agli eventi con lo stesso nome, gruppi di eventi uguali accostati, eventi contemporanei
  affiancati, intervalli in primo piano, colori e
  palette (anche su una serie di eventi di una giornata), bozza generata dalle lezioni con anteprima,
  backup esportabile/importabile (due conferme) e sincronizzazione con l'account BCW. La scheda si può nascondere
  (Impostazioni › Orario).
  "Modifica orario" (menu del pulsante d'azione flottante) apre la modifica grafica, sempre nella vista Giorno: spostare e
  ridimensionare gli eventi, doppio tocco per crearli, tocco per l'editor. Lì si sceglie l'allineamento, che vale
  per tutto l'orario (non solo per il trascinamento): automatico = eventi da 30/60 minuti alla mezz'ora (anche gli
  orari inseriti a mano), libero = qualsiasi orario. Passando a automatico con eventi non allineati serve una
  conferma, poi vengono allineati (quelli più lunghi di un'ora divisi in eventi uguali di seguito). Nella barra degli
  strumenti di quella modalità "Sposta gli orari" (`TimetableShiftSheet`) sposta insieme alcuni o tutti gli eventi di un
  numero di minuti (vedi "Spostare gli orari").
- **Tu**: overview account + tutte le altre funzioni: bacheca, scrutini, assenze e ritardi, note disciplinari e
  annotazioni, file docenti (cartelle, filtrabili per docente), anno precedente, funzioni minori.
- **UI**: stile **Material 3 Expressive** come la versione web (https://kubos5.github.io/BCW-web, stesso layout,
  stessi colori e font Google Sans Flex, stessa pagina Aspetto), ma sempre SwiftUI nativo; forme con **supercerchi**
  (angoli continui); feedback aptico su iOS. In Impostazioni › Aspetto c'è "Liquid Glass: sì/no": con "no" tutto è
  come sul web; con "sì" barra di navigazione, barra delle schede e pulsanti dei menu sono quelli di sistema in vetro.
  L'utente gradisce funzioni extra utili.
- **UX** (scelta dell'utente, ottobre 2026): non più quella dell'app originale ma quella di una vera app M3 Expressive,
  con le stesse funzioni e le stesse quattro schede (Dashboard, Orario, Voti, Tu). Senza Liquid Glass la ricerca è
  una barra in cima alla Dashboard (con vista e avatar dell'account) che si allarga nella pagina di ricerca; con
  Liquid Glass resta la scheda Cerca di sistema. Giorno in grande con chip di stato (Dashboard e Orario), sezioni
  segmentate, "Nei prossimi giorni" come la vista Programma di Google Calendar, menu del FAB nell'Orario, barra degli
  strumenti flottante vivace in modifica (al posto della barra delle schede), media in primo piano con i periodi in un
  gruppo di pulsanti collegati e schede Material nei Voti, profilo centrato e statistiche collegate in Tu (le
  Impostazioni si aprono solo dall'ingranaggio in alto). Calendari come il selettore della data di Material 3,
  settimana dell'Orario come gruppo di pulsanti. Elenchi delle pagine secondarie in liste segmentate (niente card con
  separatori).

## Stato attuale
- Il progetto compila e gira sul simulatore. Se dopo una build riuscita l'app non cambia, controllare la data di
  `BCW.app/BCW.debug.dylib` in DerivedData: a volte xcodebuild compila ma non ricollega più (nessun passo `Ld`);
  `clean build` lo risolve. `xcode-select` punta ai Command Line Tools, quindi per compilare da
  terminale serve `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`:
  `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project BCW.xcodeproj -scheme BCW -destination 'platform=iOS Simulator,name=iPhone 17' build`
- macOS non è più supportato in modo nativo (scelta dell'utente, ottobre 2026): niente codice, impostazioni o
  `#if os(macOS)` per il Mac.
- Per provare le modifiche visive usare "Prova la demo" (`DemoServer.swift`). Si avvia anche con l'argomento
  `-demoMode YES`.
- Argomenti di avvio per le prove (solo DEBUG, con `simctl launch … <argomenti>`): `-BCWVariant appStore|github` fa da
  build dell'App Store (o GitHub) con qualsiasi schema, `-BCWPlus locked|unlocked` forza BCW+ (non salvato),
  `-BCWPlusSimulate YES` simula acquisto e ripristino senza StoreKit (salva l'acquisto in `plusPurchased`),
  `-BCWPaywall YES` apre la schermata di BCW+ (con `-BCWVariant appStore`), `-BCWReleaseNotes YES` mostra le note di rilascio come dopo un aggiornamento (anche di una release più vecchia),
  `-BCWInstalledVersion 3.3` finge quella versione installata (per l'avviso della versione nuova; resta in
  `lastRunVersion`, da togliere dopo), `-BCWTab timetable|grades|you|search`
  apre una scheda, `-BCWLiquidGlass YES|NO` (resta salvato), `-BCWAccent #RRGGBB` (non salvato), `-BCWTimetableDemo YES` crea l'orario della demo
  dalle lezioni se è vuoto, `-BCWHideTests YES` aggiunge una regola e una verifica nascosta,
  `-BCWTimetableSheet generator|shift|hidden|date|editor|detail` apre il generatore (con `-BCWGeneratorBreaks N` intervalli), lo spostamento degli orari, le verifiche
  nascoste, il selettore della data, l'editor di un evento nuovo o il dettaglio del primo evento del giorno, `-BCWTimetableDraft YES` mostra la bozza in anteprima, `-BCWTimetableToday YES` (demo) dà a oggi gli eventi del lunedì se non ne ha (fine settimana: giornata in corso, card "Adesso"), `-showsTimetableTab NO` nasconde la scheda Orario (non salvato), `-timetableMode list|day` sceglie la vista,
  `-BCWTimetableEditing YES` apre la modifica, `-BCWTimetableDay N` apre l'orario N giorni dopo oggi (i valori negativi
  non passano come argomenti), `-BCWOpenSubject YES`, `-BCWDaysAgo N`, `-BCWKeychainService nome` (Portachiavi vuoto),
  `-BCWNowMinute N` (l'orario fa come se fosse il minuto N del giorno, per l'evento "In corso", `TimeOfDay.nowMinutes`),
  `-BCWOpenPage nome` apre una pagina di Tu (bacheca, note, scrutini, anni, assenze, materiale, lezioni, agenda,
  materie, libri, calendario, account, icona, impostazioni o `impostazioni-<pane>`, es. `impostazioni-appearance`;
  `cambia-account` apre il popup degli account; serve anche `-BCWTab you`), `-BCWSearchQuery testo` apre la ricerca con quel
  testo (con `-BCWTab search`). Per l'iPad `-BCWWindowClass`, `-BCWFakeWindow`,
  `-BCWOrientation`, `-railCollapsed` e `-BCWScript` (vedi "iPad"). Le opzioni dell'icona si provano anche
  come argomenti (`-appIconColor verde -appIconAppearance auto|dark`), letti da `ThemeStore` senza salvarli.
- Autotest dell'orario (solo DEBUG): `-BCWTimetableSelfTest YES` prova backup (esportazione, importazione, file,
  rifiuto di file non validi, riapertura da disco), modifiche estese agli eventi con lo stesso nome, generazione,
  spostamento degli orari e passaggio dall'allineamento libero all'automatico;
  stampa `BCW-SELFTEST PASS/FAIL` ed esce. Sul simulatore: `simctl launch --console-pty booted com.bcw-classeviva.app
  -demoMode YES -BCWTimetableSelfTest YES`.
- Autotest dei widget (solo DEBUG): `-BCWWidgetSelfTest YES` prova la regola del giorno predefinito dell'orario, le voci
  della linea temporale, lezione in corso e prossima, i collegamenti `bcw://`, la codifica dell'istantanea, l'App Group
  e le fasi dell'attività in diretta (ore unite, pause, contenuto scaduto, stato sotto i 4 KB); stampa
  `BCW-WIDGET-SELFTEST PASS/FAIL` ed esce.
- Simulatori: sono disponibili iOS 26.3 e iOS 27. Lo strumento del simulatore di Claude Code (tocchi, pressioni lunghe,
  screenshot) funziona con il simulatore acceso; per le animazioni registrare con `simctl io … recordVideo`. Quello di iOS 27 appena avviato satura la CPU per minuti e fa
  bloccare `simctl install/launch`: tenerne acceso uno alla volta.

## Account BCW (backend BCW-api, https://github.com/kubos5/BCW-api)
- Richiesta dell'utente (ottobre 2026): account BCW (nome utente e password) a cui abbinare uno o più account
  Classeviva; entrando con l'account BCW si accede a tutti. Con l'account BCW si aggiungono e tolgono account
  Classeviva; entrando con un account Classeviva ci si scollega da qualsiasi account BCW. Nella schermata di accesso
  un gruppo di pulsanti sceglie tra Classeviva e Account BCW. Si sincronizzano impostazioni, aspetto, orario e file.
  Scelte dell'utente: Cloudflare Workers + D1, credenziali di Classeviva cifrate sul server, nome utente (niente email).
- Stessa logica della versione web (`js/cloud.js`): `Networking/BCWClient.swift` (`BCWServer` con `defaultURL`, cambiabile
  in Impostazioni › Account › Server BCW; `BCWAPI` con tutte le richieste; `BCWError` con il codice del server),
  `Store/CloudSync.swift` (coda delle operazioni, `JSONValue`, sincronizzazione), metodi `cloud…` di `AppModel`.
- `model.cloud` (`BCWSession`, nel Portachiavi `bcw.session`): con l'account BCW `accounts` sono gli account abbinati
  (id del server, nel Portachiavi `bcw.accounts`, attivo in `activeCloudAccount`); quelli del dispositivo restano in
  `classeviva.accounts` e tornano uscendo (`leaveCloud`). Senza account abbinati `LoginView` chiede di abbinare il primo
  (`linkingFirst`). `signIn` con l'account BCW abbina sul server; il cestino diventa "Scollega" (`unlinkAccount`).
  `refreshCloud` (avvio, Aggiorna, ritorno nell'app; al massimo ogni 30 s) allinea gli account; un 401 fa uscire con
  `cloudNotice`. Dopo l'accesso `localAccountsToLink` propone (dialogo in `RootView`) di abbinare gli account del
  dispositivo (`linkLocalAccounts`, copia l'orario con `TimetableStore.copyData`).
- Sincronizzazione: impostazioni sincronizzate in `Preferences.syncedValues`/`applySynced` e
  `ThemeStore.syncedValues`/`applySynced` (stessi nomi del web; blocco, promemoria, notifiche e Liquid Glass restano
  locali), avvisi con `onSyncedChange` (spenti durante `applySynced`); unione a tre vie. Orario: `TimetableStore.onSaved`
  avvisa, `applyRemote` sostituisce senza avvisare; vince il lato cambiato (entrambi = questo dispositivo, la prima
  volta il server); i file si caricano prima dell'orario e si scaricano dopo (`downloadFile`, anche aprendo un allegato).
  In secondo piano le modifiche in attesa partono subito (`flushCloudChanges` in `RootView`).
- Da sincronizzare (richiesta dell'utente, 3.2.1): Impostazioni › Account › Da sincronizzare (`CloudSyncChoicesSection`,
  solo con l'account BCW) sceglie per questo dispositivo le voci `SyncCategory`: Impostazioni, Aspetto (anche chiaro o
  scuro), Icona dell'app, Compiti fatti, Orario (`Preferences.unsyncedCategories`, locale; `SyncCategory.of(key:)` dà la
  voce di ogni chiave, quelle nuove vanno in Impostazioni). `CloudSync` toglie le chiavi spente da ciò che invia e da
  ciò che applica (sul server restano i valori degli altri dispositivi) e non carica né scarica l'orario.
  Spegnendo una voce di impostazioni le sue chiavi escono dall'ultima sincronizzazione (`categoryChanged`):
  riaccendendola vince l'account BCW; riaccendendo l'orario si allinea come sempre. Non provato con un account vero
  (serve un account BCW): solo compilato.
- Scheda Orario nascosta (`Preferences.showsTimetableTab`, sincronizzata come impostazione): `Tab(...).hidden`, barra
  di Material e barra di navigazione dell'iPad con `AppTab.mainTabs(timetable:)`; con Liquid Glass le schede nascoste
  non sono nella `UITabBar`, quindi la pressione su Tu usa l'indice di `barTabs(timetable:)` (verificato: con l'Orario
  nascosto Tu è la terza, icone piene giuste). I collegamenti all'orario aprono la Dashboard su quel giorno; se la
  scheda viene nascosta mentre è aperta si passa alla Dashboard, e solo dopo la scheda diventa `.hidden`
  (`!showsTimetableTab && selection != .timetable`): nascosta mentre era selezionata UIKit lanciava "Attempt to select
  tab … that is not in the current tabs" e l'app si chiudeva ("Nascondi la scheda" della scheda bloccata, segnalato
  dall'utente, 4.0; verificato con e senza Liquid Glass).
- Lato Classeviva: `ClassevivaLinksSection` (Impostazioni › Account) con `model.classevivaLinks()` e
  `removeClassevivaLink(_:)`, che inviano a BCW-api ident e token di Classeviva (`ClassevivaClient.currentSession()`);
  senza account BCW l'elenco si carica solo toccando "Mostra gli account BCW abbinati".
- Il codice non è stato compilato da Claude (niente Xcode nel suo ambiente): va provato su Xcode.

## Architettura
- `BCW.xcodeproj` usa **cartelle sincronizzate** (objectVersion 77): i file in `BCW/` entrano nel target da soli.
- Target iOS dell'app (iPhone e iPad; `SUPPORTED_PLATFORMS = iphoneos iphonesimulator`) più l'estensione dei widget
  `BCWWidgets` (vedi "Widget e attività in diretta").
- `Utilities/Platform.swift`: piccoli adattatori (`Platform.copy`, `screenTitle`, `pagePadding`, `CardGrid`, `ChipRow`,
  `PlatformNavigationStack`, `localSearchable`, `UnobservedValue`, `LeadingColumnLayout`).
- iOS, ricerca senza Liquid Glass: la barra delle schede Material ha quattro destinazioni e la ricerca è
  `SearchAppBar` in cima alla Dashboard (`DashboardChrome`): toccandola la pillola resta sospesa e diventa il campo
  (freccia indietro, X), e `SearchView(embedded: true)` prende il posto della pagina con `.fadeThrough`; la barra delle
  schede si nasconde (`TabChrome.hidesBar`, anche per la tastiera). Niente `navigationTransition(.zoom)`: lasciava
  bande nere ai lati della pagina. Passando a Material con la scheda Cerca aperta si torna alla Dashboard.
- iOS, ricerca con Liquid Glass: `.searchable` sta dentro la scheda Cerca (`SearchView`), con `Tab(role: .search)`. Con l'SDK di
  iOS 27 la scheda finirebbe dentro la barra e il campo in alto: da iOS 27 in poi `MainTabView` applica
  `.tabViewSearchActivation(.searchTabSelection)` (verificato: torna il pulsante separato con il campo in basso;
  selezionando la scheda si apre subito la tastiera e la X riporta alla scheda precedente). `.searchable` sulla
  `TabView` invece mette il campo anche in Dashboard: non usarlo.
- iOS, barra delle schede: tenendo premuta la scheda Tu (indice 3, dopo Dashboard, Orario, Voti) si apre il popup degli account (`TabBarItemLongPress`, un
  riconoscitore di pressione prolungata sulla `UITabBar` che risponde solo sopra quella scheda e, quando scatta,
  annulla i gesti della barra, altrimenti la scheda verrebbe selezionata). `Tab.contextMenu` su iPhone non fa nulla
  (verificato). Nuovo tocco sulla scheda aperta (`MainTabView.tabSelection` lo riconosce; richiesta dell'utente,
  novembre 2026): il primo porta in cima, il successivo (già in cima) fa l'azione della scheda. Dashboard: domani
  (`DashboardView.reselection`). Orario: il giorno con il prossimo evento (`defaultDay`; nella vista Giorno subito,
  `ListScrollTracking` sa se la Lista è in cima). Voti: la media dell'anno se era scelto un periodo
  (`GradeBookView.reselection`; affiancati sull'iPad il periodo torna subito all'anno). Tu, senza Liquid Glass: in
  cima alla pagina in vista, anche una aperta dentro Tu, poi indietro alla pagina principale
  (`reselectsThroughStack` sulla pila, `StackAnchor`: con UIKit, perché le pagine di Tu non hanno un percorso comune;
  dalla vista accanto alla pila si risale al controller della scheda e si scende alla `UINavigationController` in
  vista; lo scorrimento parte al giro dopo, altrimenti l'aggiornamento di SwiftUI per il tocco lo fermava dopo pochi
  punti. Verificato: Impostazioni › Orario in cima, poi Tu, e riaprendo le Impostazioni i collegamenti restano
  giusti. Con una pagina aperta all'avvio da `-BCWOpenPage` lo stato di SwiftUI resta indietro: solo DEBUG). Con Liquid Glass in cima ci porta il sistema (il codice
  non scorre di nuovo) e in Tu il sistema torna prima alla pagina principale e poi in cima.
  In tutte le schede il ritorno in cima è quello del sistema, che funziona solo con il titolo grande nella riga dei
  pulsanti (`.toolbarTitleDisplayMode(.inlineLarge)`, messo da `pageChrome`, come nella Dashboard). Con il
  titolo grande su una riga a parte (lo stile predefinito) il sistema si ferma sotto la barra con il titolo ancora
  compresso, e scorrere ancora da codice dopo o insieme al sistema dà uno scatto (verificato, anche con `ScrollPosition`):
  le pagine principali delle schede vanno tenute in `.inlineLarge`.
- Account: su iOS il popup `AccountSwitcherSheet` (dal basso, in vetro, rilevamenti medio/grande) mostra la stessa
  `AccountsSection` della pagina Account; si apre dall'avatar nella barra di ricerca della Dashboard, dal pulsante
  "Cambia"/"Aggiungi" del profilo in Tu e tenendo premuta la scheda Tu, e
  si chiude da solo quando comincia il cambio. Con l'account BCW sotto gli account c'è "Esci da BCW" (richiesta
  dell'utente, con la stessa conferma di Impostazioni › Account; il dialogo va dentro il foglio, sotto il suo
  `overlayHost`, altrimenti finirebbe dietro). Non provato con un account BCW vero: solo compilato. La demo non è un
  account: non entra nel conteggio (icona del pulsante, testi), si apre con "Prova la demo" anche con un account
  collegato (`activeAccountID` resta impostato e uscendo si torna a quello).
- Cambio di sessione (altro account, demo, uscita dalla demo verso un account, rimozione dell'account attivo, account
  aggiunto ad app aperta): `AppModel.changeSession` sfuma l'interfaccia (`isChangingSession`, opacità in `RootView`),
  cambia i dati senza animazioni mentre non si vede e la fa riapparire quando ci sono i dati (subito con la cache,
  altrimenti a fine aggiornamento, al massimo 3 s). Così niente si ridimensiona davanti all'utente.
- `project.yml` è un'alternativa per XcodeGen.
- Icona: `Resources/AppIcon.icon` (Icon Composer, a livelli di vetro: sfondo, scritta e barra, con varianti
  chiara/scura/colorata) è l'icona principale, il cui nome corrisponde a `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon`;
  le 9 alternative sono altre `.icon` in `Resources/AppIcons/`, elencate in `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`
  (vedi "Icona dell'app"). Nel catalogo `Assets.xcassets` non c'è più un `AppIcon.appiconset`: non aggiungerlo, andrebbe
  in conflitto.
- Build settings: `SWIFT_VERSION = 5.0`, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, approachable concurrency.
- `Networking/ClassevivaClient.swift`: client REST, `Transport` sostituibile (live/demo), rinnovo token,
  `DiskCache` per l'offline, `fetchFirst` per endpoint versionati.
- `Models/`: decodifica **tollerante** via `KeyedDecodingContainer<AnyKey>` (`c.string/int/double/bool/array`),
  perché l'API non è documentata e i tipi cambiano.
- `Store/AppModel.swift`: stato globale `@Observable`, con **più account** salvati (`SavedAccount` nel Portachiavi,
  `activeAccount` in UserDefaults, cache separata per account `live-<id>`); gli errori delle sezioni secondarie
  (scrutini, didattica, libri) non finiscono nel banner globale `lastError`; `Preferences` (UserDefaults); `GradeBook` (medie,
  andamento, voto necessario); `Reminders` (notifiche locali); `ArchiveModel` (anno precedente);
  `DemoServer.swift` (dati finti deterministici per "Prova la demo").
- `Networking/Keychain.swift`: account salvati nel Portachiavi (voci generiche, `AfterFirstUnlockThisDeviceOnly`).
- Orario: `Models/Timetable.swift` (modello `Codable` con decodifica tollerante, minuti dalla mezzanotte, giorni 1 = lunedì),
  `Store/TimetableStore.swift` (in `AppModel.timetable`, un JSON per account in Application Support/Timetable/<account>,
  file allegati in `Files`, cancellati quando nessuno li usa; la demo si cancella uscendo), `Store/TimetableGenerator.swift`,
  `Features/Timetable/`. L'allineamento automatico è una regola sui dati (`setAlignment` allinea gli eventi,
  `TimetableAlignmentPicker` chiede conferma). La bozza generata tiene sempre gli orari esatti delle ore indicate:
  se non stanno nell'allineamento automatico (es. dalle 8:10, ore da 50 minuti) `applyDraft` passa da sé
  all'allineamento libero (`draftNeedsFreeAlignment`, detto nell'intestazione dell'anteprima e sotto le ore;
  richiesta dell'utente, dal foglio e dall'introduzione; prima dal foglio le lezioni venivano spostate alla
  mezz'ora più vicina). Fuori dalla modalità di
  modifica la vista Giorno è in sola lettura.
  Nelle viste Lista/Calendario gli intervalli sono separatori di sfondo (`BreakRow`, linea ondulata `WavyLine`, come
  "Libero · x min" ma con l'orario); le verifiche lì si vedono solo con `Preferences.timetableShowsTests` (spenta di
  in Impostazioni e nel menu dell'orario); nel dettaglio e nella vista Giorno si vedono sempre.
  Gruppi di eventi uguali: `TimetableLayout(entries:splitAtBreaks:)`. Nelle viste Lista e Calendario
  (`splitAtBreaks: true`, righe da `listItems`) un intervallo sul passaggio tra due eventi uguali li separa e va tra
  i due; nella vista Giorno il gruppo resta unito e l'intervallo sta sopra. Nella Lista le ore di un gruppo sono una
  card sola (`EntryGroupCard`, disegno dell'utente, 4.1: vedi "## 4.1 (dicembre 2026)"); `EntryBlockCard`, con la
  barretta che arriva al bordo tra un'ora e l'altra (`joinsAbove`/`joinsBelow`), resta per gli eventi singoli e per
  quelli affiancati.
  Dentro `TimetableStore.mutate` non leggere `timetable` (accesso simultaneo → crash): calcolare prima ciò che serve.
  Nella vista Giorno `contentShape` e gesti vanno prima di `.offset` (dopo valgono per la posizione di partenza);
  su iPhone il trascinamento usa `LongPressDragRecognizer` (UIKit): quelli di SwiftUI perdevano contro lo scorrimento.
  `fileImporter` chiude il selettore (e il suo `isPresented`) prima di consegnare i file: lo stato che serve dopo va
  tenuto a parte.
- `Theme/Theme.swift`: ruoli di colore Material letti da `ThemeStore` (alias `background`/`card`/`ink`…), toni fissi
  dei voti, colori delle materie (`subjectColor`), modificatore `.card()`.
- `Features/`: Dashboard, Timetable, Grades, You (sottosezioni), Search, Settings, Login.

## API Classeviva
- Base `https://web.spaggiari.eu/rest/v1`, header `User-Agent: CVVS/std/4.2.3 Android/12`,
  `Z-Dev-Apikey: Tg1NWEwNGIgIC0K`, token in `Z-Auth-Token`.
- **Le POST senza dati vanno inviate con corpo vuoto** (Content-Length 0): il server risponde
  `400 101:CvvRestApi/invalid payload` al JSON `{}` (verificato), e il CDN rifiuta POST senza Content-Length.
  `URLSessionTransport` normalizza `{}` → corpo vuoto. `noticeboard/attach` richiede di aver prima letto la
  comunicazione (`item must first be read`).
- `POST /auth/login` `{uid, pass, ident}` → token, oppure `choices` per account genitore multi-figlio.
- Endpoint sotto `/students/{id}/` (id = cifre dell'ident, `S1234567X` → `1234567`): `card`, `grades`,
  `periods`, `subjects`, `agenda/all/{yyyyMMdd}/{yyyyMMdd}`, `lessons/{da}/{a}`, `absences/details`,
  `noticeboard` (+ `read/{evtCode}/{pubId}/101`, `attach/{evtCode}/{pubId}/{n}`), `notes/all`
  (+ `notes/{code}/read/{id}`), `didactics` (+ `didactics/item/{contentId}`), `documents` (POST, + `check/{hash}`,
  `read/{hash}`), `calendar/all`, `schoolbooks`.
- Compiti del modulo Compiti (issue 16, novembre 2026): i docenti possono assegnare i compiti come compiti (codice
  NEWDC) invece che come annotazioni dell'agenda; non sono in `agenda/all` e arrivano da `homeworks/index`
  (`{items: [{evtId, homeworkDesc, teacherName, subjectId, subjectDesc, assignmentDate, expiryDate, expiryTime,
  homeworkDone, homeworkMarkedDone, teacherFiles, teacherLinks…}]}`, https://github.com/open-viva/endpoints#compiti).
  È documentato per l'API del sito (`rest/w1`, stessi percorsi di `rest/v1` ma con il cookie PHPSESSID), non per
  quella dell'app. `ClassevivaClient.homework()` prova in ordine `rest/v1` con il token (`homeworks/index`, poi `homeworks`,
  5.0), `rest/w1` con il token e `rest/w1` con la sessione del sito (`ClassevivaWebSession`: accesso a `auth-p7/app/default/AuthApi4.php?a=aLoginPwd`
  con le credenziali salvate, `aLoginSam` con l'ident per più profili; cookie solo in memoria, una sessione per
  client) e ricorda la prima che risponde (`BCW-HOMEWORK route=…` nella console in DEBUG; `-BCWHomeworkRoute
  app|appList|siteToken|siteSession` ne prova una sola). Ogni compito diventa un `AgendaEvent(homework:)` di tipo compito
  nel giorno di consegna, con id negativo (`homeworkEventID`: gli id dei compiti e degli eventi sono numerati a parte
  e i compiti fatti sincronizzati sono un elenco di id); `AppModel.updateAgenda` unisce le due fonti (`agenda` ha
  `private(set)`) senza ripetere un compito che l'agenda ha già con il suo `homeworkId`. Gli errori non vanno nel
  banner. Quelli segnati come fatti su Classeviva diventano fatti in BCW una volta sola
  (`Preferences.importDoneHomework`, `classevivaDoneHomework` locale). File e link del docente non si aprono in BCW:
  la riga dice "N allegati su Classeviva". La demo ha `homeworks/index`. BCW non segna i compiti come fatti su
  Classeviva (`setHomeworkMarkedDone`, solo sul sito).

## Punti NON verificati con un account reale
- Anni precedenti (verificato): tutti i `webYY.spaggiari.eu` puntano a `storico.spaggiari.eu`. `web22`–`web24`
  non hanno l'API REST (il login risponde 204 vuoto); `web25` sì, ma accetta solo date dell'anno in corso
  ("dates must be between 20260901 and …"), quindi voti/assenze/note risultano vuoti. Funzionano solo i documenti
  (pagelle). Scelta dell'utente: l'app mostra le pagelle e apre il sito di Classeviva in `SFSafariViewController`
  per il resto ("Vai all'a.s. …" dal menu). Il sito d'archivio rimanda sempre al login principale senza ritorno.
  Gli archivi vivono in `AppModel.archive(for:)` e si azzerano a ogni cambio di sessione.
- Endpoint voti: si prova `grades`, poi `grades2324`, poi `grades2`.
- Verifiche riconosciute con euristica sul testo (`AgendaEvent.kind`), Classeviva non ha un codice dedicato.
- Compiti del modulo Compiti (issue 16): provati solo con la demo. Non si sa quale delle tre strade risponda con un
  account vero, né se l'accesso al sito funzioni per tutti (account genitore, credenziali con email).

## Layout e comportamenti
- Orario: solo viste Lista e Giorno (`TimetableMode.available`; il mese c'è nella Dashboard). Nella Lista: giorno in
  grande, chip e il pulsante del giorno predefinito accanto (come
  "Domani" nella Dashboard), `TimetableNowCard` per oggi (lezione in corso con avanzamento e la
  successiva, oppure la prossima), lezioni di seguito in una lista segmentata (`Row.run`), intervalli in una pillola.
  Vista Giorno: blocchi pieni nella tinta, ore di un gruppo separate da 2 punti con angoli piccoli; i blocchi più
  bassi di una riga (intervalli di 10 minuti) restano senza testo, con la forma alta quanto il blocco; lo scorrimento
  iniziale va fatto dopo la prima impaginazione (`task` con una breve attesa). Lista e Giorno si scambiano con
  `.fadeThrough`.
- Settimana e mese di Dashboard e Orario (`Components/CalendarBar.swift`): gruppo di pulsanti di M3 Expressive, fermo
  sopra l'area che scorre (in un `VStack`, non sovrapposto). Settimana: il giorno scelto pieno, tutto arrotondato e
  più largo (`WeightedRow`); mese (vista Calendario della Dashboard): gli stessi pulsanti più bassi in griglia. Vista
  Calendario = sempre il mese, vista Lista = sempre la settimana (scelta dell'utente, ottobre 2026: niente passaggio
  tra i due scorrendo né pulsante per chiudere il mese).
  Frecce e scorrimento di lato sulla barra cambiano settimana (o mese); il titolo apre `M3DatePickerSheet`.
  Alla pressione i giorni si rimpiccioliscono con il velo e stringono gli angoli, tranne quello scelto, che resta
  una pillola (come sul web, dove `.cb-day.selected` vince su `:active`).
  La settimana sta alla stessa altezza nelle due schede (verificato al pixel): con Material la barra di ricerca della
  Dashboard è 4 punti più alta del titolo grande dell'Orario, che per questo ha 4 punti in più sopra la barra.
- Vista Giorno dell'Orario con Liquid Glass: la barra di sistema segue il primo scorrimento che trova e la vista parte
  già scorsa alla prima ora, quindi il titolo diventava piccolo; uno `ScrollView` vuoto e fermo lo tiene grande. Dalla
  4.1 sta dentro la parte fissa (`pinnedHeader`), prima della settimana: nel contenuto non basta più.
- Lezioni (Dashboard e Registro delle lezioni): `refreshAll` svuota le lezioni già scaricate, quindi chi le mostra
  le richiede di nuovo anche quando cambia `lastUpdated` (prima il Registro restava su "Caricamento…").
- Cambio di giorno (`Components/DayPager.swift`): `DaySwipe` + `DayPage` + `DaySwipeGesture`. Transizione ad asse
  condiviso X di Material 3 (`.sharedAxisX`). `DaySwipe.go(verso)` fissa prima il verso e cambia il giorno al giro
  dopo: SwiftUI prende la transizione della pagina che esce dal suo ultimo aggiornamento. Lo spostamento del dito sta
  sulla pagina (dentro l'`id`), non sul contenitore: così al rilascio la pagina vecchia esce da dove l'ha lasciata il
  dito e quella nuova entra dal lato opposto (sul contenitore entrava dalla parte sbagliata). Il gesto è un pan di UIKit
  aggiunto allo `UIScrollView` (trovato da una vista `Anchor` sullo sfondo del contenuto, a ogni spostamento nella
  gerarchia), che lo scorrimento aspetta (`shouldBeRequiredToFailBy`) e che non parte sopra elementi che scorrono di
  lato. Lo scorrimento è sempre o orizzontale o verticale: il gesto non parte se uno scorrimento sotto il dito è già in
  corso e, partito, spegne `isScrollEnabled` degli scorrimenti verticali sotto il dito fino al rilascio (dopo un cambio
  di Liquid Glass nell'Orario si scorreva anche in diagonale: il gesto poteva stare su uno scorrimento diverso). Tutte le selezioni di un giorno (barra, selettore, "Domani"/"Oggi") passano da `select`, che usa `go`.
  Le registrazioni del simulatore salvano fotogrammi solo quando lo schermo cambia (le pause spariscono): per misurare
  un'animazione stampare i valori con l'ora (`CACurrentMediaTime`).
- Impostazioni: elenco di sottopagine (Generale, Aspetto, Voti, Dashboard, Orario, Notifiche, Account).
- Dashboard, "Nei prossimi giorni": ogni giorno (`UpcomingDayCard`) ha a sinistra la data (`DateBadge`, tocco = vai al
  giorno) e a destra il nome, che comprime, e gli elementi in una lista segmentata.
  Si va al giorno solo dalla data: gli elementi hanno soltanto i loro tocchi (casella del compito, testo
  tagliato che si apre, menu contestuale).
- Notifiche delle novità (`Store/NewsNotifications.swift`): dopo ogni `refreshAll` confronta voti, comunicazioni,
  note, assenze e compiti/verifiche futuri con gli id già visti per account (`UserDefaults`), e notifica solo i tipi
  attivi in Impostazioni › Notifiche (`Preferences.newsNotifications`); la prima volta ricorda senza notificare; più
  di 4 novità di un tipo = una notifica riassuntiva. Su iPhone c'è l'aggiornamento in background
  (`.backgroundTask(.appRefresh)`, `Config/Info-iOS.plist` con `BGTaskSchedulerPermittedIdentifiers` e
  `UIBackgroundModes`, unito all'Info.plist generato). `NotificationPresenter` le mostra anche con l'app aperta (senza
  delegato iOS le scarta). `-BCWNewsDemo YES` le prova nella demo. Sul simulatore gli interruttori dei `Form` vogliono
  un tocco un po' lungo (`touch_path` di 120 ms): quello istantaneo non li cambia.
- Verifiche nascoste (menu dell'orario, `TimetableHiddenTestsView`): nascoste a mano (`hiddenTests`) o da regole
  (`Timetable.testRules`, `TestHidingRules`: docenti, materie, giorni, periodi, parole, senza lezione in orario);
  mostrandone a mano una nascosta da una regola finisce in `shownTests` (eccezione), nascondendola di nuovo l'eccezione
  si toglie. Il motivo viene da `TimetableStore.hiddenReason(for:unmatched:)`; la Dashboard non ne è toccata.
- Spostare gli orari (richiesta dell'utente, 3.3; `TimetableShift.swift`, `TimetableStore.shift`, `TimetableEntry.shifted`):
  in cima i minuti per tutti i giorni (scorciatoie da ±5 a ±15, o scritti a mano), sotto ogni giorno con i suoi minuti
  (`minutes`: solo i giorni cambiati a mano, gli altri seguono il valore in cima); aprendo un giorno si tolgono i singoli
  eventi e si vede l'orario nuovo; interruttore per gli intervalli. La durata non cambia e gli eventi restano nella
  giornata. Con l'allineamento automatico, se una lezione non cadrebbe più su un'ora o una mezz'ora, un avviso dice che
  l'orario passa all'allineamento libero (`freeAlignment`).
- Anteprima della bozza (richiesta dell'utente, 3.3, al posto del bordo tratteggiato; `TimetableDraftStyle.swift`): gli
  eventi sono pillole staccate nella loro tinta, con un'onda al posto della barretta (`DraftWaveBar`) e un'onda di luce
  che scende lungo la giornata (`DraftSheen`, un `CAGradientLayer` con la fase che dipende dalla posizione sullo schermo).
  Compaiono a scaglioni (`.draftBlock`). "Applica" le assesta con una molla negli angoli normali. In alto
  `TimetableDraftHeader`, in basso `TimetableDraftToolbar` (barra vivace, modalità temporanea: niente barra delle schede).
- Card "Adesso" (3.3): le ore uguali di seguito sono una lezione sola, come nell'attività in diretta e nei widget
  (`TimetableLayout(entries:splitAtBreaks: true)`), con una barra sola fino alla fine dell'ultima. Si nasconde da
  Impostazioni › Orario › Oggi (`Preferences.timetableShowsNowCard`, sincronizzata come impostazione; richiesta
  dell'utente): l'attività in diretta si avvia comunque da sola, ma senza la card manca il pulsante per farlo a mano.
- Elenchi in liste segmentate (`ListGroup`); filtri in `ChipRow` (scorrono in orizzontale). Chip su più righe:
  `FlowLayout`, che calcola le righe allo stesso modo nelle due fasi (larghezza proposta, mezzo punto di tolleranza):
  prima, con una fila piena al punto, l'ultimo chip sotto il giorno saltava tra la riga e una riga a capo.
- Rotelle in pulsanti e righe: `InlineProgress`.

## Widget e attività in diretta
- Richiesta dell'utente (ottobre 2026): widget per iOS, tra cui l'orario di oggi che, passato l'ultimo evento, mostra
  quello del giorno successivo come l'Orario; altri widget utili. Stile Material dell'app adattato a iOS.
- Target `BCWWidgets` (`com.bcw-classeviva.app.widgets`, estensione WidgetKit incorporata in `BCW.app/PlugIns` con
  "Embed Foundation Extensions"), cartella sincronizzata `BCWWidgets/` (bundle dei widget, linea temporale, catalogo
  `Assets.xcassets/Material` con una copia delle sole icone usate). `Shared/` è una cartella sincronizzata aggiunta a
  entrambi i target: `BCWShared.swift` (App Group, calendario, `TimetableDefaultDay`, `DeepLink`), `WidgetSnapshot.swift`,
  `TimeOfDay.swift`, `ThemeDefaults.swift` (schema predefinito e toni dei voti), forme (`MaterialShape*`, `RingShape`,
  `WavyLine`) e `Shared/Widgets/` (viste, `BCWWidgetKind` con nomi, dimensioni e voci della linea temporale, stile).
  Info.plist dell'estensione: `Config/Info-Widgets.plist` (solo `NSExtension`) unito a quello generato.
- Isolamento: anche l'estensione ha `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`; i tipi di dati e il fornitore della
  linea temporale sono `nonisolated` (`WidgetSnapshot`, `BCWShared`, `TimetableDefaultDay`, `DeepLink`, `BCWWidgetKind`,
  `BCWTimelineProvider`), le viste restano sull'attore principale.
- App Group `group.com.bcw-classeviva.app` (impostazione di build `BCW_APP_GROUP`, usata da `Config/BCW.entitlements`,
  `Config/BCWWidgets.entitlements` e dagli Info.plist; nel codice si legge da `AppGroup.identifier`, 4.1). Sul simulatore i
  diritti stanno nella sezione `__entitlements` del binario ("Simulated"): `codesign -d --entitlements` li mostra vuoti,
  ma funziona (verificato: l'estensione legge l'istantanea scritta dall'app).
- Dati: `WidgetExporter` (`AppModel.widgets`, avviato da `bootstrap`) costruisce `WidgetSnapshot` (JSON in
  `<App Group>/Widgets/snapshot.json`, niente credenziali): eventi dell'orario risolti per 8 giorni (come la vista Lista:
  verifiche solo con "Mostra le verifiche"), orario settimanale per i giorni oltre, agenda di 14 giorni, medie come nei
  Voti, ruoli del tema chiaro e scuro, angoli, nome, demo. Segue con `withObservationTracking` tutto ciò che legge e
  ricostruisce dopo 700 ms (unisce le modifiche ravvicinate), non durante `refreshAll` o un cambio di sessione; scrive e
  chiama `reloadAllTimelines` solo se il contenuto cambia. Anche a mezzanotte (`significantTimeChange`), tornando
  nell'app, andando in secondo piano (`flush`) e dopo l'aggiornamento in background.
- Giorno predefinito dell'orario (`TimetableDefaultDay`, una sola implementazione per app e widget, stessa regola del
  web): oggi se c'è un evento dell'orario non ancora finito, altrimenti il primo giorno con eventi entro 7 giorni,
  altrimenti oggi; contano gli eventi dell'utente, non intervalli né verifiche di Classeviva. Richiesta dell'utente
  (3.2.1): è il giorno predefinito dell'Orario ovunque, non solo all'apertura (`adjustInitialDay`): il pulsante accanto
  al giorno in grande (o nella barra, con Liquid Glass e nella settimana dell'iPad) porta lì e si chiama come quel
  giorno ("Oggi", "Domani", "Lunedì", `jumpTitle`), e un nuovo tocco sulla scheda Orario (`reselection`, dopo
  quello che porta in cima la Lista) ci torna. Il
  giorno mostrato non cambia da solo quando finisce l'ultimo evento, ma il pulsante sì (`defaultDayTick`, una `task`
  che aspetta la fine dell'ultimo evento di oggi). Il selettore della data ha ancora "Oggi" (è un calendario).
- Widget: Orario (piccolo, medio, grande), Lezione in corso (piccolo e accessori rettangolare, circolare, in linea),
  Compiti e verifiche (medio, grande), Prossima verifica (piccolo, rettangolare, in linea), Media (piccolo, circolare, in
  linea). Linea temporale: adesso, ogni inizio e fine degli eventi da oggi a dopodomani e le due mezzanotti
  (`.atEnd`); tempo che manca e avanzamento della lezione con `Text(timerInterval:)` e `ProgressView(timerInterval:)`.
- Widget Orario (layout dal disegno dell'utente, 3.2.1): in alto il giorno con lezioni e orario della giornata
  (`TimetableWidgetHeader`; la barra di avanzamento che c'era è stata tolta su richiesta dell'utente, 3.3, anche nell'app), sotto le lezioni in una lista segmentata: ora, tinta, materia e aula su
  una riga; quella in corso più alta nel contenitore primario, con fine, aula e docente e il chip pieno "In corso".
  Niente righe per gli intervalli (richiesta dell'utente): dove c'era un intervallo, o più di 5 minuti liberi, la
  lista si divide in gruppi con 5 punti di stacco; angoli esterni dei gruppi piccoli (`radii.s`, quelli ampi
  sembravano pillole), 2 punti e `radii.xs` tra le righe. Le varianti (`TimetableRowList`) tolgono prima lo spazio in
  più e la seconda riga della lezione in corso, poi le ultime lezioni. Medio: dalla lezione in corso, senza "+N altre lezioni" (una riga in più vale di più).
  Piccolo: il giorno, la lezione in corso o la prossima e quelle dopo.
- Sfondo (richiesta dell'utente, 3.3): tieni premuto il widget › Modifica widget › Sfondo, Predefinito o Colore del tema
  (`BCWWidgetIntent`, `WidgetBackgroundOption` in `BCWWidgets.swift`, `AppIntentConfiguration`). In chiaro il colore del tema
  è il contenitore secondario, cioè il tono di "Tonale" in Aspetto (scelta dell'utente: il contenitore primario era troppo
  acceso). In scuro il colore del tema deve sembrare lo sfondo dell'app (richiesta dell'utente: i contenitori di Material 3,
  tono 30, e anche il contenitore primario mescolato al 42% con la superficie erano troppo chiari). Sulla Home iOS 26/27
  schiarisce lo sfondo dei widget scuri come una luce dall'alto (misurato sul simulatore: il nero diventa #0D0D0D in basso e
  #1F1E1F in alto, la superficie #130D0B diventa #201A18–#302A28; visto anche negli screenshot dell'utente) e non si può
  spegnere (`widgetTexture` è solo visionOS): con "Colore del tema" le superfici scure sono scurite di 13 livelli per canale
  (`homeScreenLift`, `compensatingHomeScreenLift`), così in basso il widget ha il colore dell'app (verificato: #130D0D).
  "Predefinito" in scuro resta la superficie senza compenso (quindi un po' più chiaro). La galleria nell'app non ha la luce
  di iOS: lì il colore del tema in scuro sembra più scuro dell'app. `WidgetPalette.themed` in chiaro sposta i ruoli della
  superficie, le card sono veli del colore del testo, primario e contenitore primario restano per la lezione in corso. Anche
  "Lezione in corso" e "Prossima verifica", che in chiaro stanno in un contenitore (`containerBackground`), in scuro hanno la
  superficie. Il colore del tema in chiaro è provato sull'iPhone 15 (iOS 27.0.1). In prova:
  `-BCWWidgetGalleryBackground theme`. Una compilazione incrementale per il dispositivo può lasciare l'estensione senza
  `Metadata.appintents` (visto una volta, dopo la prima compilazione con le intenzioni; le compilazioni pulite ce l'hanno):
  controllare la cartella in `BCWWidgets.appex` o toccare `BCWWidgets.swift` e ricompilare. Dopo molte ricariche iOS le ignora per
  ore (`-BCWWidgetProbe` con i contatori fermi): non vuol dire che l'estensione non funziona.
- Colori: `WidgetPalette` legge i ruoli dell'istantanea secondo `colorScheme`; con le icone colorate o trasparenti
  (`accented`) e nella schermata di blocco (`vibrant`) tutto è bianco con opacità diverse e le parti in evidenza
  (tinte, icone, anelli) sono `widgetAccentable`, senza grandi riempimenti. Verificati sulla Home (anche "Tinted") e
  sulla schermata di blocco del simulatore.
- Font: `WidgetFonts` registra Google Sans Flex dal bundle dell'app che contiene l'estensione (niente copia del file);
  verificato sui widget veri.
- Collegamenti: `bcw://orario?giorno=AAAA-MM-GG`, `bcw://dashboard?giorno=…`, `bcw://voti`, `bcw://modello` (`CFBundleURLTypes` in
  `Config/Info-iOS.plist`). `RootView.onOpenURL` → `AppModel.open` (accettato anche durante l'avvio) → `openedLink`:
  `MainTabView` sceglie la scheda, `TimetableView`/`DashboardView` il giorno. Verificati a freddo e a caldo, con e senza
  Liquid Glass.
- Limiti verificati: sull'iPhone 17 i widget misurano 164 (piccolo), 350 × 164 (medio), 350 × 365 (grande) con margini
  di 16 punti, meno del previsto: le viste scelgono con `ViewThatFits` quante righe e quali dettagli mostrare. Una
  parola sola non va a capo (veniva troncata accanto a un'icona): i titoli prendono tutta la larghezza. Negli accessori
  in linea entrano solo un testo e un'immagine e il sistema taglia la fine: l'ora va prima della materia. Nell'elenco
  dei widget del simulatore le app compaiono solo dopo aver toccato il campo di ricerca.
- Attività in diretta "Orario di oggi" (richiesta dell'utente, ottobre 2026: la card "Adesso" dell'Orario con la
  materia attuale e la barra, stile Material adattato alla Dynamic Island e alla schermata di blocco). Tipi in
  `Shared/LiveActivity/TimetableActivity.swift` (`TimetableActivityAttributes` con `dayKey` e `scheduledStart`,
  `TimetableActivityState`, `TimetableActivityPlan`), viste in `Shared/LiveActivity/TimetableActivityViews.swift`,
  configurazione in `BCWWidgets/TimetableLiveActivity.swift`, gestione nell'app in `Store/LiveActivityManager.swift`
  (`AppModel.liveActivities`). `NSSupportsLiveActivities` e l'identificatore `com.bcw.app.liveactivity` in
  `Config/Info-iOS.plist`.
- Fasi (`TimetableActivityPlan`, dall'istantanea dei widget, ore uguali di seguito unite): prima dell'inizio (da
  mezz'ora prima, conto alla rovescia), lezione, pausa (un intervallo dell'orario con il suo nome, o un'ora libera:
  conto alla rovescia alla sua fine, aula della lezione dopo), lezioni finite (contenuto finale per 10 minuti, poi
  l'attività si chiude). Le verifiche si segnano sempre (`WidgetSnapshot.Event.hasTest`), anche con "Mostra le verifiche"
  spenta.
- Intervalli (richiesta dell'utente, novembre 2026): mentre è in corso un intervallo si vede l'intervallo, anche se si
  sovrappone a una lezione. Le lezioni perdono i tratti coperti (`TimetableActivityPlan.lessons`: una lezione con un
  intervallo in mezzo diventa due e conta due volte in "2 di 5"), un intervallo sul passaggio tra due ore uguali non le
  unisce (come la vista Lista). Contano gli intervalli dalla mezz'ora prima della prima lezione fino alla fine dell'ultima:
  uno che comincia alla fine dell'ultima o dopo non tiene aperta l'attività (come `TimetableDefaultDay`), uno che la
  scavalca sì. Prima dell'inizio il conto alla rovescia va alla prima lezione anche se in mezzo c'è un intervallo
  (`TimetableActivityPhase.countdownEnd`).
- Aggiornamenti senza server: `WidgetExporter` passa ogni istantanea al gestore (avvio, ritorno nell'app, `refreshAll`,
  orario cambiato, mezzanotte), che allinea le attività a quelle volute (`reconcile`: aggiorna, chiude, richiede) e,
  con l'app in esecuzione, si risveglia a ogni passaggio di fase. In secondo piano un `BGAppRefreshTask` programmato al
  passaggio successivo (sul simulatore `submit` dà sempre l'errore 1, non disponibile: non verificabile).
- Attività che non partiva sull'iPhone dell'utente e rotella sopra il contenuto (3.2.1, iPhone 15 con iOS 27.0.1):
  causa trovata sul telefono, non riproducibile sui simulatori (iOS 26.3 e 27.0). Ogni testo del tempo che iOS
  aggiorna da solo (`Text(timerInterval:)`, anche il formato `.timer` di iOS 18) scritto con un carattere
  personalizzato (`Font(CTFont)` con le variazioni, ma anche `Font.custom` con le istanze con nome
  `GoogleSansFlex-SemiBold`…) manda in crash `BCWWidgets` mentre archivia la vista
  (`KEY_TYPE_OF_DICTIONARY_VIOLATES_HASHABLE_REQUIREMENTS` in `CodableAttributedString.Range.encode`): iOS chiude
  subito l'attività (stato `.dismissed`), oppure, a un ridisegno, lascia la rotella. Correzione: `WidgetFonts.timer`
  (carattere di sistema arrotondato con le cifre allineate) per tutti i `Text(timerInterval:)` di attività e widget;
  Google Sans Flex resta per il resto (provato sul telefono: con il timer di sistema l'attività parte e supera i
  passaggi di fase). Inoltre: un'attività chiusa entro 15 s dalla richiesta conta come chiusa da iOS, non dall'utente
  (prima diventava "fermata per oggi" e non ripartiva più), con un avviso (`LiveActivityManager.failure`,
  `LiveActivityFailureReporter`) e un nuovo tentativo solo dopo 10 minuti (`retryAfter`); `toggleToday()` aspetta
  l'esito e l'avviso della card "Adesso" dice se è partita davvero (prima diceva "avviata" comunque). Il conto alla
  rovescia ha un segnaposto invisibile "00:00"/"0:00:00" con il timer in `overlay` (`ActivityTimer`), al posto di
  `frame(width:)`. Tornando nell'app (`sceneBecameActive`, al massimo ogni 10 minuti) l'attività in corso viene
  rifatta da capo, ma non quella appena richiesta (`requestedAt`).
- Diagnosi sul telefono (collegato in rete e abbinato, `xcrun devicectl list devices`): compilare per il dispositivo
  (`-destination 'id=<udid>' -allowProvisioningUpdates`), installare con `devicectl device install app`, avviare con
  `devicectl device process launch --console --terminate-existing --device <udid> com.bcw-classeviva.app -- <argomenti>`
  (gli argomenti dell'app dopo `--`: i messaggi `BCW-LIVE` arrivano nella console), screenshot con
  `devicectl device capture screenshot`. I crash dell'estensione sono in
  `devicectl device info files --domain-type systemCrashLogs` (`BCWWidgets-….ips`, da copiare con
  `devicectl device copy from`); i "Widgets-….ips" sono di altre app. `-BCWLiveActivityDemoPlan '()'` ora cancella
  anche la prova salvata (prima ripartiva riaprendo l'app).
- Crash con il carattere variabile (novembre 2026, iPhone 15 con iOS 27.0.1): anche dopo la correzione del timer
  l'estensione andava in crash circa una volta su 10 mentre archiviava l'attività, con la stessa firma
  (`encodeAttachedValue` in `CodableAttributedString.Range.encode`; anche sulla 3.2.1 installata, il 29 ottobre). Non
  dipende dal tipo di timer: `Text(timerInterval:)` come `.time`. Prove con ogni avvio di un'attività: Google Sans Flex
  variabile 4 crash su 40, istanze con nome 0 su 40, carattere di sistema 0 su 24; sul simulatore mai. `CTFont`,
  descrittori e `CGFont` hanno hash stabili (provato), quindi la chiave instabile è dentro SwiftUI. Correzione:
  `WidgetFonts.activity`, istanze con nome (Regular, Medium, SemiBold, Bold) in tutta l'attività; il file non ne ha di
  arrotondate, quindi nell'attività niente asse ROND (`TimetableActivityTheme` non lo porta più). I widget tengono il
  variabile con l'asse ROND: il crash non li riguarda. Provati sull'iPhone 15 con `-BCWWidgetProbe 1` (solo DEBUG:
  elenca i widget installati, li ricarica e scrive quante linee temporali e quanti disegni ha fatto l'estensione, con
  `WidgetProbe`): tutti e 7 i tipi installati (Orario piccolo, medio e grande, Lezione in corso, Compiti, Prossima
  verifica, Media) con `-BCWWidgetNowLesson YES` e l'attività spenta, 406 linee temporali e 3.828 disegni in 30 avvii, 0
  crash; il solo Orario grande, in altri 60 avvii tra dati veri e lezione simulata, 0 crash. Non provati gli accessori
  della schermata di blocco. Ricariche ravvicinate nello stesso avvio vengono ignorate: per contare i crash riaprire
  l'app (`devicectl device process launch --console --terminate-existing`) e confrontare i `BCWWidgets-*.ips` in
  `systemCrashLogs`. `devicectl device capture screenshot` non disegna la Dynamic Island né la barra di stato.
- Lo stato porta fino a 4 fasi con `staleDate` alla fine della prima: scaduto, la vista mostra la fase in corso al
  momento del disegno (`TimetableActivityState.phase(isStale:)`). Verificato con l'app chiusa: il passaggio arriva
  puntuale, ma iOS ridisegna una volta sola, quindi senza un altro aggiornamento alla fine della seconda fase il conto
  alla rovescia resta a 0:00. `liveactivitiesd` segna scaduta un'attività non prima di 120 s dall'ultimo aggiornamento
  (visto nei log): nelle prove servono fasi più lunghe di 2 minuti. L'attività finisce solo se l'app gira dopo
  l'ultima lezione (altrimenti la chiude iOS dopo 8 ore).
- "0:00" con l'evento finito (segnalato dall'utente, novembre 2026): è quel limite. Senza server l'unico ridisegno
  senza l'app è quello alla scadenza; il passaggio successivo arriva solo se l'app gira (aperta, aggiornamento in
  background). Provato e scartato (sul simulatore, iOS 27.2, app chiusa): far cambiare la vista da sola con maschere
  fatte da `ProgressView(timerInterval:)`, che senza maschera si aggiorna da sola; dentro `.mask` resta ferma a com'era
  al disegno (anche con `luminanceToAlpha`). Non c'è un'API per programmare un aggiornamento in locale; un'attività
  programmata (`request(…start:)`) sveglia l'app, ma con un avviso obbligatorio (schermo acceso) a ogni passaggio.
  Fatto: la vista mostra sempre la fase in corso al momento del disegno, anche non scaduta (un disegno in ritardo
  mostrava la fase finita); il rinnovo al ritorno nell'app aspetta il passaggio se la fase finisce entro 130 s;
  l'aggiornamento in background si chiede al prossimo passaggio di fase (`nextPhaseStart`), non alle soglie del conto
  alla rovescia, che ne sprecavano uno; anche l'aggiornamento in background delle notifiche riallinea l'attività.
- Avvio programmato (iOS 26, `request(…start:)` con `alertConfiguration` obbligatoria): il prossimo giorno di scuola
  (e oggi, prima della finestra) resta `pending` e parte da solo all'ora indicata anche con l'app chiusa, con un avviso
  (materia, ora, aula). Verificato: parte con ~2 s di ritardo e iOS apre l'app in background ("Activity started"),
  che subito allinea il contenuto. Un'attività in attesa con un altro inizio (orario cambiato) viene rifatta
  (`scheduledStart` negli attributi).
- Larghezza dell'isola compatta (richiesta dell'utente, novembre 2026: il tempo che perde cifre lasciava del vuoto).
  Verificato su iOS 27: l'isola prende la larghezza solo quando iOS ridisegna l'attività, cioè quando l'app la aggiorna
  o, una volta sola, quando scade il contenuto (e non prima di 120 s dall'ultimo aggiornamento, `staleFloor`). Non la
  ridisegnano blocco e sblocco dello schermo. Non funzionano: `TimelineView` nell'attività (resta fermo al primo
  valore), aggiornare dall'estensione (`Activity.activities` lì è vuoto e il processo viene sospeso subito dopo il
  disegno), formati del tempo scritti da noi con `DiscreteFormatStyle` (al posto del testo un rettangolo vuoto: solo i
  formati di sistema vengono disegnati). Quindi `ActivityIslandTimer`: con un ridisegno in arrivo a fine fase il tempo
  tiene le stesse cifre (`.time`: "0:59:59", "09:59"), ma questi testi dopo lo zero ripartono a contare: con il contenuto
  già scaduto (`isStale`, non arriverà altro) si usa `Text(timerInterval:)`, che si ferma a zero, centrato. Sotto i 10
  minuti `Text(timerInterval:)` sempre. Con l'app in vita o l'aggiornamento in background l'isola si stringe:
  `TimetableActivityState.timerStep` cambia a un'ora e a 10 minuti dalla fine (senza, lo stato era uguale e non partiva
  l'aggiornamento) e `nextChange` conta anche quei momenti; non a meno di 2 minuti dalla fine, per non far slittare il
  passaggio di fase. `staleDate` resta alla fine della fase: il passaggio di fase vale più delle cifre.
- Prove sul telefono: orario finto con `-BCWLiveActivityDemo YES`, app chiusa con `devicectl device process terminate`, poi
  rilanciare senza argomenti per ridare l'attività programmata e l'icona. Guardare l'isola tocca all'utente.
- Testi del tempo tagliati (`ActivityTimeWindow`, un `Layout`): con `durationOffset` iOS scrive il segno meno ("-45:12"),
  e sono l'unico modo per cifre sempre uguali. Testo allineato a sinistra, spostato della larghezza di ciò che va
  nascosto (misurata con un `Text` invisibile dello stesso carattere), ritagliato con `clipped()`. Lingua fissa con
  `environment(\.locale)`: `.locale()` sul formato viene ignorato nell'attività.
- Tempo compatto (richiesta dell'utente, novembre 2026; dalla 4.1 è quello di serie e l'interruttore è "Ora estesa",
  `Preferences.liveActivityExtendedTime`, solo su questo dispositivo, Impostazioni › Orario › Attività in diretta, non
  sull'iPad; `TimetableActivityState.compactTime`), solo ai lati della fotocamera: "1h39" (vedi "## 4.1 (dicembre
  2026)" per come sono fatti ore e minuti), "45min" e "15s" (`.units` con una sola unità passa da solo dai minuti ai secondi; da 10 minuti in su `valueLength: 2`,
  quindi "09min"; lingua `pt_PT` perché in italiano l'unità è staccata: "45 min"). Passando da "1min" a "59s" senza
  ridisegno resta un po' di vuoto nell'ultimo minuto. A contenuto scaduto si torna a `Text(timerInterval:)` ("9:59"):
  nessun formato compatto di sistema si ferma a zero (`.components` su `dateRange` non si aggiorna proprio, verificato).
- Misure dell'isola compatta (novembre 2026, iOS 27.0): iOS tiene il lato sinistro largo almeno il 75% di quello destro
  (39 su 52 punti con "45:07", 49,5 su 66 con "1:00:02"): con tempi lunghi tra la forma e la fotocamera resta spazio.
  Visto 2 volte su circa 15 avvii di una prova: forma e tempo spostati di 8 punti verso la fotocamera e tagliati (prima
  cifra del tempo quasi sparita), finché non parte un'attività nuova. Non riprodotto a comando (né reinstallando, né con il
  processore sotto carico); tocca anche la forma, che non c'entra con il tempo. Non provato con il codice di prima.
  Provati sull'iPhone 15 con l'app chiusa e guardati dall'utente: `0:59:xx`, `1h39`, passaggio alla tazzina a fine fase.
  L'aggiornamento in background sul simulatore non esiste e sul telefono non è stato provato.
- Avvio e fermata: Impostazioni › Orario › Attività in diretta (sottopagina dalla 4.1) (`Preferences.liveActivities`, di serie sì, solo su
  questo dispositivo); pulsante a icona nella `TimetableNowCard` (pieno quando è in corso). Fermata a mano o tolta
  dalla schermata di blocco, quel giorno non riparte da sola (`liveActivityStoppedDay`); avviata a mano resta anche
  senza avvio automatico. Senza permesso (`areActivitiesEnabled`) l'interruttore è spento e c'è il collegamento alle
  Impostazioni di iOS, il pulsante della card sparisce.
- Scelta per evento (richiesta dell'utente, 3.3; `LiveActivityChoice`, `TimetableEntry.liveActivity`, nell'istantanea
  `WidgetSnapshot.Event.liveActivity`): nell'editor (anche per gli intervalli) "Segui default" (`nil`), "Mostra",
  "Non mostrare", una voce con il menu (in un gruppo di pulsanti a tre "Segui default" veniva troncato). Salvando
  vale come gli altri dettagli: con eventi dello stesso nome si sceglie se applicarla a tutti (`SharedFields`).
  `TimetableActivityPlan(snapshot:day:showsByDefault:)` tiene gli eventi con "Mostra" e, se `showsByDefault`
  (avvio automatico acceso o attività avviata a mano oggi), quelli che seguono l'impostazione; quelli con "Non
  mostrare" mai, come se non ci fossero (tra due eventi mostrati al loro posto c'è l'attesa del successivo, come
  un'ora libera). Con l'avvio automatico spento l'attività parte da sola solo per gli eventi con "Mostra" (non nella
  demo). Autotest in `WidgetSelfTest`. Il web non conosce il campo: se il web salva l'orario lo perde.
- Viste: schermata di blocco = scheda sul contenitore della superficie con il colore della materia come accento
  (forma con la sigla, etichetta, titolo, aula e docente, tempo, barra con gli orari, pillola della successiva);
  Dynamic Island sempre con i ruoli scuri: compatta = forma con l'iniziale e tempo, minima = anello di avanzamento con
  l'iniziale, espansa = etichetta e posizione ai lati della fotocamera, sotto la scheda più compatta. Niente
  `minimumScaleFactor` nell'isola (tagliava invece di rimpicciolire).
- Compatta secondo le linee guida di Apple (richiesta dell'utente, 3.2.1: il contenuto attaccato alla fotocamera, la
  forma concentrica con l'isola): `contentMargins` in `TimetableLiveActivity`, una sola chiamata per regione (una
  seconda chiamata per la stessa regione sostituisce la prima e azzera gli altri lati, verificato). Forma da 26 a
  `compactMargin` (5,33 = (36,67 − 26) / 2) da sinistra, sopra e sotto; tempo allineato verso la fotocamera, a
  `compactTextMargin` (8, cifre a 9,7 punti dal bordo: con 5,33 erano troppo vicine, scelta dell'utente); 0 punti tra
  contenuto e fotocamera (fotocamera ~126 punti). Prima: forma a 9 punti da sinistra e 6,3 sopra, 6,7 e 10 punti di
  vuoto accanto alla fotocamera. L'espansa resta com'era (scelta dell'utente: provata una versione attorno alla
  fotocamera, con forma e tempo negli angoli e i testi sotto la fotocamera, e scartata). Nell'espansa le regioni ai
  lati sono larghe quanto il contenuto e ritagliate con angoli di ~12 punti, quella al centro sta sotto la fotocamera
  con lo stesso spazio dai due lati; margini di sistema di 18 punti. Misure con lo screenshot dello strumento del
  simulatore (3 px per punto). Sul simulatore la schermata di blocco passa sempre `colorScheme` scuro (testo bianco
  su questo sfondo), anche in tema chiaro: la scheda chiara si vede solo nella galleria. `simctl io screenshot` non disegna la Dynamic Island: usare lo screenshot dello strumento del
  simulatore. Dopo due LOCK il simulatore può restare nello schermo sempre acceso (cifre "1:--", i tocchi non lo
  svegliano): un terzo LOCK lo sveglia.
- Altre attività: solo il download di Gemma 4 (5.0, vedi "Funzioni intelligenti"). Le verifiche del giorno sono già nella stessa attività; un conto alla rovescia verso una
  verifica di un altro giorno non sta nelle 8 ore di un'attività (c'è il widget "Prossima verifica").
- Prove (solo DEBUG): `-BCWWidgetGallery YES` apre nell'app la galleria dei widget (stesse viste, dimensioni reali) con
  `-BCWWidgetGalleryScheme light|dark`, `-BCWWidgetGalleryLook fullColor|accented|vibrant`,
  `-BCWWidgetGalleryKind timetable|now|agenda|average|nextTest`, `-BCWWidgetGallerySource app|sample|signedOut|empty`
  (stati vuoti; nell'esempio il sabato e la domenica hanno le lezioni del lunedì, per vedere la giornata in corso) e
  `-BCWNowMinute N` (i timer seguono comunque l'ora vera). `-BCWWidgetNowLesson YES` sposta gli orari
  dell'istantanea perché la prima lezione di oggi sia cominciata da 20 minuti: così i widget veri mostrano la lezione
  in corso a qualsiasi ora (rilanciare l'app senza l'argomento per tornare ai dati veri).
  `-BCWWidgetGalleryKind live` mostra solo l'attività in diretta (schermata di blocco e isola, tutte le fasi).
- Prove dell'attività (solo DEBUG): `-BCWLiveActivityDemo YES` la avvia con un orario finto attorno a adesso (prima
  lezione tra N secondi, lezioni da 2N, un intervallo da N, verifica alla seconda con un intervallo sovrapposto da mezza
  N; `-BCWLiveActivitySeconds N`, 60 di serie, almeno 130 per vedere i passaggi a tempo), `-BCWLiveActivityLessonLeft S`
  con la prima lezione già in corso che finisce tra S secondi (N maggiore di S/2; 3610 e 610 per il tempo che perde
  cifre, con `-liveActivityExtendedTime YES` per il formato esteso; `simctl terminate` per provare senza aggiornamenti:
  in background l'app viene sospesa comunque dopo pochi secondi), `-BCWLiveActivityDemoStart S` la programma tra S
  secondi (poi chiudere l'app). La prova resta salvata (`BCWLiveActivityDemoPlan`) finché non finisce, perché iOS riapre l'app
  senza argomenti; il pulsante della card la ferma come quella vera, e `-BCWLiveActivityDemoPlan '()' -liveActivities NO`
  chiude tutto (prima di lasciare il simulatore condiviso: un'attività in attesa parte anche giorni dopo). I messaggi `BCW-LIVE` nella console dicono cosa
  viene richiesto, aggiornato e chiuso. Isola espansa: pressione lunga (`touch_path` di ~1 s) sull'isola con l'app in
  secondo piano. La presentazione minima non si vede sul simulatore: con due attività della stessa app l'isola resta
  compatta (verificato) e non c'è un'altra app con attività (niente Orologio); si vede nella galleria.

## iPad
- Richiesta dell'utente (ottobre 2026): sull'iPad non più l'app dell'iPhone allungata ma un ibrido tra la versione web
  desktop e l'app iOS, con le stesse funzioni. L'iPhone non cambia: tutto ciò che è nuovo dipende da
  `windowClass == .regular` (sempre `.compact` sull'iPhone, anche in orizzontale) o da `WindowClass.isPad` (costante).
- Classe della finestra (`App/WindowLayout.swift`): `regular` = iPad con classe orizzontale regolare e finestra da 700
  punti (si torna `compact` sotto 680); `railExpands` da 1100 (sotto 1080). Le misura `WindowLayoutReader` in `RootView`
  (dopo `overlayHost`, così valgono anche per menu e avvisi), senza animazione. Ambiente: `windowClass`, `railExpands`,
  `pageGutter` (16, 24 in regular, messo da `MainTabView`; lo leggono `pagePadding`, `ChipRow`, `CalendarBar`,
  `TopAppBar`). Nei fogli (`m3Sheet`) tornano `compact` e 16: dentro un foglio si usa il layout del telefono.
- Shell (`MainTabView.shell`): sull'iPhone la `TabView` da sola, come prima. Sull'iPad la `TabView` sta sempre nello
  stesso posto e accanto ci sono, facoltativi, `WideTopBar` e `NavigationRail` (`App/WideShell.swift`): cambiando
  classe o Liquid Glass pile di navigazione, giorni scelti e pagine aperte restano. Il pannello è ritagliato da
  `PanelShape`, che fuori dalla finestra larga senza Liquid Glass ritaglia la `TabView` più le zone non sicure attorno
  (la finestra intera), cioè nulla: con un raggio 0 tagliava la barra delle schede di vetro e gli sfondi nella zona
  dell'indicatore della Home; con un rettangolo enorme il contenitore del ritaglio usciva dalla finestra e UIKit non
  vedeva più l'angolo dei controlli della finestra (freccia indietro sotto i tre pallini, verificato).
- Sezioni di Tu (`App/AppSection.swift`: titoli, titoli brevi, icone, colori, gruppi e conteggi come
  `sections-meta.js` del web) come `Tab` solo sull'iPad, in `TabSection` con `.tabPlacement(.sidebarOnly)` (anche sul
  gruppo, altrimenti la barra in alto mostrava la freccia ›), dopo Cerca, così gli indici della barra non cambiano.
  Nella finestra stretta sono `.hidden`: con più di 5 schede la barra in basso di sistema (Liquid Glass) metteva
  "Altro" al posto di Cerca (verificato).
  Tornando `compact` la sezione aperta passa nella pila di Tu (`AppNavigation.pendingSection`); `openSettings` apre le
  Impostazioni in Tu dalla barra superiore o dalla barra laterale. `-BCWOpenPage <sezione>` in regular sceglie la sezione.
- Senza Liquid Glass, finestra larga (come il web da 840 px): barra superiore (logo, ricerca generale che apre la
  scheda Cerca, X o Esc per tornare alla scheda di prima, Aggiorna, Impostazioni, avatar), barra di navigazione da 96
  punti con le etichette brevi o espansa da 264 con i gruppi e i conteggi (fissa da 1100 se l'utente non l'ha ridotta,
  `railCollapsed`; sotto si apre sopra il pannello con il velo), pagina in un pannello `surface` con angoli `radii.xl`
  su `surfaceContainer`. La barra delle schede di sistema passa a `UITabBarController.Mode.tabBar` (`TabSidebar`):
  con la sola barra laterale nascosta UIKit la riapriva allargando la finestra.
- Con Liquid Glass: `TabView` `.sidebarAdaptable` (barra delle schede in alto, barra laterale con le sezioni),
  intestazione con logo e account (apre il cambio account), in fondo Impostazioni e Aggiorna. Aggiorna non legge
  `isRefreshing`: lì dentro (ospitato da UIKit) qualsiasi lettura dello stato faceva segnalare a SwiftUI un ciclo
  nel grafo degli attributi a ogni apertura della barra laterale (verificato). Le pagine principali in regular hanno
  `.inline`, `toolbar(removing: .title)` e il titolo grande fermo sotto la barra (`GlassPageTitle` in `pageChrome`):
  con la barra delle schede in alto `.inlineLarge` non mostra il titolo e `.large` restava compresso dopo aver acceso
  Liquid Glass dalle Impostazioni (verificato). Nella Dashboard l'avatar sta tra le azioni; giorno in grande e
  "Domani"/"Oggi" stanno nel contenuto come con Material.
- Pagine (`Design/Adaptive.swift`): `widthAtLeast(soglia, isOn:)` misura un `Bool` con isteresi di 24 punti, sempre
  falso fuori da regular; `SplitPage`/`SplitSide`/`splitMainPadding` (colonna laterale con il margine della pagina a
  sinistra e 12 verso la principale; principale con 12 e il margine della pagina, larga al massimo 980, sotto 40),
  `AdaptiveColumns`, `readableWidth`. Ogni pagina ha due disposizioni: affiancata da 792 punti di pagina (spenta sotto
  768), altrimenti quella del telefono con margini da 24. Lo stato resta nella vista, sopra il ramo.
- Dashboard: affiancata = colonna laterale da 380 (settimana o mese fermi in cima, sotto "Nei prossimi giorni", che
  scorre) e il giorno a destra (largo al massimo 760, con il gesto del cambio di giorno, l'aggiornamento e il ritorno
  in cima). In regular "Nei prossimi giorni" c'è anche nella vista Calendario (come il web largo).
- Orario: Lista affiancata come la Dashboard, con `TimetableWeekOverview` (riepilogo della settimana: una riga per
  giorno con lezioni, orario e barrette colorate dei blocchi; sabato e domenica solo con eventi) sotto la settimana.
  Vista Giorno da 700 punti = la settimana (`TimetableTimeline` con più giorni, ore da 52 punti, in una card
  `surfaceContainerLow`; lunedì–venerdì più sabato e domenica se scelti o con eventi), da 1000 con il mese e il
  riepilogo in una colonna da 320. La settimana cambia con l'asse condiviso (`DayPage` con la chiave del lunedì),
  senza scorrimento di lato sulla griglia; "Oggi" sta nella barra (la settimana non ha il giorno in grande) e il
  pulsante della vista dice "Vista Settimana". Le verifiche senza lezione le mostra la griglia (`swipe == nil`). In
  modifica la barra di navigazione resta (M3 vieta la barra degli strumenti con quella in basso, non con quella
  laterale) e le istruzioni dicono che si sposta anche in un altro giorno. Con il titolo fermo non serve lo
  scorrimento fermo della vista Giorno del telefono.
- Prove (solo DEBUG): `-BCWWindowClass compact|regular`, `-railCollapsed YES|NO`, `-BCWFakeWindow 1180x820` (l'app in una
  finestra finta di quella misura, rimpicciolita: con le finestre di iPadOS 26 `requestGeometryUpdate` risponde che
  la modalità delle finestre non consente di cambiare orientamento e `simctl` non ruota il simulatore; ritagliare
  1640 × 1140 px in alto dallo screenshot), `-BCWOrientation landscape|portrait` (funziona sull'iPhone),
  `-BCWScript "5:glass=YES;8:class=compact"` (comandi ai secondi indicati, scritti nella console come `BCW-SCRIPT`:
  `glass`, `tab`, `class=compact|regular|auto`, `orientation`, `sidebar=open|close`, `action=settings|rail|search`,
  e per Dashboard e Orario `next`, `prev`, `scroll`, `top`, `nextweek`, `editing`, `mode`; `notice` apre la prima
  comunicazione nella Bacheca affiancata, `loginmode` e `loginfocus` cambiano modulo e danno il fuoco nell'accesso,
  `timepicker` e `timetyping` aprono il selettore dell'orario e passano ai numeri; `press=Etichetta` attiva un elemento
  come VoiceOver, `custom=Etichetta|Azione`, `type=testo`, `ax=filtro` elenca le etichette, `navbars` le barre di
  navigazione con i margini degli angoli). Servono quando lo strumento del simulatore non ha il permesso di toccare. Un'azione arriva solo alle viste già presenti: aspettare che il foglio sia
  aperto prima della successiva (qualche secondo).
- Controllo dell'iPhone: screenshot prima/dopo (Dashboard, Orario Lista, Giorno e modifica, Voti, Tu, Bacheca,
  Aspetto, con e senza Liquid Glass) identici al pixel tranne la barra di stato; autotest dell'orario e dei widget PASS.
- Seconda finestra dell'iPad: `AppModel.bootstrap()` si fa una volta sola (`didBootstrap`).
- Finestre di iPadOS 26 (provate trascinando l'angolo con lo strumento del simulatore, `touch_path` dall'angolo in basso
  a destra della finestra verso il centro; i tre pallini in alto a sinistra: il verde torna a tutto schermo): sotto
  700 punti torna il layout del telefono, la sezione aperta passa in Tu e riallargando resta lì. Le barre in cima
  disegnate dall'app (`TopAppBar`, `SearchAppBar`, `WideTopBar`) si spostano per i controlli con
  `avoidsWindowControls()` (`Design/Adaptive.swift`): legge dalla finestra UIKit
  `edgeInsets(for: .safeArea(cornerAdaptation: .horizontal/.vertical))` e sposta il contenuto se la barra tocca
  l'angolo; a tutto schermo no (iPadOS riserva ancora l'angolo, ma i controlli non si vedono e le barre di sistema non
  si spostano). `containerCornerOffset` di SwiftUI non bastava: nelle finestre non spostava nulla (verificato).
- Non verificata la rotazione vera: con le finestre `requestGeometryUpdate` viene rifiutato e lo strumento del
  simulatore non ruota; l'orizzontale è provato con la finestra finta. Con `-BCWWindowClass compact` e Liquid Glass
  la barra delle schede resta in alto, perché la classe di dimensione vera è ancora regular (con la finestra stretta
  vera è in basso).
- Voti: affiancati = media (anello da 168) e andamento in una colonna da 380, schede, filtro e voti a destra (larghi al
  massimo 760); in colonna da 640 punti di contenuto media e andamento uno accanto all'altro. Materia: colonna da 360
  con media, periodi e obiettivo, a destra il grafico (alto 240) e i voti.
- Tu: le voci delle sezioni vengono da `AppSection` (titoli, icone, colori, sottotitoli, conteggi) e in regular
  scelgono la sezione nella barra di navigazione (`AppNavigation.select`), anche "Da vedere" e le statistiche delle
  assenze. Affiancata: profilo (320) accanto a statistiche e "Da vedere", gruppi in `AdaptiveColumns(320)`; in colonna
  regular gruppi in `AdaptiveColumns(300)`; sul telefono com'era.
- Bacheca: affiancata come la posta del web: elenco da 380 (ricerca e chip in cima) e la comunicazione scelta in un
  pannello `surfaceContainerLow` con angoli `radii.xl` (`NoticeDetailView(insets:)`, `.id` per comunicazione: si
  segna come letta aprendola), altrimenti "Nessuna comunicazione aperta". Sottotitolo "N da leggere" in regular.
- Impostazioni: affiancate = pannelli in una colonna da 320 (`ListRowButtonStyle(selected:)`, `NavigationRow` senza
  freccia) e il pannello scelto a destra (largo al massimo 640). Il contenuto della pagina Account è `AccountContent`,
  usato anche dal pannello Account. `AppNavigation.settingsPane` sceglie il pannello (`-BCWOpenPage impostazioni-x`
  in regular). Liquid Glass acceso dal pannello Aspetto: la pagina resta (verificato).
- Elenco e dettaglio che si richiudono (Bacheca, Impostazioni): tornando in colonna il dettaglio scelto passa nella pila;
  tornando larghi si chiude da sé (`dismissesWhenSplit`) e ricompare accanto all'elenco. Lo fa il dettaglio, non la
  pagina sotto: una pagina coperta da un'altra nella pila non si ridimensiona e non se ne accorge (verificato).
- Sezioni: Scrutini (riepilogo a sinistra), Anni precedenti (archivio sul web a sinistra), Assenze (contatori, avviso e
  filtri in `FlowLayout` in 340, mesi a destra) e Lezioni (scelta e mese di `CalendarBar(showsDots: false)` o le
  materie in 320, a destra il giorno o le card) affiancate; mesi delle assenze, giorni dell'Agenda (ricerca sulla riga
  del periodo), docenti del Materiale e risultati della ricerca in colonne; Note, Materie e Libri in `readableWidth()`;
  Calendario con le due card affiancate da 640 punti. `CardGrid` è una griglia adattiva in regular.
- Ricerca nelle pagine: in regular il campo è sempre nel contenuto (`PageSearchBar`), anche con Liquid Glass
  (`GlassLocalSearch` mette `.searchable` solo in compact).
- Fogli: `m3Sheet(size: .form | .page)` sull'iPad dà `presentationSizing` e toglie la maniglia; `m3Detents` mette i
  rilevamenti solo sull'iPhone (sull'iPad un rilevamento medio accorciava il foglio lasciandolo in basso). `.page`:
  generatore, verifiche nascoste, palette su una serie, Safari degli anni precedenti; il resto `.form`, anche il cambio
  account (con `.form.fitted` uno `ScrollView` misura troppo poco: restava tagliato; anche una `PresentationSizing`
  propria con l'altezza misurata non funziona, perché il sistema chiede la misura una volta sola all'apertura e una
  `NavigationStack` dichiara altezza 0: il modulo resta più alto del contenuto). Selettori della data e dell'orario
  (`PickerPresentation`): sull'iPad `.fitted` largo 360; passando ai numeri il foglio non si rimpicciolisce, quindi i
  pulsanti restano in fondo (`Spacer` solo sull'iPad). Il tastierino numerico dell'iPad è un riquadro sopra il campo.
- Accesso: in regular da 760 punti una card `surfaceContainer` (angoli `radii.xli`, larga al massimo 1040) in due
  colonne: logo, titolo e spiegazione del modulo (i due testi sovrapposti, così la card non cambia altezza) con
  `LoginArt(wide:)`, a destra gruppo e modulo; sotto affiliazione e server. Niente disposizione compatta con la
  tastiera. Nei fogli (aggiungere un account, account BCW) resta quella del telefono.
- Attività in diretta anche sull'iPad: con iPadOS 26.3 `areActivitiesEnabled` è vero e l'attività compare nella
  schermata di blocco (verificato con `-BCWLiveActivityDemo YES`, pulsante LOCK due volte). Impostazione e pulsante
  della card "Adesso" restano; il testo dell'impostazione sull'iPad non parla della Dynamic Island.
- Menu di Material (`MenuPanel`): un menu più alto dello spazio sotto e sopra il pulsante (gli orari a mezz'ora
  dell'editor) sta dal lato più ampio e scorre, aperto sulla voce scelta. Prima partiva sotto il pulsante alto quanto
  tutto il contenitore e usciva dal fondo (nei moduli dell'iPad tagliato, sull'iPhone fuori dallo schermo).
- La Dashboard segue la larghezza (titolo abbreviato) solo in compact; in regular la misura resta in un
  `UnobservedValue`.
- Le conversioni delle schede per la finestra stretta (sezione in Tu, ricerca chiusa) valgono solo nel passaggio da
  regular a compact, non all'avvio: all'avvio sull'iPhone toglievano la scheda Cerca di `-BCWTab search`.
- Provati a mano sull'iPad (strumento del simulatore): spostamento di un evento da un giorno all'altro nella settimana,
  editor e selettori dal modulo, cambio di settimana, menu della barra di navigazione sopra il pannello, pressione
  prolungata su Tu (cambio account), comunicazione aperta accanto all'elenco e allegato in QuickLook, finestre
  ridimensionate con Material e con Liquid Glass. Non verificati: file e foto scelti dai fogli centrati, l'evento nel
  Calendario da un foglio, iPad mini e 13 pollici.

## Prestazioni
- Eventi, assenze e giorni del calendario per giorno: usare `model.events(on:)`, `absences(on:)`, `calendarStatus(on:)`,
  che leggono indici ricostruiti quando cambiano i dati. Confrontare le date con `isSameDay` su tutto l'elenco è lento
  (il calendario di Foundation dominava i profili) e le celle del calendario lo fanno a ogni aggiornamento.
- Nelle viste calcolare gli elenchi una volta per aggiornamento (`let` nel `body`, o una struttura come
  `DayDetail.Content` e `SearchView.Results`), mai in proprietà calcolate richiamate più volte o dentro le righe.
- Niente `@State` con misure che cambiano di continuo (`onGeometryChange` di un `CGFloat`): ricalcola la pagina a ogni
  fotogramma; misurare solo il passaggio che serve (`Bool`).
- Misure che cambiano a ogni fotogramma e servono solo in certi momenti vanno in
  `UnobservedValue`, non in uno `@State` osservato: altrimenti l'intera pagina si ricalcola a ogni fotogramma.
- Valori osservati che cambiano a ogni fotogramma (es. lo spostamento del dito di `DaySwipe`) si leggono in un
  modificatore piccolo (`DayDragEffect`), non nel corpo del contenitore: lì ogni movimento ricostruiva e
  reimpaginava l'intero giorno (Dashboard con il thread principale sempre occupato trascinando).
- `.card()` mette l'ombra sulla sola forma di sfondo: un'ombra sull'intera vista va ricalcolata dal contenuto.
- Le viste con chiusure tra i parametri (giorni successivi, giorni dell'orario, giorni della barra del calendario)
  sono `Equatable` e usate con `.equatable()`: altrimenti ogni aggiornamento della pagina le ricalcolava tutte.
- Righe con una colonna fissa a sinistra (data, casella) e testo a destra: `LeadingColumnLayout`, non
  `HStack(alignment: .top)`. L'`HStack` misura i figli più volte con larghezze di prova e, con testi su più righe e
  righe annidate, il cambio di giorno della Dashboard passava quasi tutto il tempo lì ("Nei prossimi giorni").
- Animazioni continue (che non finiscono mai) con Core Animation, non con `TimelineView(.animation)`: quella
  aggiorna la vista a ogni fotogramma finché si vede. L'onda di `WavyProgress` è un `CAShapeLayer` animato
  (`MovingWave`): con la lezione in corso l'Orario fermo teneva occupato il thread principale per circa un quinto
  del tempo, ora quasi zero.
- Per misurare: build Release per il simulatore con `SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG`, un aggancio temporaneo
  che ripete l'interazione e `sample <pid> 8` sul processo del simulatore, poi sommare i campioni per funzione dell'app.
  L'impaginazione finisce sotto chi chiede per primo una misura (il `primaryMinimum` di un `safeAreaInset`, il
  `GeometryReader` di `WavyProgress`): lì non è lavoro doppio, le misure dopo usano la cache. Il simulatore condiviso
  con altre compilazioni dà numeri molto variabili (anche 30–60% per la stessa build): confrontare più giri.

## Sistema di design (Material 3 Expressive, `BCW/Design/`)
- `ThemeStore.shared` (`@Observable`): preferenze di Aspetto (accento, stile dei colori, contrasto, angoli, movimento,
  testo arrotondato, `liquidGlass`) e ruoli di colore. Le viste che leggono `Theme.x` si aggiornano da sole.
  I colori si generano come sul web: JavaScriptCore esegue `Resources/Scripts/material-color-utilities.js` e
  `bcw-theme.js` (`BCWTheme.build`/`swatch`), risultato in cache in UserDefaults (`themeCache`). In `init` non
  configurare le barre di sistema (ricorsione su `ThemeStore.shared` → crash all'avvio).
- Colore di serie (richiesta dell'utente, 5.0, come su Android): viola `#6750a4` (`defaultAccent`, "Viola (BCW)"), quello degli
  screenshot della pagina di BCW; ha preso il posto del vecchio Viola (`#8a4fb0`) e l'ordine dell'elenco non cambia. I suoi ruoli
  stanno in `ThemeDefaults` (cambiandolo si ricalcolano con `bcw-theme.js`) e in `WatchThemes.json`. Chi aggiorna con Mattone
  (`#a23e2f`, il colore di serie di prima) passa al viola una volta sola per dispositivo (`accentColorDefaults42`,
  `ThemeStore.adoptNewDefaultAccent`, prove nell'autotest dell'orario), anche se l'aveva scelto; scelto dopo, resta. Con l'account
  BCW il cambio arriva agli altri dispositivi; entrando per la prima volta in un account fermo a Mattone vince il server.
  Verificato sul simulatore aggiornando dalla build di prima: Mattone diventa viola, e rimesso a mano resta dopo il riavvio.
- Font: `Resources/Fonts/GoogleSansFlex.ttf` (assi wght, opsz, ROND via CoreText), `Font.m3(size, weight:)`,
  `Font.m3(role)`, `Font.numeral`. Icone: Material Symbols Rounded come SVG template `m.<nome>` in
  `Assets.xcassets/Material` (`Icon`, `Image.m`, `Label(_:icon:)`). Forme: `MaterialShape`/`Shaped`, `LoadingIndicator`.
- Componenti: `Controls.swift` (`.m3(...)` pulsanti, `IconButton`, `FAB`, `SegmentedButtons`, `FilterChip`, `Pill`,
  `M3ToggleStyle`, `M3Stepper`, `M3SearchBar`), `Lists.swift` (`ListGroup` con angoli per cella, `ListRow`,
  `ToggleRow`, `SelectRow`, `NavigationRow`, `FormField`/`FormFieldValue` per i campi con l'etichetta sopra come nei
  fogli del web…), `Overlays.swift` (`.overlayHost()`: menu `AppMenu`/`MenuItem`,
  `.m3Dialog`, toast; con Liquid Glass i menu sono `Menu` di sistema), `Page.swift`.
- Selettore della data (`DatePicker.swift`, `M3DatePickerSheet`): modale di Material 3 con la data in grande,
  griglia del mese (scorrendo di lato si cambia mese) e griglia di mesi e anni; Oggi, Annulla, OK. Lo apre anche
  `DateField` (pillola con la data, `Controls.swift`; riporta nel suo `range` la data scelta).
- Selettore dell'orario (`DatePicker.swift`, `M3TimePickerSheet`): modale di Material 3 a 24 ore, ore e minuti in due
  riquadri e quadrante (ore su due anelli, fuori 0–11 e dentro 12–23; scelta l'ora si passa ai minuti), con l'icona
  della tastiera per scriverli. Lo apre `TimeField` (editor degli eventi, generatore, intervalli).
- Niente controlli di sistema invisibili sopra un campo (`DatePicker`, `ColorPicker` con opacità quasi zero): non si
  aprivano più al tocco e se ne intravedeva il testo. Un pulsante apre un foglio (selettori di Material 3; per il
  colore d'accento qualsiasi `UIColorPickerViewController` in `SettingsView`).
- Login (`LoginView`): con la tastiera aperta la disposizione è compatta e in alto, con logo piccolo e titolo su una
  riga, il gruppo Classeviva/Account BCW, campi e "Accedi"; "Prova la demo" e le note tornano chiudendo la tastiera.
  La disposizione segue la tastiera visibile (notifiche di UIKit), non il campo attivo: cambiando modulo con la
  tastiera aperta il cursore passa al campo corrispondente (al giro dopo) e la tastiera resta. Un tocco nello spazio
  vuoto la chiude. Note in basso ridotte (richiesta dell'utente, novembre 2026): con un accesso già fatto
  (`alreadySignedIn`: aggiunta di un account, account BCW dalle Impostazioni, primo account da abbinare) nessuna; con
  Classeviva l'affiliazione e "Rivedi l'introduzione" (3.3.1, come il web: `Onboarding.shared.present()`); con
  l'account BCW anche "Usa un altro server BCW" (senza l'indirizzo); i due collegamenti affiancati, uno sotto
  l'altro se non ci stanno (`ViewThatFits`). La spiegazione
  di ogni modulo (`footerText`) resta solo nella card larga dell'iPad. Le note occupano sempre l'altezza delle più
  lunghe tra i due moduli (copie nascoste in uno `ZStack` allineato in alto): cambiando Classeviva/Account BCW il
  resto, centrato, non si sposta.
  Nella disposizione compatta logo e titolo sono centrati sulle maiuscole (allineamento `capCenter`): con le linee di
  base allineate il titolo, più piccolo, stava in basso; centrato a misura sembrava alto (segnalato dall'utente: accanto
  alla scritta pesante e alla barra più in basso), quindi il titolo sta 2 punti più in basso (centro delle maiuscole
  del titolo all'altezza del centro della barra, verificato al pixel).
  Con la tastiera chiusa tra la barra e le maiuscole del titolo c'è lo stesso vuoto che tra la scritta e la barra
  (`titleSpacing`, dalle misure dei due caratteri; segnalato dall'utente: con 10 punti la barra sembrava più vicina al
  titolo). Verificato al pixel sull'iPhone 17: 20 punti sopra e sotto la barra.
  Intestazione unica nelle due disposizioni (`header`, `AnyLayout` tra `VStackLayout` e `HStackLayout`): il logo è
  sempre `BCWLogo(size: 64)` rimpicciolito da `ScaledLogo` (`scaleEffect` più `ScaledLayout`, che occupa la misura
  rimpicciolita, riporta la guida `capCenter` alla stessa scala e anima la scala). Prima le due intestazioni si
  scambiavano in dissolvenza e il logo andava a scatti (segnalato dall'utente). Con la tastiera chiusa la barra sta
  sotto la scritta, come nell'introduzione e nell'icona; aperta, a destra (richiesta dell'utente): `BCWLogo(stacked:)`
  usa anch'esso `AnyLayout`, quindi la barra si sposta con la molla. Un titolo che va a capo in almeno una delle due
  disposizioni (quindi cambia allineamento, `reflows`) non scorre: sparisce subito e ricompare nel posto nuovo dopo
  0,22 s, a movimento quasi finito (`.id(compact)`, transizione asimmetrica). Uno che sta su una riga in tutte e due
  si sposta con la molla, senza dissolvenza (richiesta dell'utente: la dissolvenza solo quando cambia allineamento). Un titolo che sta su una riga resta a misura piena (`fixedSize`, con la larghezza misurata con UIKit e
  quella dell'intestazione in `headerWidth`): durante la molla andava a capo o veniva troncato; uno più lungo va a capo
  (fino a 3 righe), centrato sotto il logo, allineato a sinistra accanto al logo piccolo con il blocco centrato sulle
  maiuscole. Provati sul simulatore con `-BCWLoginTitle testo` (solo DEBUG, sostituisce il titolo) e
  `-BCWScript "12:action=loginkeyboard"` (solo DEBUG, fa come se la tastiera si aprisse o chiudesse: dopo un riavvio il
  simulatore usava la tastiera del Mac e quella su schermo non compariva). La tastiera non
  restringe lo `ScrollView` (`.ignoresSafeArea(.keyboard)`, non nella card larga dell'iPad): il suo spazio è un
  `safeAreaPadding` in fondo animato con la stessa molla; prima il contenuto, centrato, saltava in alto di circa 100
  punti in un fotogramma prima dell'animazione (visto nella registrazione). Sul simulatore la prima comparsa della
  tastiera ferma lo schermo per circa 0,1 s (caricamento della tastiera).
- Componenti propri di M3 Expressive (`Expressive.swift`): `SearchAppBar`, `AccountAvatarButton`, `FABMenu` (con
  Liquid Glass `GlassFABMenu`: pulsante di vetro tinto di 60 punti, come il pulsante di ricerca della barra delle
  schede e allineato sopra di esso, da cui escono le voci come pillole di vetro con `glassEffectID` nello stesso
  `GlassEffectContainer`. Non un `Menu` di sistema: chiudendosi, il vetro scuro del menu rientrava senza tinta (nero
  fino alla fine). Né `glassEffect(.interactive())` né `.buttonStyle(.glassProminent)` si allungano trascinando in
  SwiftUI (crescono soltanto): limite accettato dall'utente, niente allungamento fatto a mano. Non può fondersi con la
  barra delle schede di sistema, il cui vetro non sta nello stesso `GlassEffectContainer` delle viste dell'app), `FloatingToolbar` (vivace = modalità temporanea; con Liquid Glass
  in vetro) con `ToolbarIconButton`/`ToolbarTextButton`, `PrimaryTabs`, `ConnectedButtonGroup` (etichette libere),
  `SegmentedSection` (intestazione comprimibile + `ListGroup`) con `SegmentCell`, `StatusChip`, `DateBadge`, `TabChrome`
  (una pagina nasconde la barra delle schede: modifica dell'orario, ricerca; va rimesso a `false` in `onDisappear`).
  Linee guida M3: la barra degli strumenti non va insieme alla barra di navigazione, per questo in modifica la barra
  delle schede sparisce; il menu del FAB ha 2–6 voci.
- Pagine: `pageChrome(title, …) { azioni }`. Con Liquid Glass usa titolo e barra di sistema (`.inlineLarge` per le
  pagine principali, `isRootPage`); con Material nasconde la barra e mette `TopAppBar` + titolo grande nel contenuto.
  Fogli: `sheetChrome` + `.m3Sheet()`, con gli angoli del sistema: `presentationCornerRadius` vale anche per gli
  angoli in basso, che così non seguivano più la curva dello schermo. Con Liquid Glass un pulsante di `sheetChrome` già nella barra non si riattiva cambiando `disabled` (era "Salva" nell'editor, iOS 27, verificato): `toolbarID` lo fa rifare. `MainTabView`: con Material la `M3NavigationBar` è sovrapposta (TabView e
  NavigationStack non propagano `safeAreaInset`), lo spazio in fondo arriva con `bottomBarInset`. È flottante (richiesta dell'utente, 3.3, come l'app Passi di Google nello screenshot): una pillola di 56 punti con i nomi delle schede; quella aperta è piena nel primario con l'icona e la pillola scivola con `matchedGeometryEffect`. `CountBadge` ha `geometryGroup()`: senza, spostandosi con un'animazione il numero si staccava dal cerchio (visto dall'utente sull'iPhone).
- `ListGroup`: prima e ultima voce con angoli ampi (`li`), quelle in mezzo stretti (`xs`). Gli angoli vanno passati
  anche direttamente allo sfondo della voce: un modificatore applicato a un `Subview` fuori da `.environment` legge
  ancora i valori dell'ambiente esterno (prima tutte le voci avevano gli angoli ampi).
- Colore d'accento dei componenti UIKit (barra delle schede, pulsanti e menu di sistema, avvisi): `Theme.applyTint()`
  dà alle finestre il `primary` del tema, a ogni cambio di aspetto e all'avvio (`RootView.task`). Nel catalogo non c'è
  più `AccentColor` (era il vecchio rosso-arancio, che compariva con Liquid Glass): non rimetterlo.
- Barra delle schede di sistema (Liquid Glass): etichette con `Tab(value:content:label:)` e sempre l'icona vuota;
  quella piena (`AppTab.selectedIcon`) è la `selectedImage` degli elementi della `UITabBar` (`TabBarSelectedImages`),
  così segue la bolla mentre la si trascina, come nelle app di sistema (verificato). Scegliendo l'icona
  nell'etichetta in base alla scheda aperta cambiava solo a selezione avvenuta.
- Indietro scorrendo: con Liquid Glass c'è il gesto di sistema da qualsiasi punto del contenuto (iOS 26). Con la barra
  nascosta (Material) UIKit spegne sia quello dal bordo (riattivato dal delegato in `Page.swift`) sia quello dal
  contenuto (che resta spento anche cambiandone il delegato: non viene nemmeno interpellato). Lo sostituisce
  `ContentPopGesture`, un pan sul contenitore della pila che guida la stessa transizione di sistema
  (`handleNavigationTransition:` del delegato del gesto di sistema), attivo solo con la barra nascosta e con una pagina
  a cui tornare; gli scorrimenti orizzontali che possono ancora andare verso sinistra hanno la precedenza.
- Sul simulatore i tocchi istantanei spesso non premono i pulsanti SwiftUI: usare `touch_path` da 120–150 ms.

## Icona dell'app
- Richiesta dell'utente (ottobre 2026): Impostazioni › Aspetto › Icona dell'app (`AppIconSettingsView`, dalla voce
  `AppIconSettingsLink`) sceglie il colore. Seconda richiesta (ottobre 2026): ogni elemento come lastra di vetro,
  come nelle app di iOS, colori più adatti a iOS, meno opzioni (prima: 8 forme, 10 colori dei ruoli di Tonal Spot, 5
  varianti, 404 icone piatte). Terza richiesta (3.2.1, ottobre 2026): niente più "Sempre scuro" (lo sfondo segue
  sempre le icone di iOS) e un colore per ogni tema proposto in Aspetto, predefinito per quel tema, tenendo i sei di
  prima. Quarta richiesta (3.3, novembre 2026, con uno schizzo): il logo dell'introduzione al posto del cerchio, scritta
  "BCW" e barra come due lastre di vetro, un colore per ogni tema dell'app (niente più Grafite) con i colori di Material.
- Disegno: il logo di `BCWLogo(stacked: true)` (`AppIconLogo`): la scritta "BCW" in Google Sans Flex (peso 800, ROND
  100, spaziatura −0,01) larga il 66% della tela (`AppIconGeometry.text`) e sotto, centrata, la barra larga 1,1 volte la
  misura del testo e alta 0,15, a 0,3 dalla linea di base (misurato sull'introduzione); l'insieme centrato e poi
  spostato in basso del 2,2% della tela (`opticalOffset`): centrato a misura sembrava troppo in alto (scelta dell'utente). I tracciati
  vengono dai glifi (`CTFontCreatePathForGlyph`), gli stessi per l'anteprima e per gli SVG. Ogni icona è una `.icon` di
  Icon Composer con lo sfondo e due gruppi con `glass: true`, la barra (sopra) e la scritta: iOS li disegna come due
  lastre, con ombra e riflessi per gruppo. Gli SVG sono in punti della tela con un margine di 2 e `scale` 1; Icon Composer
  mette il centro dell'immagine al centro della tela più `translation-in-points` (y verso il basso, verificato con
  `ictool`). I glifi del carattere variabile hanno contorni sovrapposti: si riempiono (non zero), ma un tratto li mostra
  dentro le lettere (per questo l'anteprima non ha il bordo chiaro).
- 10 colori (`AppIconColor`, `AppIconPalette.schemes`), uno per colore d'accento proposto, con i ruoli di Material 3 del
  suo tema (Tonal Spot, contrasto standard, calcolati con `bcw-theme.js`; se cambiano i temi vanno ricalcolati, anche con
  `jsc` di JavaScriptCore sui due script, togliendo l'`export` come fa `ColorEngine`) come il logo dell'introduzione:
  sfondo `primary-container`, scritta `on-surface`, barra `brand` (es. Viola #D4C3FD/#34313A/#6750A4); con le icone
  scure lo sfondo scuro di iOS (`automatic`, scelta dell'utente) con scritta e barra del tema scuro (#EAE3EF/#A391D4). L'autotest
  dell'orario controlla che siano quelli dei temi. Con le icone colorate scritta bianca e barra grigia 0,6 (con 0,3 spariva quasi).
  Grafite (3.2.1) è tolta: non corrisponde a un tema; un valore salvato sconosciuto torna al tema. Valori di `fill` accettati da actool:
  `automatic`, `system-dark` e i dizionari `solid`, `linear-gradient`, `automatic-gradient`, `orientation`; un valore
  sconosciuto fa fallire la compilazione.
- Nomi: `AppIcon-<colore>` (`AppIconChoice.assetName`). Dalla 5.0 Viola, il colore di serie, è `AppIcon.icon` e si applica con
  `setAlternateIconName(nil)` (prima era Mattone, ora tra le alternative); le altre 9 stanno in `Resources/AppIcons/` (cartella sincronizzata, Xcode passa le
  `.icon` ad actool da sole) e i loro nomi vanno in `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES` (pbxproj del target
  BCW, Debug e Release, e `project.yml`): senza, actool non le mette nell'Info.plist.
- Tema dell'app (di serie): `AppIconColor.nearest(to:)` dà a ogni colore d'accento proposto il suo colore
  (`themeAccent`, Mattone → Mattone … Viola (BCW) → Viola … Ardesia → Ardesia); per un colore scelto a mano Ardesia se è quasi grigio
  (croma HCT sotto 16), altrimenti il colore con la tonalità HCT (del suo accento) più vicina, senza Ardesia. Solo la
  tonalità: con la distanza nel piano tonalità-croma un azzurro finiva sul grigio. Il risultato per i colori a mano
  resta in UserDefaults (`appIconThemeColor42`; le chiavi vecchie `appIconNearestTint`, `appIconNearest`,
  `appIconThemeTint` e `appIconThemeColor` si tolgono all'avvio): calcolarlo carica JavaScriptCore, che all'avvio con un accento qualsiasi altrimenti non serve.
- Valori vecchi: i nomi dei colori della 3.1 (oro, petrolio, indaco, rosa, ardesia) sono di nuovo colori; all'avvio si
  tolgono `appIconAppearance` (3.2), `appIconShape` e `appIconDarkBackground` (3.1); un colore sconosciuto torna al
  tema. Chi aveva "Sempre scuro" passa all'icona normale (iOS mostra un avviso al primo avvio).
- Rigenerare dopo aver cambiato colori o disegno: compilare, installare e lanciare
  `xcrun simctl launch --console-pty <udid> com.bcw-classeviva.app -BCWGenerateAppIcons <percorso assoluto di BCW/Resources>`
  (solo DEBUG, `AppIconGenerator`): riscrive da capo `AppIcons/` e `AppIcon.icon` (SVG della scritta e della barra,
  `icon.json` con `JSONSerialization`, numeri come `NSDecimalNumber`: con i Double scriveva 0.29999999999999999) e
  stampa `BCW-APPICONS OK 10`; poi ricompilare. Il generatore è deterministico: le icone già presenti escono identiche.
  Per vedere le icone senza simulatore:
  `"/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool" X.icon --export-image
  --output-file X.png --platform iOS --rendition Default|Dark|TintedLight|TintedDark|ClearLight|ClearDark --width 256
  --height 256 --scale 1`.
- Anteprima (pagina, campioni, voce di Aspetto): `AppIconPreview`/`AppIconArtwork` disegnano in SwiftUI sfondo,
  scritta e barra (`AppIconLogo.Text`/`.Bar`) con un riflesso in alto e un'ombra leggera, per somigliare al vetro; non sono identiche alla Home.
- `AppIconController` (avviato in `RootView`, riscritto su richiesta dell'utente, novembre 2026): chiede a iOS l'icona
  appena cambia la scelta (tocco nella pagina, accento in Aspetto con "Tema dell'app", sincronizzazione; solo con l'app
  attiva, altrimenti al ritorno), senza attese. Prima c'erano 0,4 s per le scelte, 2 s per l'accento e l'attesa
  dell'uscita da Aspetto (`holdThemeChanges`, che poteva restare bloccata: l'icona non seguiva più il tema).
  L'app lascia il primo piano per l'avviso di iOS 0,15 s dopo la richiesta sull'iPhone 15 (iOS 27.0.1, misurato due volte,
  e per l'utente è quasi istantaneo) e 0,1–0,4 s sul simulatore.
- Verificato su iOS 27 (simulatore: l'avviso si apre, su 26.3 no): iOS cambia l'icona, mostra il suo avviso fuori dall'app
  (`willResignActive`) e `setAlternateIconName` risponde solo quando si preme OK. Finché non risponde, **leggere
  `alternateIconName` blocca il thread principale** (`dispatch_sync` sulla coda di LaunchServices della richiesta): il nome
  sta in `currentName` e durante una richiesta non si legge. Due richieste insieme danno EAGAIN, che resta fino al riavvio:
  una alla volta, alla risposta si ricontrolla la scelta (cambi ravvicinati uniti; con un accento cambiato sotto
  l'avviso, dopo OK ne parte un altro).
- Avviso "Cambio dell'icona in corso…" (`isSlow`, `AppIconStatusReporter`, `OverlayHost.showToast(_:inProgress:duration:)`):
  compare solo se dopo 1 s l'app è ancora attiva, cioè iOS non ha ancora mostrato il suo avviso, e sparisce a
  `willResignActive`. Con il tempo della risposta di iOS non si può fare: arriva dopo l'OK (il vecchio avviso restava
  sopra quello di iOS per questo). `-BCWIconDelay N` (solo DEBUG) fa aspettare N secondi prima della richiesta per vederlo;
  `-BCWIconTest <colore>` (solo DEBUG) chiede quell'icona senza toccare le impostazioni, per misurare sul telefono: `iconcolor=`,
  `accent=`, `syncaccent=` e `-BCWAccent` cambiano valori che con l'account BCW possono finire sul server;
  `-BCWScript` ha `accent=`, `syncaccent=` e `iconcolor=` per provare i cambi. Ogni richiesta a iOS (cioè ogni avviso)
  scrive `Cambio d'icona: <nome>` nel registro (sottosistema `com.bcw-classeviva.app`, categoria `AppIcon`) e, in DEBUG,
  `BCW-ICON` con i tempi nella console.
- Sincronizzazione: `appIconColor` in `ThemeStore.syncedValues`/`applySynced` (sconosciuti ignorati;
  `appIconAppearance`, `appIconShape` e `appIconDarkBackground` restano sul server ma non si leggono più), voce "Icona
  dell'app" di Da sincronizzare. In `CloudSync.syncSettings` una chiave che l'ultima sincronizzazione non conosceva
  conta come cambiata solo se il server non ce l'ha: così il valore predefinito di un dispositivo appena aggiornato non
  cancella la scelta fatta su un altro.
- Peso misurato con le 12 `.icon` della 3.2 (actool per iphoneos, `Assets.car`): 56,4 MB per iPhone e iPad, 28,3 MB per
  un solo iPhone (`--filter-for-device-model iPhone18,3`, come lo sfoltimento dell'App Store); con le 404 icone piatte
  48,7 e 24,4 MB. Ogni `.icon` compilata tiene, per dispositivo, tre immagini 1024 già disegnate con il vetro (circa
  2,3 MB, poco comprimibili) più i livelli: con 11 icone il peso è circa quello di prima (non rimisurato).
- Verificato sulla Home del simulatore (iOS 26.3), con le 12 icone della 3.2: Default, Dark, Clear e Tinted (cerchio e
  barra lastre separate); con "Tema dell'app" provando quattro accenti in Aspetto l'icona cambia una volta sola. Le 11
  della 3.2.1 controllate con `ictool` (Default e Dark) e cambiando icona dalla pagina. Le 10 della 3.3 (logo) controllate
  con `ictool` (Default, Dark, TintedDark), sulla Home del simulatore (iOS 27.2, icone chiare) e cambiando icona con
  `-BCWIconTest blu` (l'avviso di iOS mostra la nuova icona); non provate sull'iPhone. Con la 5.0 (Viola principale, Mattone
  tra le alternative): scelta di Mattone dalla pagina e dall'accento, ritorno al Viola, e aggiornamento da una build con
  `AppIcon-viola` tra le alternative (iOS torna da sé alla principale, senza avviso).
- Limiti verificati: con le icone colorate e trasparenti iOS tinge sempre l'icona: non si può forzare. Sul simulatore di
  iOS 26.3 l'avviso del cambio non si apre ("couldn't load upcall bundle principal class"): l'icona cambia ma
  `setAlternateIconName` risponde con un errore di I/O (il controllore lo riconosce da `alternateIconName`) e i cambi
  successivi falliscono ("couldn't make icon alert token", EAGAIN) finché non si riavvia lsd:
  `xcrun simctl spawn <udid> launchctl stop com.apple.lsd`. Le modalità delle icone di iOS si cambiano dalla Home:
  pressione lunga, Modifica, Personalizza. Le preferenze dell'app sul simulatore si cambiano con
  `xcrun simctl spawn <udid> defaults write <container>/Library/Preferences/com.bcw-classeviva.app …`: modificando il
  plist a mano cfprefsd tiene i valori vecchi.

## Introduzione (onboarding)
- Richiesta dell'utente (3.3): alla prima apertura, poi da Impostazioni › Generale › Rivedi l'introduzione e (3.3.1)
  dalle note della schermata di accesso. Impostazioni › Generale › Su GitHub (`LinksSettingsSection`, 3.3.1 come il
  web): BCW per iOS, Web e Android, poi Backend e le persone in gruppi a parte: "Autore di BCW <3" e, accanto,
  mikqsdev "Contributore di BCW per Android" (4.0, icona `m.volunteer`) (icone `m.ios`, `m.android`, `m.api`,
  `m.favorite`, dagli stessi tracciati di `js/icons.js`).
- Introduzione a ogni riavvio del dispositivo (segnalato dall'utente sull'iPhone): dopo un riavvio iOS può avviare l'app in
  background prima del primo sblocco (attività in diretta programmata, aggiornamento in background); fino ad allora
  preferenze e Portachiavi non si leggono (`UserDefaults` risponde vuoto), quindi `isFirstRun` era vero e restava tale per
  tutta la vita del processo. `ProtectedData.isAvailableAtLaunch` (in `Onboarding.swift`) prova ad aprire il file delle
  preferenze, che ha la protezione "fino al primo sblocco" (se non esiste è davvero la prima apertura): senza dati
  leggibili non è la prima volta. Avviata così, l'app avrebbe anche tema e preferenze vuoti: quando i dati diventano
  leggibili (`protectedDataDidBecomeAvailableNotification`) e l'app è ancora in background il processo esce
  (`restartWhenAvailableIfNeeded`, da `BCWApp.init`), così all'apertura riparte con i dati veri. Non riproducibile sul
  simulatore (non ha il blocco dei dati): da provare sul telefono riavviandolo.
  `Features/Onboarding/Onboarding.swift` (stato, `isFirstRun`: nessun `onboardingCompleted`, niente account nel
  Portachiavi né demo, quindi chi aggiorna l'app non la vede) e `OnboardingView.swift` (passaggi `OnboardingStep`, dalla
  5.0: 0 accoglienza, 1 colori, 2 interfaccia, 3 vista della Dashboard, 4 funzioni, 5 notifiche, 6 funzioni
  intelligenti, 7 modello, 8 Classeviva, 9 account BCW, 10 orario, 11 fine). Sta in
  `RootView` sopra tutto ma sotto `overlayHost`, quindi i dialoghi (abbinare gli account) ci vanno sopra.
- Le scelte a due (Material 3 o Liquid Glass, Lista o Calendario) sono card grandi con un'anteprima stilizzata
  (`PreviewChoice`), con titolo e sottotitolo centrati sotto l'anteprima (richiesta dell'utente). Sottotitoli scelti
  dall'utente: "Espressivo", "Vetro nativo", "Vista compatta", "Vista estesa".
- Orario dalle lezioni (`OnboardingTimetablePage`): si vede solo con la scheda Orario accesa e con un account da cui leggere
  le lezioni (`OnboardingView.steps`). Prima quando cominciano le ore (`TimetableGenerationFields`, gli stessi campi del
  foglio del generatore), poi l'anteprima della settimana (`DraftWeekGlance`), poi applica; la bozza resta nella pagina,
  non in `store.draft`, così sotto l'Orario non va in anteprima. Con ore fuori dalle mezz'ore tiene gli orari esatti
  e applicando passa all'allineamento libero (`applyDraft`, come dal foglio). La generazione è comune al foglio:
  `AppModel.makeTimetableDraft`.
- Bianco e nero: `ThemeStore.isMonochrome` (non salvato, deciso in `init` da `Onboarding.isFirstRun`: già al primo
  fotogramma). Cambia solo `colors`; `values` resta il tema vero, quindi i widget non diventano grigi. I campioni dei colori
  sono l'unica cosa colorata.
- Cerchi dei colori (`Design/ThemeReveal.swift`; 5.0, come in BCW per Android): niente fotografie. Dentro e fuori dal
  cerchio c'è la stessa schermata, dal vivo, e un cerchio nuovo parte anche se altri si stanno allargando (il più nuovo sta
  sopra). Si usano per i colori, per chiaro e scuro, per riaprire l'introduzione e per chiuderla ("Salta" porta all'accesso o
  all'app con i colori veri). Con le animazioni ridotte è una dissolvenza.
  - Livelli del tema (`Design/ThemeLayers.swift`): `\.themeLayer` nell'ambiente, anche tratto di UIKit
    (`UITraitBridgedEnvironmentKey`), arriva ai colori dinamici di `Theme` (`Theme.role`). Un livello fermo
    (`ThemeLayers.hold`) tiene lo schema che aveva. L'app è un livello, l'introduzione un altro, ogni copia il suo; dialoghi,
    fogli e UIKit stanno in quello di base. Il livello di una vista non cambia mai: liberandolo i colori già risolti restano,
    quindi serve `ThemeStore.refreshColors()`.
  - Colori e chiaro o scuro (`recolor`): sotto la schermata vera, già con i colori nuovi, sopra una copia per cerchio con
    quelli di prima e i fori dei cerchi da lì in poi (al massimo 4 copie). Le copie leggono lo stesso `OnboardingState`: ciò
    che cambia aspetto nei passaggi dei colori e dell'interfaccia va lì e non in uno `@State` della pagina, altrimenti la
    copia resta indietro. La copia compare nascosta, poi si cambia il tema (`copyAppeared`), poi parte il cerchio.
  - Apertura e chiusura (`open`, `close`): nessuna copia. L'introduzione si vede solo dentro al cerchio, o solo fuori mentre
    si chiude; sotto c'è l'app vera, che risponde subito ai tocchi. L'app tiene i suoi colori finché l'introduzione è aperta.
  - Ciò che gira senza fine usa `EndlessSpin` (la fase dipende dall'ora, come l'onda di `MovingWave`): le copie combaciano.
  - Il ritaglio c'è sempre: senza cerchi è la finestra intera, non di più (vedi `PanelShape`). I fori si uniscono e si
    sottraggono una volta sola: togliendo un cerchio da un tracciato già vuoto restava il cerchio. Con un ritaglio dentro
    l'altro serve `compositingGroup()` prima di `clipShape`, altrimenti lo sfondo finiva più in basso del resto.
  - Due tocchi prima che il cerchio parta: ne parte uno solo, dal secondo punto, con tutti e due i cambi.
  - Provati sul simulatore (iPhone 17 e iPad Pro 13", iOS 27.2): fino a tre cerchi insieme, "Continua" e "Salta" a metà
    cerchio, introduzione rivista in chiaro e scuro, movimento ridotto, sull'iPad largo e in una finestra piccola. Il cerchio
    di chiusura si ferma circa 1 s se intanto si apre Voti per la prima volta (la pagina occupa il thread principale 0,8 s
    anche senza cerchi, in Debug). La barra di stato cambia colore subito. Non provati su dispositivi veri né sull'iPad con
    Liquid Glass. In `-BCWScript` `slow=YES|NO` (animazioni lente) e `onboarding=replay`.
- Forme: `Design/MorphShape.swift`: ogni `MaterialShapeName` campionata in 180 punti, stesso verso e stesso punto di
  partenza; `MorphPoints` è un `VectorArithmetic`, quindi `withAnimation` le trasforma l'una nell'altra.
- Icona dell'app: durante l'introduzione `AppIconController.apply` aspetta (l'avviso di iOS coprirebbe il cerchio);
  `onboardingFinished` la applica dopo.
- Sul simulatore: `-BCWOnboarding YES|NO` la forza, `-BCWOnboardingStep N` parte da un passaggio (il numero in `OnboardingStep`). Ripartire davvero da zero:
  `xcrun simctl spawn <udid> defaults delete <container>/Library/Preferences/com.bcw-classeviva.app` con `-BCWKeychainService vuoto`.
  Provato sull'iPhone 17 (iOS 27.2): prima apertura con demo fino in fondo, "Salta introduzione" (porta all'accesso, non torna
  al riavvio), riapertura dalle Impostazioni e "Salta" (si torna lì con i colori di prima), chiaro e scuro, orario dalle lezioni con la demo (30 eventi applicati) e pagina saltata con la scheda Orario spenta; sull'iPad la
  disposizione; sull'iPhone 15 il cerchio dei colori riaprendola dalle Impostazioni, fluido per l'utente. Non provati con un account vero: accesso a Classeviva e account BCW dall'introduzione (stesse chiamate di `LoginView`).

## Build, BCW+ e versioni (4.0)
- Richiesta dell'utente (novembre 2026): pubblicare su App Store con orario e widget a pagamento (2,99 €, acquisto
  unico) e tenere su GitHub una build con tutto sbloccato. Una base di codice, due build: schema `BCW` (Debug,
  Release) = GitHub; schema `BCW App Store` (Debug-AppStore, Release-AppStore, condizione `APPSTORE` nelle impostazioni
  del progetto, quindi anche per l'estensione) = App Store, con `Config/BCW.storekit` nel Run per provare l'acquisto.
  `BuildVariant.current` (in `Store/PlusStore.swift`) dice quale. Stesso identificativo dell'app nelle due build.
  Le configurazioni nuove sono copie di Debug e Release (id `BC…A1`–`A6` nel pbxproj): cambiando un'impostazione di
  Debug o Release va cambiata anche nella copia.
- `PlusStore.shared` (StoreKit 2, prodotto `com.bcw-classeviva.app.plus`, non consumabile): `isUnlocked` (sempre vero
  nella build GitHub), `isPurchased` anche in UserDefaults (`plusPurchased`) per l'avvio senza rete,
  `Transaction.updates` e `currentEntitlements` (rimborsi, "Chiedi di acquistare"), acquisto con
  `@Environment(\.purchase)`, `restore()` con `AppStore.sync()`. Tutto ciò che dipende dall'acquisto legge
  `isUnlocked` (osservabile): scheda Orario (`TimetableLockedView` al posto di `TimetableView` in `MainTabView`),
  pulsante "Crea l'anteprima" dell'introduzione (lucchetto, apre l'acquisto), Impostazioni › Orario, istantanea dei
  widget (`WidgetSnapshot.locked`/`plusPrice`: senza BCW+ niente dati, `LockedWidgetView` con `bcw://plus`, anche
  nella galleria di iOS) e attività in diretta (`currentWishes`). `WidgetExporter` legge `isUnlocked` dentro
  `withObservationTracking`: l'acquisto rifà l'istantanea e ricarica i widget da sé (verificato con
  `-BCWPlusSimulate`: dopo "Sblocca" l'orario compare subito).
- Schermata dell'acquisto `PlusPaywallView` (foglio in `RootView`, `PlusStore.presentPaywall()`): due widget veri con i
  dati di esempio e i colori del tema, marchio `PlusWordmark`, funzioni, pulsante fisso in basso, ripristino. Il foglio
  non ha la maniglia (`m3Sheet(dragIndicator: false)`) e la card in alto sta a 6 punti dal bordo in alto, a destra e a
  sinistra (`sheetInset`, richiesta dell'utente), con gli angoli in alto concentrici con il foglio: raggio del foglio
  letto da UIKit (`SheetCornerReader`: `effectiveRadius(corner:)` della prima vista sopra la card che ritaglia, con iOS
  26/27 `_UIDropShadowClippingView`, 38 punti sull'iPhone 17) meno il margine, curva continua; prima della lettura
  `ConcentricRectangle(uniformTopCorners: .concentric(minimum:))`. Con margini diversi in alto e ai lati (prima, con la
  maniglia) gli angoli non possono essere concentrici; con margini uguali la distanza tra le due curve è 6 punti ±0,1
  lungo tutto l'angolo (misurato al pixel su iPhone 17 e 17e, iOS 27.0 e 27.2, con e senza Liquid Glass, e sull'iPhone
  dell'utente in tema scuro, novembre 2026; `-BCWPaywall YES` apre BCW+ all'avvio; in DEBUG `BCW-SHEET` nella
  console elenca le viste sopra la card con i raggi). La X sta sul centro dell'arco della card (`closeInset`). Testi delle
  funzioni scelti dall'utente. Dopo l'acquisto `PlusThanksView` (forma che diventa un cuore) con, in un gruppo,
  "Mostra scheda orario" e "Mostra attività in diretta" (sempre visibili e accesi all'arrivo, anche se la scheda era
  nascosta: `showsTimetableTab` e `liveActivities` diventano veri) e "Aggiungi i widget". Banner in cima alle Impostazioni (`PlusBanner`): "Acquista
  BCW+" (non nascondibile), "Grazie per il supporto" con il cuore come immagine modello dentro il testo
  (`MaterialShape.templateImage`, spazio indivisibile prima: non va a capo da solo), "Build GitHub"; gli ultimi due si
  nascondono (`Preferences.showsPlusBanner`, locale) e si rimostrano da Impostazioni › Generale (`PlusSettingsSection`).
- `UpdateChecker` (`Store/UpdateChecker.swift`, foglio `ReleaseSheet`): `lastRunVersion` in UserDefaults; dopo un
  aggiornamento (non alla prima apertura, `Onboarding.isFirstRun`; chi arriva dalla 3.3.1 non ha la versione salvata e
  vede le note) le note della release con il tag della versione installata (o l'ultima, se non più vecchia), da
  `api.github.com/repos/kubos5/BCW/releases`. Solo build GitHub: ogni 12 ore l'ultima release; se più recente, il foglio
  con "Scarica da GitHub", "Più tardi" (3 giorni) e "Non avvisarmi più" (`Preferences.updateAlerts`). Mai sopra
  l'introduzione o il blocco. Markdown della release: `ReleaseNotesText` (titoli, elenchi, citazioni, testo in riga).
  Impostazioni › Generale › Informazioni › "Note di rilascio" (richiesta dell'utente, `showLatestNotes`): le note della
  versione installata o, se la sua release non c'è, dell'ultima pubblicata; nella build GitHub con una versione più
  recente il foglio della versione nuova.
- Notifiche in ritardo (segnalato dall'utente, 4.0): iOS tiene in sospeso **una** `BGAppRefreshTaskRequest` per app, e
  quella dell'attività in diretta (a ogni passaggio di fase) faceva fallire in silenzio quella delle novità (`try?`):
  le notifiche arrivavano solo aprendo l'app. Ora `BackgroundRefresh` chiede una richiesta sola (`com.bcw.app.refresh`)
  alla prima data tra le novità (15 minuti) e il passaggio di fase (`LiveActivityManager.backgroundRefreshDate`), ed
  esegue tutto (attività, `refreshAll` con le notifiche, widget). `com.bcw.app.liveactivity` resta permesso e con il
  gestore per le richieste in sospeso dalla 3.3.1. In Impostazioni › Notifiche un avviso se "Aggiorna app in
  background" è spento. Senza un server di notifiche push resta iOS a decidere quando: chiusa dal selettore delle app
  l'app non viene aggiornata. Non provato sul telefono (sul simulatore l'aggiornamento in background non c'è).
- Barra di navigazione come Android (`FloatingNavBar` in `Shell.kt` di BCW-android): una sola pillola sotto le schede,
  posizione e larghezza dalle ancore delle schede (`NavigationBarItemBounds`, `backgroundPreferenceValue`) con
  `Motion.spatial`; schede che scivolano, icona che compare da 0,4, colore con `Motion.effects`. Prima un
  `matchedGeometryEffect` tra due forme: a metà animazione due pillole semitrasparenti (visto registrando il simulatore).
- Bacheca: "Leggi tutto" (`AppModel.markAllNoticesRead`, quattro `noticeboard/read` alla volta) dopo una conferma.
- Introduzione: andando avanti dall'account BCW `AppModel.hasTimetableData()` guarda l'orario sul dispositivo e, con
  l'account BCW, sul server (al massimo 4 s); se c'è il passaggio dell'orario si salta.
- Impostazioni › Orario senza BCW+: attivi solo "L'orario richiede BCW+" e "Mostra la scheda Orario"; il resto
  (`TimetableSettingsSection.timetableOptions`) è `.disabled` e al 50% di opacità (richiesta dell'utente).
- Impostazioni › Generale › Su GitHub ha tutti i collegamenti in tutte e due le build (scelta dell'utente: prima la
  build dell'App Store non aveva BCW per iOS, per le linee guida 3.1.1 di Apple).
- Immagine promozionale dell'acquisto in app (App Store Connect, 1024 × 1024): `Config/AppStore/BCWPlus-1024.png`, il
  marchio di BCW+ con il "+" nella forma sotto la scritta, nei colori del tema chiaro in uso. Si rigenera con
  `-BCWGeneratePlusImage <percorso.png>` (solo DEBUG, `PlusPromoImage`). La conferma di pagamento di iOS mostra
  l'icona dell'app e non si può cambiare dal codice.
- Pagina dell'App Store (richiesta dell'utente, novembre 2026): tutto in `Config/AppStore/`. Testi (nome, sottotitolo,
  parole chiave, descrizione, note per la revisione) in `Testi della pagina.md`. Misure di Apple (novembre 2026):
  obbligatori iPhone "Dynamic Island media" (1206 × 2622) e iPad 13" (2064 × 2752); facoltativi 6,9" (1320 × 2868),
  evento in-app (1920 × 1080 e 1080 × 1920), video, e gli asset creativi di iOS 27 (`StoreCreativeArt`: header della
  pagina 3840 × 1646, risultati della ricerca 3840 × 2560, universale 5244 × 2950 solo PNG, ognuno con la sua zona
  sicura; `-BCWStoreAssetsGuides YES` la disegna, per l'header anche ciò che si vede sull'iPhone in verticale,
  circa 1,51:1). L'header (richiesta dell'utente, come quello di Duolingo) è il logo dell'icona
  (`StoreBrandLogo`, tracciati di `AppIconLogo`) sul colore di sfondo dell'icona, grande quanto la zona sicura, con
  forme di Material attorno (fuori dalla zona sicura; quelle vicine al logo nella parte visibile sull'iPhone). Nei
  risultati della ricerca e nell'universale i testi sono grandi (richiesta dell'utente: prima troppo piccoli). Niente canale alfa (`StoreAssets.writeOpaquePNG`, usato anche
  da `PlusPromoImage`). Screenshot composti in stile M3 Expressive da `StoreAssets` (solo DEBUG,
  `Features/StoreAssets/StoreAssets.swift`): etichetta, titolo e sottotitolo, telefono o iPad disegnati con la cattura,
  forme di Material dietro, dettagli ingranditi sopra la cattura (`StoreCallout`, centrati dove stanno nella cattura),
  Home con i widget e schermata di blocco con l'attività in diretta disegnate dalle viste vere. Si rigenerano così:
  catture della demo a 1320 × 2868 (iPhone 18 Pro Max) e 2064 × 2752 (iPad Pro 13") in `<cartella>/raw` con
  `simctl io … screenshot` (barra di stato con `simctl status_bar … override`, `-demoMode YES -BCWOnboarding NO
  -BCWVariant appStore -BCWPlus unlocked -appIconColor viola`: senza l'icona fissa, cambiando accento compare l'avviso
  del cambio d'icona; aspettare 15–20 s, i Voti della demo arrivano tardi), poi
  `simctl launch … -BCWGenerateStoreAssets <cartella>` (`-BCWStoreAssetsOnly <testo>` per una parte). Nomi delle
  catture in `StoreSlide.phone`/`pad`. Per widget e attività `FrozenClock` (`Shared/FrozenClock.swift`, solo DEBUG)
  ferma l'ora alle 10:20 del lunedì: `Text.timer` e `TimerProgress` al posto di `Text(timerInterval:)` e
  `ProgressView(timerInterval:)` (in Release sono le stesse chiamate di prima). `pauseTime` non basta (il testo si
  ferma solo quando l'ora vera l'ha superata) e `ImageRenderer` non disegna la barra di UIKit (`UIProgressView`: al
  suo posto un rettangolo giallo con un segno di divieto).
- Testi: BCW è femminile ("Questa è BCW", "un'app non ufficiale … non è affiliata"). Versione e build in Impostazioni ›
  Generale, codici dell'account in carattere monospazio (`Font.mono`, `ValueRow(monospaced:)`).

### Menu dell'avatar, barra laterale dell'iPad e menu di debug (dicembre 2026)
- Menu di debug nascosto di serie: Impostazioni › Generale › Build GitHub › "Mostra il menu di debug"
  (`DebugOverrides.menuVisible`, chiave `debug.menuVisible`); riserva: 7 tocchi su "Versione" in Generale › Informazioni.
- iPad: l'avatar in alto apre `AccountAvatarMenu`, con le voci del web (`accountMenuItems` in `js/app.js` di BCW-web; richiesta
  dell'utente, uguale con e senza Liquid Glass): sezione "Account" (o "Account BCW · nome") con gli account (quello attivo
  spuntato e disattivato, "Demo" nella demo), "Aggiungi account…"/"Abbina un account…", "Prova la demo"; poi "Gestisci
  account" (Tu › Account, `AppNavigation.openAccount`, consumato da `YouView`), "Impostazioni"; poi "Esci dalla demo…"/"Esci
  da BCW…"/"Esci da questo account…" con conferma. Verificato sull'iPad con e senza Liquid Glass (demo).
- Barra laterale con Liquid Glass: Tu non è nell'elenco, al suo posto l'account in cima (`SidebarAccountHeader`: tocco = Tu,
  pulsante a destra = cambio account). Con Tu aperta l'evidenziazione copre account e pulsante e sporge di 16 punti ai lati
  (`highlightOutset`), come la pillola delle voci di sistema (16–264 punti in una barra da 280): prima stava solo sotto il
  nome e il pulsante restava fuori (segnalato dall'utente). Il tocco apre Tu e chiude la barra solo se è sopra il contenuto,
  come le voci di sistema (`TabSidebar.isOverlay`/`close`). Su iOS `UITabBarControllerSidebarLayout` è sempre "overlap":
  il contenuto parte da x = 0 anche con la barra accanto, quindi il controllo vecchio (`minX < 1`) la chiudeva sempre
  (segnalato dall'utente). Ora conta il margine sicuro del contenuto verso la barra: 280 accanto (orizzontale), 0 sopra
  (verticale) (verificato sull'iPad Pro 13", messaggi `BCW-SIDEBAR` in DEBUG).
  UIKit non ha schede solo nella barra in alto: Tu ha `defaultVisibility(.hidden, for: .sidebar)` solo mentre la barra
  laterale è aperta (`tabBarPlacement == .sidebar`, letto in `MaterialTab`). Con `.hidden()` l'app si chiudeva con Tu
  aperta ("Attempt to select tab … not in the current tabs"); con `defaultVisibility` no (verificato). All'apertura Tu
  sparisce dalla barra in alto un fotogramma prima che diventi la barra laterale.
  Il logo sta all'altezza del pulsante della barra laterale (`logoLift` 63, `-BCWSidebarLogoLift N`), senza logo nelle
  finestre con i controlli (`WindowControlsPresenceReader`, non provato).
- Introduzione, passaggio account BCW ("Crea un account BCW", prima "Vuoi un account BCW?"): carosello con scorrimento
  di lato, tocco = funzione successiva, pillola che si riempie nel tempo, nuvola = riprende lo scorrimento automatico;
  niente velo né scorrimento del contenuto che entra (`onboardingPageLeaving`, `fits` con `containerSize` già senza la
  barra fissa). Il suggerimento sotto la card resta sempre "Tocca le icone per saperne di più" (richiesta dell'utente:
  niente "Tocca la nuvola per riprendere" dopo un tocco). Sull'iPad largo al posto della card c'è `BCWFeatureList`
  (richiesta dell'utente: riempire la colonna destra): le sei funzioni una sotto l'altra in una lista segmentata,
  quella in vista piena (`secondaryContainer`, forma nel primario come nell'orbita) con attorno alla forma un contorno
  che si disegna nel tempo (richiesta dell'utente, al posto della barra in fondo alla riga): `MaterialShapeContour`
  (`MaterialShapeOutline` a 4 punti, campionato in 240 punti con raggi dal centro, dall'alto in senso orario, in cache)
  con `.trim(to:)` di `TimedFill`; dopo un tocco il contorno è intero. Il tracciato di `MaterialShapeOutline` non va
  bene con `trim`: è un'unione con inizio e verso a caso e pezzi staccati (riccioli e tratti sparsi, visti).
  Suggerimento fisso "Tocca una funzione per fermarti lì" (non con il movimento ridotto). Sta anche nell'orizzontale
  (`-BCWFakeWindow 1180x820`) senza scorrere.
- Cambio di passaggio con la parte fissa che si accorcia (es. account BCW → orario, 363 → 152 punti): la pagina che entra
  riceve subito il margine finale della `safeAreaBar`, quella che esce lo interpola, quindi il contenuto nuovo stava
  sotto la parte fissa ancora alta e con Liquid Glass l'effetto del bordo lo sfocava (segnalato dall'utente andando
  avanti; indietro era già a posto). Ora il contenuto della pagina che entra parte più in basso della differenza
  (`headerHeight`, `entryLift`, transizione `onboardingEntryLift` che passa il valore animato nell'ambiente) e sale con
  la stessa molla; l'effetto del bordo c'è solo a pagina scorsa (`scrolled`). Solo il contenuto: con tutta la pagina
  anche i pulsanti in basso salivano da fuori. Verificato registrando sull'iPhone 17, avanti e indietro, con e senza
  Liquid Glass.

## Convenzioni
- Versioni: ogni volta che cambia il numero di versione (`MARKETING_VERSION`, es. 4.0.1 → 4.1) va incrementato anche
  il numero di build (`CURRENT_PROJECT_VERSION`, in tutte le configurazioni di app ed estensione). Con la 5.0 è 6.
- Testi UI e commenti in italiano. Stile: liste segmentate, `StatusChip`, `FilterChip`, `StatTile` (anche in griglie
  collegate con `corners`), `GradeBadge`, `AverageRing`,
  `Pill` (stati su una riga, con versione abbreviata).
- Animazioni: solo le molle di `Motion` (valori di `MotionScheme` di M3 Expressive) e le transizioni di Material 3 in
  `Motion.swift`: `.sharedAxisX/Y` (elementi allo stesso livello: giorni, schede dei Voti), `.fadeThrough` (contenuti
  senza relazione: ricerca, Lista/Giorno), `.expand` (sezioni). Niente curve o molle fatte a mano.
- Sezioni comprimibili: sempre `CollapsibleContent` (espansione M3: il contenitore si allunga con la molla, il
  contenuto compare in dissolvenza ed è ritagliato) e intestazione con `HeaderButtonStyle`, dentro
  `withAnimation(Motion.spatial)`. Da chiusa il contenuto non viene costruito; lo stato interno (es. una riga espansa)
  si azzera chiudendo la sezione.
- Titoli senza Liquid Glass: le pagine principali delle schede hanno il titolo grande (34 punti) nella riga dei
  pulsanti, come `.inlineLarge` con Liquid Glass (`TopAppBar(large:)`, in `pageChrome` quando non c'è la freccia
  indietro). Dashboard e Orario hanno inoltre il giorno in grande sotto la settimana.
- Pagine lunghe (Tu, Account, Impostazioni): margine in fondo `Theme.bottomInset`. iOS rimpicciolisce la tab bar
  scorrendo solo se la pagina è abbastanza lunga (verificato: Tu con 24 punti non lo faceva, con 120 sì).
- Descrizioni (piè delle liste, sottotitoli) brevi: al massimo 5 righe sull'iPhone, meglio 3–4 (richiesta dell'utente,
  4.0: le descrizioni delle Impostazioni sono state accorciate tutte). I dettagli tecnici vanno qui, non nell'app.
- README: niente trattini lunghi, niente grassetto/corsivo nelle parti aggiunte, tabelle solo se indispensabili.
- Non usare nero/bianco puri come sfondo; usare sempre i colori di `Theme`.

## 4.1 (build 3, novembre 2026)
- Introduzione: niente "Forme e movimento"; nuovo passaggio "Non perderti le cose importanti" (`OnboardingNotificationsPage`,
  anteprima `NotificationsOverviewPreview`): Novità con sotto "Scegli le novità" (foglio `NewsChoicesSheet`: i tipi uno per uno e
  "Nascondi i dettagli") e i Promemoria in un gruppo a parte. Titoli e spiegazioni dei passaggi centrati. Colori quattro per riga
  (`EvenRows`, come Android); rivedendola il colore di prima ha un contorno tenue (`Theme.outline`) che segue la forma
  (`MaterialShapeOutline`: la forma gonfiata, non ingrandita) e "Continua" lo tiene. "Salta" chiede conferma e il cerchio dei
  colori parte dal pulsante "Salta" del dialogo (`DialogAction(locatedAction:)`, che riceve il centro del pulsante). "Sei già
  dentro" per Classeviva e account BCW (schema dell'utente; `OnboardingAccountHero/Card`, uscita da più account con le card che
  scorrono; l'account BCW ha la nuvola al posto delle iniziali; "Rivedi impostazioni" = `CloudReviewSheet`, senza "Esci da BCW",
  che sta già nella pagina: `CloudAccountSection(showsSignOut:)`). Fine senza nome per gli account genitore
  (`AppModel.isParentAccount`). Sull'iPad la spaziatura della barra laterale (`RailDensity`, di serie Spaziosa). Prove:
  `-BCWOnboardingAccounts N`, `-BCWOnboardingBCWUser nome`, `-BCWLoginError credenziali|sessione|…` (solo aspetto, niente rete).
- "Hai bisogno di aiuto?" sotto gli errori di accesso (`LoginErrorBox`, `SupportTopic`: ancore di bcw.kubos5.com/support, in Safari).
- Notifiche: Novità in alto, "Nascondi i dettagli" (`Preferences.notificationsHideDetails`, anche nei promemoria), Promemoria in una
  sottopagina con l'anteprima (`ReminderSettingsView`). Affidabilità: `refreshAll` aspetta quello in corso invece di tornare
  subito, le notifiche partono per tipo appena arrivano i dati (`loadThenNotify`), `BackgroundRefresh.run` fa l'avvio prima di
  programmare il successivo, un aggiornamento in corso finisce anche andando in secondo piano (`BackgroundActivity`).
- Liquid Glass che riportava alla pagina principale di Tu: `tabReselection` valeva 0 con il vetro e N senza, quindi cambiando
  interruttore sembrava un nuovo tocco sulla scheda. Ora è sempre N e chi lo legge ignora i cambi con il vetro (verificato).
- Menu contestuali: `cellContextMenu` solleva tutta la cella (le righe vanno usate con `.equatable()`: senza, `Group(subviews:)`
  ne calcolava il corpo prima dell'ambiente di `ListGroup`); nell'Orario ogni ora ha la sua forma per l'anteprima. La voce disegna
  da sé lo sfondo e lo dice a `ListGroup` (`CellDrawsBackgroundKey`), che non ne mette un altro sotto: trascinando l'anteprima
  sollevata nella Dashboard si vedeva una seconda forma al suo posto (segnalato dall'utente).
- Dialoghi, menu e avvisi di Material: l'ombra sta solo sulla forma di sfondo (sull'intera vista finiva anche sotto i testi).
- Fogli (`sheetChrome`): i pulsanti della barra chiamano le azioni dell'ultimo aggiornamento (`SheetActionBox`, con `revision`
  che rifà il corpo a ogni aggiornamento). Prima SwiftUI teneva la barra di prima quando cambiava solo l'azione: "Sposta gli
  orari" applicava i minuti scelti prima (+5 invece di +15, con e senza Liquid Glass) e l'importazione da Class Timetable perdeva
  gli intervalli appena aggiunti (verificato sul simulatore, anche dopo la correzione).
- Accesso: "Rivedi l'introduzione" non salta più passando da Account BCW a Classeviva (`FooterLinksLayout` al posto di
  `ViewThatFits`, che con i due moduli usava rami diversi e quindi viste diverse; verificato fotogramma per fotogramma).
- `TestHidingRules.unmatched` di serie acceso ("Elimina tutte le regole" usa `.none`). `PageJump`: con Liquid Glass "Domani"/"Oggi"
  in un vetro suo (`ToolbarSpacer`). Bacheca senza vetro: solo l'icona delle due spunte (`.m3Icon(.primary)`).
- Class Timetable: `ClassTimetableFile` (ZIP con `Events.xml` o property list, lettore ZIP minimo con Compression), foglio
  `ClassTimetableImportSheet`, da Impostazioni › Orario (non dal FAB, richiesta dell'utente) e da "Apri con BCW" (tipo importato
  in `Info-iOS.plist`). Intervalli da aggiungere come nella generazione (`TimetableBreaksGroup`, `TimetableGenerator.breaks`:
  nei giorni con lezione a quell'ora); `DraftWeekGlance` (anche nell'introduzione) disegna gli intervalli come pillole e divide
  le ore uguali dove c'è un intervallo. Autotest dell'orario con il file d'esempio dell'utente; `-BCWOpenFile percorso` lo apre
  (un file in Download non si legge dal simulatore: copiarlo altrove).
- Giustificazioni (account genitore): `absences/librettowebconf` e POST `absences/librettoweb` (campi da BetterViva), `JustificationSheet`;
  provate solo con la demo (`-BCWDemoParent YES`). BCW+ in Tu: vedi "Emblema di BCW+"
  nella sezione di dicembre (il marchio a 45 gradi, `PlusBadge`, non c'è più).

## 4.1 (dicembre 2026)
Seconda serie di richieste dell'utente per la 4.1. Verificato sul simulatore (iPhone 17 e iPad Pro 13", iOS 27) dove non è
detto altro.

### Parti fisse in alto
- Settimana o mese di Dashboard e Orario (telefono e iPad stretto, con bozza e avvisi dell'Orario) e intestazione
  dell'introduzione sono una `safeAreaBar` (`pinnedHeader` in `Page.swift`): il contenuto scorre sotto. Prima stavano in un
  `VStack` sopra lo scorrimento e il contenuto veniva tagliato di netto. Con Liquid Glass la barra è trasparente e iOS mette
  l'effetto del bordo (sfocatura con una linea sottile) sotto barra di sistema e settimana insieme. Senza, l'effetto è spento
  (`scrollEdgeEffectHidden`) e lo sfondo è `PageBarBackground`, lo stesso di `TopAppBar`/`SearchAppBar`: `surface`, che
  diventa `surface-container` con `Motion.effects` a pagina scorsa. Un ramo solo per i due aspetti: con due, cambiando
  Liquid Glass il contenuto si rifaceva da capo.
- `PageScrollState` è condiviso con la barra superiore (una superficie sola). `tracksPageScroll(_ enabled:)` misura solo i
  passaggi (`PageScrollState.stage(offset:)`: non scorso, scorso, titolo uscito), non ogni fotogramma. Ogni scorrimento ha il
  suo id (`update(_:offset:)`, `remove`, `reset`; vale il più scorso): con due scorrimenti in vista (Bacheca affiancata,
  Lista e Giorno durante la dissolvenza) l'ultimo che si muoveva vinceva. L'introduzione chiama `reset()` a ogni passaggio.
  Ricorda l'ultimo passaggio (`UnobservedValue`) e lo riapplica quando ricompare.
- Vista Giorno dell'Orario con Liquid Glass: `stillScroll` sta **dentro** la parte fissa, prima della settimana. Nel
  contenuto, accanto alla timeline (o come sfondo), la barra di sistema prendeva la timeline e il titolo diventava piccolo
  (verificato: dentro la `safeAreaBar` resta grande anche scorrendo).
- La vista Calendario della Dashboard senza vetro a pagina scorsa resta leggibile (giorni fuori dal mese senza forma, numeri
  in grigio); bozza, avviso dell'allineamento e barra della modifica con Liquid Glass leggibili.

### Collegamenti tra le schede
- "Mostra in Orario" (menu "Vista e filtri" della Dashboard, dopo "Vai a oggi") e "Mostra in Dashboard" (in cima a "Opzioni
  dell'orario", spento con la bozza in anteprima) usano `model.openedLink`, come i widget. "Mostra in Orario" non c'è con la
  scheda Orario nascosta; senza BCW+ c'è e `MainTabView` cancella il collegamento (la scheda bloccata invita all'acquisto).
- La scheda di arrivo cambia giorno con la transizione solo se è in vista (`isOnScreen`), altrimenti senza animazioni. Un
  collegamento arrivato prima della prima comparsa dell'Orario lo prende `adjustInitialDay` (`consumeLink` aspetta
  `adjustedInitialDay`). Prove: `-BCWScript "6:action=totimetable;12:action=todashboard"`.

### Orario: ore uguali di seguito
- Nella Lista un gruppo di ore uguali è `EntryGroupCard` (`TimetableDayList.swift`, schizzo dell'utente): colonna degli orari
  da 46 punti (inizio e fine grandi, passaggi piccoli in `onSurfaceVariant`), linea della tinta per tutta l'altezza
  (`GroupLine`, onda nella bozza), con tinte diverse linea e sfondo (`GroupFill`) per fascia; a destra materia, docente e
  aula solo se uguali in tutte le ore, durata del gruppo (`TimeOfDay.duration`). Ciò che riguarda un'ora sola (In corso,
  Verifica, nota, file, docente o aula diversi) sta a metà della sua fascia. `EntryGroupLayout`: fasce uguali da almeno 52
  punti, il titolo evita solo le parti alla sua altezza; le parti vanno passate nell'ordine linea, titolo, orari (ore + 1),
  parti delle ore, fasce da toccare. Il tocco apre l'ora toccata; il menu contestuale solleva la card e sceglie l'ora nei
  sottomenu (`EntryGroupContextMenu`); con VoiceOver ogni ora è un pulsante.

### Dettaglio di un evento da un collegamento
- `bcw://orario?giorno=…&evento=<id>` (`DeepLink.timetableEvent`) apre il dettaglio. Se il giorno è oggi apre l'ora del gruppo
  in corso (l'attività porta l'id della prima). Prima chiude i fogli dell'orario senza modifiche (verifiche nascoste,
  selettore della data, dettaglio senza modifiche) e lascia stare quelli con lavoro in corso (editor, palette, spostamento,
  generatore, dettaglio con modifiche, domanda sugli altri eventi, selettori di file e foto: `hasPendingChanges`); in quel
  caso resta solo il giorno.
- Il dettaglio aspetta (`pendingDetail`, `schedulePendingDetail`): 450 ms, poi controlla `PresentedSheet.state`
  (`Platform.swift`: `presentedViewController` della finestra in primo piano; `closing` = in chiusura, riprova fino a 4 volte
  ogni 250 ms). Con un foglio presentato fuori dall'Orario (cambio account, BCW+, altre schede) non compare. Sotto il blocco
  con Face ID o con l'introduzione aperta (`appIsBlocked` nell'ambiente, da `RootView`) aspetta lo sblocco. Se l'evento non
  c'è più resta il giorno. Verificati con `simctl openurl` a freddo, a caldo, con Liquid Glass, con il blocco (volto non
  riconosciuto: niente; sbloccato: il dettaglio) e con il cambio account aperto; il tocco vero sull'attività no.
- I `.m3Dialog` del dettaglio ("Errore", "Applicare le modifiche anche agli altri eventi…") stanno prima di `.m3Sheet()`,
  cioè dentro l'`overlayHost` del foglio: dopo finivano dietro il foglio e "Fine" e la X sembravano non fare nulla (bug della
  4.0). Regola generale: un dialogo di un foglio va prima di `.m3Sheet()`.

### Attività in diretta
- Ora compatta di serie: l'interruttore è "Ora estesa" (`Preferences.liveActivityExtendedTime`, solo su questo dispositivo;
  la chiave vecchia `liveActivityCompactTime` si toglie all'avvio). `ActivityIslandTimer` sotto l'ora usa una finestra su
  `.units` in `pt_PT` ("-59min", "-9min", "-59s"); da un'ora "1h" più i minuti presi dalla fine del testo in swahili
  (`minutesStyle`, "saa -01 na dak 23", `minutesCut`; senza un taglio valido "1h 23min"). Nel minuto esatto delle ore piene
  si vede "1h" (il testo swahili non ha i minuti a zero): limite accettato. Sotto `staleFloor` sempre
  `Text(timerInterval:)`. Nel formato esteso il tempo è allineato verso la fotocamera ("9:59").
- Azione al tocco (`Preferences.liveActivityTapAction`, `LiveActivityTapAction`): "Apri BCW" (`bcw://app`, ignorato da
  `AppModel.open`), "Apri l'orario" (di serie), "Mostra l'evento". Sta nello stato (`tapAction`); `widgetURL` usa
  `TimetableActivityState.url(dayKey:isStale:)` secondo la fase al momento del disegno (lezione, intervallo `breakID` o
  lezione dopo, giorno a lezioni finite).
- Sottopagina Impostazioni › Orario › Attività in diretta (`LiveActivitySettingsView`, voce `LiveActivitySettingsGroup` con lo
  stato come sottotitolo): interruttore, Impostazioni di iOS, "Ora estesa" (solo iPhone), "Toccando l'attività".
- Scheda Orario nascosta = nessuna attività: `currentWishes` vuoto, quella in corso o programmata si chiude subito (senza
  "Lezioni finite" né giorno fermato); l'interruttore (`Preferences.liveActivitiesSwitch`, anche nell'introduzione) è spento
  e disabilitato ma il valore salvato resta. `LiveActivityManager.observePreferences` riallinea a ogni cambio.
- Isola stretta (in orizzontale è verticale; `isDynamicIslandLimitedInWidth`, `DynamicIslandWidthSwitch`): a destra un anello
  di avanzamento (`limitedRing` = 26) al posto del tempo; `TimetableActivityIsland.forcesLimitedWidth` nella galleria.
- Espansa "Lezioni finite" (solo la forma): cerchio da 40 spostato di `concentricShift` per essere concentrico con l'angolo
  dell'isola (misurato sull'iPhone 17, scarto ~1 px; altri modelli no). Prova: `-BCWLiveActivityLastLeft S`.

### Widget
- "Accedi" ad accesso fatto: l'App Group era fisso nel codice; con AltStore/SideStore i gruppi diventano
  `<gruppo>.<TEAMID>` e con certificati senza gruppi non ce ne sono, quindi `containerURL` era `nil`. `Shared/AppGroup.swift`
  sceglie tra `BCWAppGroup` degli Info.plist (impostazione `BCW_APP_GROUP`), `ALTAppGroups`, i gruppi di
  `embedded.mobileprovision`, `<gruppo>.<team>` e `group.<bundle id>`; vale un candidato se la cartella `Widgets` si crea. Un
  risultato vuoto si rifà dopo 60 s. L'app scrive in tutti i contenitori, l'estensione legge il più recente. Senza
  contenitore: `UnavailableWidgetView` ("Widget non disponibili") e avviso in Impostazioni › Generale › Informazioni
  (`AppGroup.sharesWithWidgets`). Istantanea illeggibile (prima del primo sblocco): segnaposto `.redacted` e nuovo tentativo
  dopo 5 minuti. NaN codificati come testo. Prove: `-BCWAppGroupOverride none`, `-BCWWidgetGallerySource unavailable`,
  `BCW-APPGROUP`. Non provato con un IPA di AltStore, SideStore o Feather.
- Orario medio su due colonne (`TimetableRowList(columns: 2)`): dall'alto a sinistra, poi a destra, la lezione in corso in
  cima alla prima; `ViewThatFits` prova numero di lezioni (max 8), stile, divisione; gruppi per colonna. Righe strette
  (`TimetableLessonRow(narrow:)`): ora larga 40 punti ("10:00" è largo circa 38), 6 punti prima della tinta, materia fino
  all'85%, aula solo se entra, lezione in corso senza docente.
- Prossima verifica: nel biscotto solo giorno e mese abbreviato (`WidgetDates.monthShort`); il conto alla rovescia ("Domani",
  "Tra 5 giorni") in un chip tonale sotto "VERIFICA"; in basso "Lunedì · 9:00".

### BCW+
- Acquisto promosso: `PlusStore.start()` parte da `BCWApp.init`, così `PurchaseIntent.intents` ascolta anche all'avvio a
  freddo dall'App Store; transazioni solo con i dati leggibili (`ProtectedData`). Con BCW+ già attiva solo un avviso;
  altrimenti `pendingRequest = .promotedPurchase`, mostrato da `PlusRequestPresenter` (mai con `isBlocked`, dopo
  l'introduzione, quando nessun altro foglio è aperto) e avviato da `PlusPaywallView` (0,45 s dopo). Build GitHub: solo
  l'avviso che BCW+ è inclusa. `Product.PromotionInfo.updateProductVisibility`: nascosta dopo l'acquisto, di nuovo visibile
  dopo un rimborso (`plusPromotionVisibility`).
- "Riscatta un codice" accanto a "Ripristina acquisti" e in Impostazioni › Generale › BCW+ (senza acquisto)
  (`PlusCodeRedemption`: da iOS 27 `offerCodeRedemption(options:isPresented:onCompletion:)`, con iOS 26 quella vecchia).
  BCW+ arrivata da fuori (codice, "Chiedi di acquistare", altro dispositivo, ultimi 2 giorni) apre il grazie
  (`opensOnThanks`). `Config/BCW.storekit` ha un codice d'offerta di prova.
- Prove: `-BCWPurchaseIntentTest YES` (con `-BCWPurchaseIntentDelay N`), `BCW-PLUS` nella console. Sul telefono:
  `itms-services://?action=purchaseIntent&bundleId=com.bcw-classeviva.app&productIdentifier=com.bcw_classeviva.app.plus`.
- App Store Connect: BCW+ › App Store Image (`Config/AppStore/BCWPlus-1024.png`) › Promote on the App Store; va approvata con
  una versione che contiene questo codice (fino a 24 ore dopo). Codici: BCW+ › Offer Codes (monouso, personalizzati,
  sandbox; 10 offerte attive, codici validi solo con l'app distribuita). Non verificati: foglio dei codici con StoreKit
  Testing, acquisto promosso vero, `PromotionInfo` in sandbox.

### iPhone in orizzontale
- Richiesta dell'utente: un layout vero ispirato all'iPad, non quello verticale allargato. Ambiente `phoneLandscape`
  (`WindowLayoutReader`, solo iPhone, senza animazione: la struttura cambia sotto la rotazione di sistema); misurato su uno
  sfondo che ignora le zone sicure (`Color.clear.ignoresSafeArea()`), non sulla radice: la radice si accorcia con la
  tastiera e su un iPhone piccolo in verticale (SE con Zoom schermo) l'altezza rimasta scendeva sotto la larghezza
  (revisione finale; lo stesso per `windowIsLandscape` dell'iPad). Fogli (`m3Sheet`) con `phoneLandscape = false`;
  selettori della data e dell'orario e BCW+ guardano `verticalSizeClass == .compact && !isPad`.
- Misure (`enum PhoneLandscape`): colonne laterali da 272 (380 sull'iPad), barra di navigazione laterale da 80
  (`PhoneLandscapeRail`, senza Liquid Glass, al posto della barra in basso; ignora la tastiera come la barra in basso),
  ore della settimana da 44. `widePage`/`WidthThreshold.resolve`: sull'iPhone in orizzontale le soglie fino a 792 valgono
  vere, quindi le pagine si affiancano come sull'iPad. `TopAppBar(compact:)` alta 52 (64), `SearchAppBar` 48 (56),
  `PageBarBackground` anche sotto le zone non sicure ai lati. `IslandSideReader`: lato della Dynamic Island dall'orientamento
  della scena (KVO e `layoutSubviews`, sempre al giro dopo): con l'isola a destra la barra prende la zona a sinistra.
- Orario: la vista Giorno è la settimana (`CalendarBar(showsDays: false)`, intestazioni "Lun 7"), come sull'iPad; la Dashboard
  scorre il mese insieme ai prossimi giorni; giorno in grande a 30 punti nella Lista. Bacheca: la riga dei dati passa su
  due righe se non c'è posto (`ViewThatFits`); introduzione: parte fissa larga quanto la finestra, `OnboardingHero` in
  una colonna da 280.
- Bacheca e Impostazioni in colonna aprono la pagina dalla selezione (`selected`/`collapsedNotice`, `pane`/`collapsedPane`)
  e non con un `NavigationLink`: ruotando due volte riappariva sopra la pagina aperta una scelta vecchia.
- Prove: `-BCWOrientation landscape|landscapeLeft|landscapeRight|portrait` (all'avvio) o `-BCWScript "N:orientation=…"`
  (rotazione vera: all'avvio in verticale dopo uno stato orizzontale la vista Giorno può partire da un'ora sbagliata, ruotando
  no). Il trascinamento degli eventi nella settimana vuole un `touch_path` fermo circa 600 ms. Sul simulatore la tastiera su
  schermo compare solo se il campo prende il fuoco con un tocco vero.
- Limiti: il FAB copre in parte l'ultima colonna della settimana; con Liquid Glass la settimana mostra circa due ore e mezza;
  in modifica la barra degli strumenti copre il centro della settimana; con la tastiera aperta la pagina, più alta dello
  spazio rimasto, sale di circa 20 punti insieme alla barra laterale. Non provati iPhone SE, mini, Pro Max né il telefono vero.

### Altro
- Barre d'avanzamento ondulate: dritte finché la parte piena è più corta di una lunghezza d'onda, poi l'onda cresce fino a
  1,5 lunghezze d'onda (`WaveRamp.scale(length:wavelength:)`, anche nei widget; `RingShape` con la lunghezza dell'arco).
  Le linee che non sono avanzamenti (intervalli, bozza) restano ondulate. Verificato sulla card "Adesso" (2, 4 e 6 minuti).
- Andamento della media: la selezione sta in `TrendSelection` (`@Observable`, data grezza `@ObservationIgnored`, indice che
  cambia solo al cambio di punto), grafico `TrendChart` `Equatable`, segno scelto `TrendMarker` nel `chartOverlay` (unica
  vista animata). Prima ogni movimento ricostruiva il grafico e accumulava molle. Non mettere `.animation` né stato osservato
  con i valori grezzi della selezione sul `Chart` (misurato: thread principale al 15% trascinando).
- "Esci dalla demo" solo nella demo senza account salvati; con account si esce toccandone uno (`switchAccount` passa da
  `leaveDemo()`).
- iPad con Liquid Glass: `SidebarBottomActions` con 16 punti ai lati (Impostazioni toccava il bordo); verificato.
  `-BCWSidebarBottomInset N` (solo DEBUG).
- Introduzione: sull'iPad le anteprime di Material 3 e Liquid Glass sono un iPad disegnato (`PadInterfacePreview`), in
  orizzontale se la finestra è più larga che alta (`windowIsLandscape`); prova `-BCWOnboardingPadPreview
  landscape|portrait|phone`. "Cosa ti serve?" con la scheda Orario spenta: "Attività in diretta" e "Verifiche nell'orario"
  disabilitate al 50%. "Salta" senza conferma rivedendola con un accesso fatto (`isReplay`), cerchio dal pulsante
  (`SkipButton`).
- Verifiche nascoste, aggiornando alla 4.1 (`TimetableStore.markTestRuleDefaults41`, una volta per account, chiave
  `testRuleDefaults41`): se le regole sono quelle di serie della 4.0 (tutte vuote, `TestHidingRules.none`) diventano quelle
  nuove (verifiche senza lezione nascoste). Un account senza orario salvato viene segnato subito. Non coperto: un account BCW
  senza orario sul dispositivo che lo riceve dal server già della 4.0 (`applyRemote` non lo aggiorna).
- Gruppi di ore uguali (`EntryGroupLayout`): le parti della prima ora ("Verifica", "In corso"…) stanno nell'angolo in alto a
  destra come nelle righe singole, quelle delle ore dopo a metà della loro fascia.
- Emblema di BCW+ (disegno dell'utente): in Tu, con BCW+ acquistata, l'avatar ha il contorno ondulato (`PlusAvatarRing`,
  `MaterialShapeOutline`, gira con l'avatar) e attorno `PlusEmblem` (fermo): un cerchio nel primario a 0,685 volte l'avatar,
  interrotto in alto da "BCW+" e in basso da "SBLOCCATO" (Google Sans Flex 850, ROND 100, 0,165 volte l'avatar, "BCW+" 0,195 perché il "+" finisca
  all'altezza della fine dell'arco destro, con la base delle maiuscole alla stessa distanza dal cerchio; in `Theme.ink`),
  scritte lettera per lettera in un `Canvas` con il centro delle maiuscole sul cerchio; gli archi finiscono arrotondati a
  `padding` dalle scritte (richiesta dell'utente: nel disegno erano tagliati). Gli archi sono due tracciati: in uno solo
  `addRelativeArc` univa il secondo al primo con una linea dritta. Impostazioni › Generale › BCW+ › Immagine profilo
  (`Preferences.plusAvatarStyle`, `PlusAvatarStyle`: Emblema, Contorno, Semplice; sincronizzata come impostazione). Sull'iPad
  l'avatar in alto a destra ha sempre solo il contorno, qualunque sia la scelta (richiesta dell'utente). In Tu l'emblema
  (`PlusEmblemDecoration`) sta fuori dal pulsante dell'avatar: premendo sbiadiscono e girano solo biscotto e contorno, e
  solo il cerchio dell'avatar si tocca. Provati con
  `-plusAvatarStyle emblem|outline|plain`, chiaro e scuro, Liquid Glass, iPhone in orizzontale e iPad.
- Server BCW: l'indirizzo predefinito non si mostra; `BCWServer.displayName` ("Server ufficiale di BCW" o l'host),
  `isOfficial`, `inSentence`; l'indirizzo ufficiale scritto a mano vale come quello predefinito.

### Introduzione sull'iPad largo
- Richiesta dell'utente: come la versione web desktop. Da 840 punti (sotto 816 si torna indietro), solo con `WindowClass.isPad`
  e `windowClass == .regular` (`OnboardingView.wide`, ambiente `onboardingWide`): barra in alto (indietro, avanzamento,
  Salta) su `surfaceContainer` e un pannello `surface` (angoli `radii.xli`, largo al massimo 1240, alto al massimo 820) in
  due colonne (`OnboardingColumns(.proportional)`: 5/12 e 7/12 con 56 punti in mezzo, come la griglia 5fr/7fr del web). A
  sinistra titolo e spiegazione (`OnboardingAsideHeading`, 40 e 16 punti, mandati da `OnboardingPage` con
  `onboardingHeadingSink`) sopra la forma o l'orbita; a destra il contenuto e le azioni in fila, allineate a destra con la
  principale per ultima (`OnboardingActionsLayout(wide:)`, come `.ob-actions` del web, a capo se non ci stanno). Il
  passaggio resta nello stesso posto della gerarchia: cambiando finestra i campi non ripartono.
- Due azioni secondarie affiancate (`OnboardingSecondaryActions`): nella finestra stretta un `HStack`, sull'iPad largo il
  solo contenuto, che diventa voci della fila (come `display: contents`). Dentro un `HStack` misurato a misura ideale i due
  pulsanti si dividevano lo spazio a metà e il primo veniva troncato ("Ho già un…").
- Dashboard: `RecommendationBadge` sotto la scelta consigliata (`OnboardingDashboardPage.recommended`): "Consigliato" sotto
  Lista sull'iPhone, "Consigliato per iPad" sotto Calendario sull'iPad.
- Notifiche: sotto l'interruttore dei Promemoria la riga "Orario" (`SelectRow` su `reminderHour`, come in Impostazioni),
  disabilitata e al 50% con i promemoria spenti; cambiando l'ora i promemoria si riprogrammano.
- Account BCW (`OnboardingBCWOrbit.swift`, schema dell'utente): la nuvola al centro (la disegna `OnboardingHero`, così si
  trasforma dalla forma del passaggio prima), due orbite (interna liscia, esterna ondulata, `WavyCircle`) con tre funzioni
  ciascuna (`BCWFeature`: account, orario, aspetto, compiti fatti, dispositivi, credenziali cifrate) in forme di M3
  Expressive, in versi opposti (54 e 80 s a giro) con le icone dritte. Toccando una funzione o i puntini cambia la
  spiegazione (`BCWFeatureCard`, alta quanto la più lunga; sull'iPad largo `BCWFeatureList`); finché non si tocca nulla si alternano ogni 4,5 s. Stato in
  `BCWOrbitModel` (forma e passaggio stanno in rami diversi). Con il modulo aperto o un account già fatto torna la forma;
  con il movimento ridotto niente rotazione né alternanza.
- Rotazioni senza fine: `.animation(.linear…repeatForever) { $0.rotationEffect(…) }`, cioè solo sulla rotazione; altrimenti
  anche comparsa, scelta e misure seguirebbero l'animazione senza fine. Con un'animazione di SwiftUI la parte toccabile
  resta dove partiva: il tocco è un `SpatialTapGesture` sull'orbita che calcola dove si trova ogni funzione in quell'istante
  (`spinStart`).
- Verificato sull'iPad Pro 13" in verticale e con `-BCWFakeWindow 1180x820`, tutti i passaggi.

### Menu di debug (solo build GitHub)
- Richiesta dell'utente: Impostazioni › Debug (`SettingsPane.debug`, ultimo gruppo, icona `tune` nel colore dell'errore),
  nella build GitHub anche in Release. `DebugMenuView.swift` e `DebugOverrides.swift` sono dentro `#if !APPSTORE` e nella
  build dell'App Store non vengono compilati (`SettingsPane.showsDebug` falso). Ciò che serve al menu e prima era solo DEBUG
  è `#if DEBUG || !APPSTORE`: galleria dei widget (`WidgetGalleryView(liveOnly:)`), prova dell'attività in diretta e
  `sampleItems`, lezione in corso nei widget (`applyTestShift`), codice d'offerta finto. I messaggi `BCW-LIVE` restano DEBUG.
- `DebugOverrides.shared` (`@Observable`). Salvati (servono anche ai widget e dopo un riavvio): BCW+ (`plus`: Build GitHub,
  App Store senza BCW+, App Store con BCW+; `debug.plus`, anche come argomento `-debug.plus appStoreUnlocked`) e lezione in
  corso nei widget (`debug.widgetNowLesson`). Solo finché l'app resta aperta: ora simulata (`nowMinute`, letta da
  `TimeOfDay.nowMinutes` e dalla galleria, non dai widget veri), rete lenta (3 s) o assente (`simulateNetwork`, in
  `URLSessionTransport.send` e nella demo), classe della finestra dell'iPad (`WindowLayout.resolve`), animazioni lente
  (`layer.speed` 0,2 delle finestre). Con una prova attiva in cima c'è "Togli tutte le prove".
- BCW+ simulata: `BuildVariant.current` è calcolata (la build vera è `BuildVariant.compiled`), `PlusStore.isPurchased`
  legge l'override, acquisto, ripristino e codici riescono subito senza StoreKit (`simulatesStore`) e l'acquisto passa a "con
  BCW+". Tutto ciò che legge `isUnlocked` segue da sé, anche i widget (`WidgetExporter` legge l'override dentro
  l'osservazione). Verificati: emblema in Tu, scheda Orario bloccata, acquisto finto con il grazie, banner delle Impostazioni.
- Sezioni: BCW+ (schermata, grazie, acquisto promosso); Schermate (introduzione da un passaggio, `Onboarding.present(fromStep:)`
  con `debugStartStep`; note di rilascio e avviso di versione nuova con l'ultima release, `UpdateChecker.debugPresent`; errore
  in cima; attività chiusa da iOS); Interfaccia; Rete e dati (aggiorna, svuota la cache, strada dei compiti); Widget
  (galleria a tutto schermo, ricarica, widget aggiunti, istantanea, App Group); Attività in diretta (prova con durata e
  inizio scelti, `LiveActivityManager.startDemo`, tutte le fasi, "Chiudi tutte le attività", che segna il giorno come
  fermato); Notifiche (permesso, promemoria in programma, notifica di prova tra 5 s, "Rendi nuove le ultime novità" con
  `NewsNotifications.forgetLatest`, ripianifica, aggiornamento in background); Diagnostica (versione, build, sistema,
  accesso; "Copia la diagnostica" senza nomi né credenziali); BCW Companion (solo sull'iPhone, `CompanionDebugSection`:
  vedi "Menu di debug" nella sezione di BCW Companion).
- Sul simulatore i menu di sistema delle `SelectRow` con Liquid Glass si aprono solo con un `touch_path` di circa 60 ms
  (con 130 ms o `tap` no).
- Verificati sul simulatore: build GitHub (Debug) sull'iPad e sull'iPhone 17; la build GitHub in Release compila e ha il
  menu; la build dell'App Store compila e il binario non lo contiene (nessuna sua stringa).

## 4.1.2 (build 4, dicembre 2026)
Le novità della 4.1.2 di BCW per Android (ramo `claude/jolly-newton-6wvsxb` di BCW-android, registro in `AGENTS.md`),
portate su richiesta dell'utente con le stesse chiavi. Solo scritto: non compilato né provato (niente Xcode nell'ambiente).
- Media delle medie di serie (`Preferences.averageMode`). Chi aveva salvata `allGrades` passa a `subjectAverages` una volta
  sola per dispositivo (`averageModeDefaults412` in UserDefaults, come `testRuleDefaults41`), non prima del primo sblocco
  (`ProtectedData.isAvailableAtLaunch`); la sincronizzazione lo vede come una modifica fatta qui. L'andamento dei Voti senza
  una materia segue il calcolo scelto (`GradeBook.runningAverage`, somme per materia in `RunningTotals`): l'ultimo punto è il
  numero grande dei Voti. Prova nell'autotest dell'orario ("andamento: media delle medie per materia"). `GradeBook` resta
  `allGrades` di serie (l'autotest del simulatore lo usa).
- Giorno dell'andamento sempre su una riga (`TrendDayLabel`, `ViewThatFits`: "Lunedì 5 ottobre", "Lun 5 ottobre",
  "Lun 5 ott", "5 ott"): trascinando il grafico l'intestazione non va più a capo.
- Introduzione, orbita dell'account BCW: l'orbita della funzione scelta sta sopra l'altra (`zIndex`), così dove due icone si
  sovrappongono quella scelta è davanti anche nell'orbita interna.
- Menu di debug › Demo: "Demo come account genitore" (`DebugOverrides.demoParent`, chiave `debug.demoParent`, salvata; letta
  da `DemoTransport.isParentDemo` insieme a `-BCWDemoParent`). Cambiandola la demo riparte da capo
  (`AppModel.restartDemo`: dati e cache della demo cancellati, orario tenuto); "Togli tutte le prove" la spegne.
- Tu › Calendario scolastico: sotto "Anno scolastico", nella stessa lista segmentata, la card delle assenze
  (`AttendanceSummary`, dati in `Store/Attendance.swift`): giorni di assenza intera fino a oggi, presenze e assenze in
  percentuale sui giorni di lezione passati (barra divisa `AttendanceBar`) e quante assenze restano. Limite di serie un quarto
  dei giorni di lezione (DPR 122/2009); la matita apre `AbsenceLimitSheet` (0–366, "Usa il valore di serie"), che lo salva per
  account in `Preferences.absenceLimits` (`AppModel.cacheOwner` → giorni, `demo` per la demo), sincronizzata come
  impostazione (`.object` di `JSONValue`, tutto o niente come Android). Il valore di serie non si salva.
- Dashboard: una vista per il layout mobile (`dashboardMode`, quella di sempre) e una per il layout desktop
  (`dashboardModeDesktop`: `windowClass == .regular || phoneLandscape`), sincronizzate tutte e due. Aggiornando, quella
  desktop parte dalla vista scelta finora; `CloudSync.upgradedSettings` copia `dashboardMode` in `dashboardModeDesktop` nei
  documenti del server che non ce l'hanno (versioni precedenti), così BCW-api non cambia. Menu "Vista e filtri" e
  introduzione cambiano la vista del layout in uso; Impostazioni › Dashboard le mostra tutte e due con "In uso ora".
- Non portato: anteprima dei documenti di Office, RTF, CSV e iWork: su iOS c'è già Quick Look (OpenDocument e "Avanzamento"
  dell'attività in diretta sono arrivati con la 5.0, vedi "Altre novità di Android (5.0)"). Freccia di "Obiettivo" a destra: iOS l'aveva già.
  Build del Play Store e widget (4.1.1): solo Android.

## Accesso con SPID e CIE e avviso delle sezioni (5.0)
Richiesta dell'utente (dicembre 2026), portati da BCW per Android (rami `v4.2-spid-cie` di BCW-android e di BCW; l'accesso
provato da lui su Android). Nato sul ramo `v4.2-spid-cie`, ora in `v5.0`. Solo Classeviva: didUP, Nuvola e Axios sono fuori dalla
5.0. In beta (etichetta sul pulsante).
- Protocollo (come l'app ufficiale; non documentato): la pagina `web.spaggiari.eu/home/app/default/login_spid.php?mob=on`
  manda da SPID o CIE e finisce su `…/mspidauth.php`, dove si sceglie il profilo e compare il token (elemento con id o nome
  `spid-patoken`), oppure apre `eu.spaggiari.classevivastudente://spid-callback?spidToken=…` ("+" è un più). Dura circa un
  minuto: `POST /auth/spidlogin` `{"pa":…,"rf":null}` senza `Z-Auth-Token` dà il token dell'API e, nell'header
  `Z-Spid-Rauth`, la credenziale di rinnovo. Rinnovo: `POST /auth/spidrf` `{"pa":…,"rf":…}`; la credenziale può cambiare
  ogni volta e la vecchia non vale più. `PATokenNotYetExpired` = troppo presto (vale il token di prima);
  `RFTokenNotValid`/`InvalidPAToken` = da rifare (circa 30 giorni).
- `Credentials.identity` (`DigitalIdentity` nel Portachiavi, mai nei messaggi: `description` e specchio vuoti; password
  vuota). `ClassevivaClient`: `login(identityToken:)`, `renewIdentity` dentro `loginTask` (un solo rinnovo per più richieste,
  finito anche se chi l'ha chiesto se ne va o l'app va in secondo piano), `onIdentityRenewed` salva subito
  (`AppModel.identityRenewed`). Un guasto o una pagina HTML d'errore non è un accesso scaduto (`isRefusal`: 400/401/403/422
  con un oggetto JSON). Le richieste usano `ensureToken()`, che rinnova 2 minuti prima della scadenza.
- `IdentityLogin.swift`: regole della navigazione (`IdentityLogin.step`, uguali ad Android) e `IdentityLoginFlow`, che tiene
  la `WKWebView` (dati solo in memoria). Non `ASWebAuthenticationSession`: il token può comparire solo dentro la pagina e lo
  schema di ritorno è quello dell'app ufficiale. BCW esegue JavaScript solo sulla pagina finale di Classeviva, in un mondo
  separato, controllando `location.origin`. Il sito è sempre scritto in cima al foglio.
- CIE sull'iPhone: gli indirizzi con `/OpenApp` del server della CIE (`servizicie.interno.gov.it`) aprono CieID con
  `CIEID://<pagina>&sourceApp=bcw`; CieID torna con `bcw:https://…` (`RootView.onOpenURL` → `IdentityLoginFlow.handle`, solo
  se l'accesso è aperto e solo https della CIE o di Classeviva). L'indirizzo di ritorno contiene ancora `/OpenApp` ma va
  aperto nella pagina: rimandarlo a CieID fa scadere la sessione (per 20 s dal ritorno). Sull'iPad la pagina è quella per
  computer, con il codice QR (l'iPad non ha l'NFC).
- `IdentityLoginSheet.swift`: `.identityLogin(isPresented:explains:signedIn:)` (accesso, introduzione, avviso), con prima la
  spiegazione. L'account si salva dentro il foglio (`signInWithIdentity`), ma si apre (`enter`) a foglio chiuso: aprirlo
  cambia l'interfaccia sotto. Rientrando con SPID in un account che aveva la password resta lo stesso account, con orario e
  nome utente di prima (`CompanionLink.profileKey`).
- Con l'account BCW (richiesta dell'utente, 26 dicembre 2026, come su Android): un account con SPID o CIE si aggiunge anche lì e
  sta nell'elenco accanto a quelli abbinati, ma solo su questo dispositivo, perché il server non può verificarlo
  (`SavedAccount.usesIdentity`). `saveAccounts` lo tiene in `classeviva.accounts` con gli account del dispositivo (quelli con la
  password restano da parte), non in `bcw.accounts`; l'elenco del server non lo toglie, il suo orario non si sincronizza e
  uscendo da BCW resta, aperto se era quello in uso. Dove conta se un account è sul server usare `isLinked(_:)` o
  `isActiveLinked`, non `isCloud`: per uno non abbinato c'è "Esci da questo account" al posto di "Scollega".
- Limiti: gli account con SPID o CIE non vanno su Apple Watch (due dispositivi si toglierebbero la credenziale a vicenda). Niente anni precedenti né sessione del sito per i compiti (vogliono la password).
- Avviso in cima a Dashboard e Voti (`RefreshBanner`, su Apple Watch in Altro): `AppModel.refreshMessage`, cioè `lastError`
  (rete, accesso) o le sezioni non aggiornate con il motivo (`RegisterSection.failureMessage`, `failures`), per esempio
  "Classeviva non ha aggiornato le assenze: «…». Il resto è aggiornato.". Prima si vedeva solo la risposta del server.
  Con l'accesso SPID o CIE scaduto (`identityExpired`) c'è "Accedi di nuovo", che apre il foglio da `RootView`
  (`IdentityLoginPresenter`).
- Prove (solo DEBUG, `IdentityLoginTests.swift`): `-BCWIdentitySelfTest YES` (scambio, rinnovo, account salvati, navigazione,
  CieID, testi dell'avviso; `BCW-SELFTEST PASS/FAIL`), con `-BCWIdentityFake YES -BCWKeychainService autotest` anche gli
  account insieme all'account BCW; `-BCWIdentityFake YES|expired|sections` con `-BCWKeychainService prova`: Classeviva finto, server
  BCW finto (`BCWTestServer`: entra chiunque e trova un account abbinato) e una pagina di prova al posto del sito (con `expired`
  i rinnovi sono rifiutati, con `sections` assenze e note non si aggiornano).
- Verificato (dicembre 2026, Xcode 27.0): compilano `BCW`, `BCW App Store` e `BCWCompanion` (gli ultimi due solo compilati);
  autotest dell'accesso, dell'orario e dei widget PASS. Sull'iPhone 17 simulato (iOS 27.2): pulsante, spiegazione e sito vero
  di Classeviva fino a `eid.istruzione.it`, che chiede la scuola (nessun accesso fatto); con la pagina di prova domanda del
  sito, avvisi di CieID e dell'app del gestore mancanti, accesso, riga "SPID o CIE (beta)" in Account, accesso scaduto con
  "Accedi di nuovo" (l'account resta uno solo), sezioni non aggiornate, introduzione, Liquid Glass con tema scuro. Sull'iPad
  Pro 13" simulato accesso, spiegazione e pagina di prova.
- Account con SPID o CIE insieme all'account BCW, verificato sull'iPhone 17 simulato (iOS 27.2) con i server finti: accesso
  all'account BCW, "Aggiungi un account Classeviva" con SPID, elenco (trattino per quello abbinato, cestino per l'altro),
  conferma di "Esci da BCW" e, dopo, l'account con SPID ancora aperto. Autotest PASS. Sull'iPad Pro 13" simulato accesso, menu
  dell'avatar e foglio "Aggiungi account" con il pulsante di SPID e CIE. Non provato con un account BCW vero.
- Da verificare: un accesso vero con SPID e con CIE, andata e ritorno da CieID, scelta del gestore e la sua app, il rinnovo
  vero e l'accesso da rifare dopo circa 30 giorni, iPhone e iPad veri. Sull'iPad simulato, con il Mac molto carico, la pagina
  è rimasta bianca una volta finché non si è toccato "Ricomincia" (non nelle tre aperture dopo): causa non trovata.

## BCW Companion (Apple Watch, 5.0)
Il ramo `v5.0` contiene tutto ciò che esce con la 5.0 (scelta dell'utente, 26 dicembre 2026): novità della 4.1.2, BCW
Companion, funzioni intelligenti, accesso con SPID e CIE e gli altri ritocchi. Le correzioni per la 5.0 vanno lì.
Fino al 27 dicembre 2026 la 5.0 si chiamava 4.2: il numero è cambiato perché ha molte novità insieme (scelta
dell'utente) e i rami `v4.2…` ora sono `v5.0…`. Le chiavi salvate `accentColorDefaults42` e `appIconThemeColor42` tengono
il nome di prima: cambiandolo, il passaggio al viola si ripeterebbe dove è già stato fatto.
Richiesta dell'utente (dicembre 2026). Ramo `v5.0` (prima `v4.2`, `v4.2-companion` e `claude/project-thread-ldmsph`), partito dalla 4.1.2:
è la 5.0 (versione 5.0, build 6, scelta dell'utente). Sul Mac dell'utente sta nella cartella del progetto, non in un
worktree (richiesta dell'utente, 21 dicembre 2026). Scritto senza Xcode; **compila** (Xcode 27.0, dicembre 2026), provato con la demo sul
simulatore (vedi "Verificato" e "Da verificare" sotto). In futuro l'utente vuole rifarla anche per Wear OS.
- Nome: "BCW Companion" quando si parla dell'app per l'orologio. Funzioni scelte dall'utente: orario completo in sola
  lettura con "Adesso" e l'anello di avanzamento, più segnare una verifica su un evento (come dal telefono: per quel giorno
  o ogni settimana, `TimetableStore.setTest`); niente modifica dell'orario. Compiti e verifiche dei prossimi 14 giorni con
  le spunte (vanno all'iPhone). Voti: media generale e dei periodi, medie delle materie, voti recenti (niente andamento,
  "Obiettivo", "E se prendessi…"). Note e annotazioni, assenze e ritardi, calendario scolastico (solo l'avanzamento
  dell'anno). Complicazioni: lezione in corso (anello), prossima verifica, media, avanzamento dell'anno.
- Indipendente dall'iPhone (richiesta dell'utente): accede da sé a Classeviva e all'account BCW (`AppModel` comune), entra
  ed esce dagli account, più account insieme. Accesso: Classeviva o Account BCW, scrivendo sull'orologio o con "Accedi con
  l'iPhone" (l'iPhone chiede conferma). Si sincronizza con l'iPhone quando lo raggiunge (`CompanionLink`).
- Aspetto (richiesta dell'utente): come l'attività in diretta (Google Sans Flex, forme di M3 Expressive, accenti del tema);
  sfondo sfumato dal **nero puro** (scelta dell'utente per lo schermo OLED: eccezione alla regola "niente nero puro") al
  colore del tema (`containerBackground(for: .tabView/.navigation)`). Tema sceglibile anche dall'orologio.
- Build dell'App Store: BCW Companion è un'esclusiva di BCW+ (`PlusLockedView`; sblocca l'acquisto sull'orologio o
  quello dell'iPhone, `CompanionLink.phonePlusUnlocked`). Build GitHub: tutto sbloccato.
- Target: `BCWCompanion` (app watchOS 26, `com.bcw-classeviva.app.watchkitapp`, schema `BCWCompanion`, incorporata
  nell'app per iPhone da "Embed Watch Content") e `BCWCompanionWidgets` (complicazioni,
  `com.bcw-classeviva.app.watchkitapp.widgets`, incorporata nell'app dell'orologio). Id nel pbxproj: `BC…30`–`3E` (app),
  `BC…40`–`4A` (complicazioni), `BC…50`–`53` (incorporazione nell'app per iPhone), `BC…60`–`62` (eccezioni delle cartelle).
  Anche in `project.yml`. Info.plist: `Config/Info-Companion.plist`, `Config/Info-CompanionWidgets.plist`; diritti con lo
  stesso App Group.
- Codice comune: la cartella `BCW` non appartiene all'app dell'orologio; i file che usa sono elencati nell'eccezione
  `BC…60` (per un target che non possiede la cartella, `membershipExceptions` = file inclusi): modelli, rete, `AppModel`,
  `Preferences`, `GradeBook`, `TimetableStore`, `CloudSync`, `NewsNotifications`, `WidgetExporter`, `CompanionLink`, il
  carattere e `AppIcon.icon`. Un file nuovo di `BCW` che serve all'orologio va aggiunto lì (e in `project.yml`). `Shared`
  appartiene a tutti e tre i target, tranne le viste dei widget dell'iPhone e dell'attività (`BC…61`, `BC…62`).
  `TimetableTint` (colori dell'orario) è in `Shared/TimetableTones.swift` per le complicazioni; le funzioni che leggono lo
  `TimetableStore` restano in `BCW/Store/TimetableTint.swift`. Il layout del giorno (`TimetableLayout`,
  `TimetableDayContent`) è in `Features/Timetable/TimetableDayLayout.swift`, senza viste.
- Sostituti per l'orologio (`BCWCompanion/Shims`): `ThemeStore` (temi scuri già calcolati in
  `BCWCompanion/Resources/WatchThemes.json`, perché watchOS non ha JavaScriptCore; un colore scelto a mano arriva calcolato
  dall'iPhone, senza iPhone il tema proposto più vicino), `Theme`, `BuildVariant`/`PlusStore`, `DebugOverrides`,
  `ProtectedData`, `BackgroundRefresh`. Stessi nomi e firme di quelli dell'iPhone. Nei file comuni le parti solo per
  iPhone stanno in `#if os(iOS)` (ActivityKit, UIKit, attività in diretta, documenti di backup). `WatchThemes.json` si
  rigenera con `Config/Companion/generate-watch-themes.js` (comando nel commento in cima) quando cambiano i temi.
- `CompanionLink` (WatchConnectivity, comune ai due target): impostazioni condivise chiave per chiave (`SettingsLedger`,
  vince la più recente, a parità l'iPhone), le stesse dell'account BCW senza l'icona dell'app; con le impostazioni separate
  (`Preferences.companionSharesSettings`, di serie uguali) passano solo compiti fatti e orario
  (`SyncCategory.companionAlwaysShared`) e sull'orologio l'account BCW non sincronizza le altre. Impostazioni
  dell'orologio (`watch`): l'orologio ne è la fonte, l'iPhone ne tiene una copia per Impostazioni › Companion
  (`setWatchSetting`). Orario degli account salvati sul dispositivo per profilo (nome utente e codice: gli id sono diversi
  sui due dispositivi), vince il salvataggio più recente; quelli dell'account BCW passano dal server. Stato con
  `updateApplicationContext`, orari con `transferUserInfo`, richiesta e invio degli account con `sendMessage`.
- Notifiche: l'orologio controlla le novità da sé (aggiornamento in background di watchOS), ma salta i tipi che l'iPhone
  ha controllato negli ultimi 45 minuti (`NewsNotifications.delivers`), così non arrivano due volte. I promemoria li fa
  l'orologio solo se BCW non è installata sull'iPhone. Il permesso si chiede accendendo una notifica sull'orologio o, se
  accese dall'iPhone, alla prima apertura.
- iPhone: Impostazioni › Companion (sotto Account, solo sull'iPhone): vedi "Impostazioni › Companion e accesso con
  l'iPhone" sotto. "Impostazioni uguali all'iPhone" è anche in Account › Da sincronizzare.
- Orologio: `NavigationStack` con le pagine in verticale (`TabView(.verticalPage)`): Adesso (`NowPage`, fasi di
  `TimetableActivityPlan` come l'attività in diretta), Orario (giorno per giorno, dettaglio con le verifiche), Compiti
  (`AgendaPage`), Voti, Altro (account, note, assenze, calendario, impostazioni). Icone: catalogo
  `BCWCompanion/Assets.xcassets/Material` (copie di quelle dell'app, più `iphone` e `watch`).
- Verificato (dicembre 2026, Xcode 27.0, simulatori iOS 27.2 e watchOS 27.0): compilano `BCWCompanion` e, con l'orologio
  incorporato in `BCW.app/Watch`, `BCW` e `BCW App Store`; autotest dell'orario e dei widget PASS. Le eccezioni `BC…60`–`62`
  funzionano come previsto (file inclusi per la cartella `BCW`, esclusi per `Shared`) e actool accetta `AppIcon.icon` per
  watchOS: niente `appiconset`. Guardate sull'Apple Watch Series 12 da 46 mm, con la demo, tutte le pagine (accesso, Adesso
  prima delle lezioni e con la lezione in corso, Orario e dettaglio con le verifiche, Compiti, Voti e una materia, Altro,
  Account, Note, Assenze, Calendario, Impostazioni), sull'iPhone 17 Impostazioni › Companion. Un compito spuntato e una
  verifica segnata restano dopo il riavvio dell'app.
- Complicazioni verificate sullo stesso orologio, con la demo e la lezione in corso (`-BCWTimetableNow YES`): angoli e
  cerchi su Infograph (anche con la scritta curva nel cerchio in alto), rettangolo su Modular, in linea nella curva in
  basso di Utility (la data di Modular accetta solo quella di sistema). Le quattro complicazioni si leggono in tutti e
  quattro i formati; "Prossima verifica" vista sia vuota sia con una verifica aggiunta a mano a `snapshot.json` del
  simulatore, perché in quei giorni la demo non ne aveva. Anche con un quadrante a colore unico (Modular, "Abyss Blue").
- Al tocco ogni complicazione apre la sua pagina (`CompanionWidgetView(link:)`, `onOpenURL` in `WatchRootView`): lezione →
  Adesso, verifica → Compiti, media → Voti; anno scolastico e stati senza dati aprono solo l'app. Con l'app chiusa la
  `TabView` appena comparsa riscrive la sua pagina iniziale 10 ms dopo il collegamento: `WatchRootView.show` la rimette.
  Su Infograph l'area della complicazione in alto, con la scritta curva, copre il quadrante: fuori dal centro degli altri
  cerchi il tocco va a lei.
- Testo curvo degli angoli (`widgetCurvesContent()`) solo con il carattere di sistema (`Font.companionCorner`): con Google
  Sans Flex l'archivio delle 19 voci di "Lezione in corso" pesava 27,6 MB, watchOS lo rifiutava ("too large timeline
  archive" nel registro di `chronod`) e nell'angolo restava il segnaposto; con quello di sistema 0,2 MB. I cerchi e i
  rettangoli, senza testo curvo, tengono Google Sans Flex. I cerchi hanno un `widgetLabel`: senza, dove il quadrante
  mostra la scritta curva non c'era nulla. Il giorno della verifica ha il numero ("Mar 22"): l'agenda copre 14 giorni.
- watchOS riempie i pulsanti della `.bottomBar` con la tinta: con `primary` le frecce dell'Orario non si vedevano. Ora
  tinta `secondaryContainer` e contenuto `onSecondaryContainer` (`DayArrow`). Le date dell'orologio si scrivono nel fuso di
  `BCWShared.calendar` (`WatchDates`), non in quello del dispositivo.
- Due file con lo stesso nome in cartelle diverse dello stesso target non compilano ("Filename … used twice"): per questo
  `Shared/TimetableTones.swift` e non `TimetableTint.swift`. La cartella `.build` (`-derivedDataPath .build/dd`) non è ignorata
  da git: attenzione a `git add -A`.
- Prove: `simctl launch <udid> com.bcw-classeviva.app.watchkitapp -demoMode YES -BCWTimetableDemo YES` (solo DEBUG,
  `BCW/Features/Timetable/DebugTimetable.swift`, comune all'app per iPhone) crea l'orario della demo, che altrimenti
  sull'orologio è vuoto. `-BCWTimetableNow YES` (demo) sposta gli eventi di oggi perché la prima lezione sia cominciata da
  20 minuti (lo spostamento resta salvato nell'orario della demo). Nel fine settimana serve anche `-BCWTimetableToday YES`.
  Per tornare a una giornata senza lezioni disinstallare l'app dal simulatore. `simctl openurl` su watchOS non funziona
  (errore 115): i collegamenti si provano toccando le complicazioni.
- Schermo da 40 mm (Apple Watch SE 3, watchOS 27.0, con la demo): guardate tutte le pagine e corretto ciò che non ci stava.
  Le differenze dipendono da `WatchScreen.isSmall` (schermo più basso di 210 punti; Adesso è descritta sotto): nell'Orario il giorno è un pulsante in alto a sinistra, accanto all'ora (vedi "Terza serie di richieste"), pulsanti con il testo a 14, niente freccia
  nella card dell'account. Su tutti gli schermi: `WordText` sceglie la misura più grande che non spezza una parola
  ("Matematic/a", "Impostazio/ni"), `PairText` mette due dati su una riga con " · " o su due righe, senza un " ·" appeso in
  fondo; nomi lunghi delle materie fino a 3 righe; `WatchFilledButtonStyle` ha un margine ai lati e sbiadisce se
  disabilitato ("Accedi" sembrava attivo); titoli brevi nella barra delle scelte (`WatchChoiceRow.shortTitle`).
  Complicazioni viste sul 40 mm: rettangolo e cerchi su Modular, i quattro angoli su Infograph, in linea su Utility.
  Sull'arco di un angolo entrano circa 12 caratteri: "Nessuna verifica" veniva tagliata, ora "0 verifiche" (e "0 lezioni",
  non vista). Un testo lungo (materia della prossima verifica) lì può ancora essere tagliato da watchOS.
  Sul 46 mm ricontrollate le pagine toccate dalle correzioni (non le pagine delle scelte né i quadranti): non peggiorate.
- Le materie sull'orologio si scrivono come arrivano dai modelli (già `sentenceCased`), come sull'iPhone; `nameCased` solo
  per le persone (prima "Lingua E Cultura Inglese").

### Seconda serie di richieste (dicembre 2026)
- Adesso (`NowPage`): mostra solo l'evento in corso (`WatchTimetable.currentEvent`: una lezione o un intervallo
  dell'orario); senza, anche in un'ora libera o prima delle lezioni, "Nessun evento". Tutto sta in una schermata, senza
  scorrere: "ANCORA" al posto di "FINISCE TRA", niente "x di y", niente titolo durante un evento (la pagina usa anche lo
  spazio della barra: `.ignoresSafeArea(edges: .vertical)` con margini propri, perché con `.verticalPage` l'area sicura
  in alto resta alta anche senza titolo). `ViewThatFits` sceglie tra `Detail.full`, `.noTeacher`, `.compact` (nome a 15
  punti senza forma, fino a 3 righe) e `.tight` (2 righe, il nome si stringe: "Lingua e cultura straniera (inglese)" sui
  40 mm finiva con i puntini) e tra le misure dell'anello (128–76); numeri ed etichetta sono in proporzione all'anello
  (`RemainingTimeRing`), così non lo toccano mai.
- Orario (`TimetablePage`): solo lezioni; al posto di un intervallo, o di più di 5 minuti liberi, la lista si divide con
  7 punti di stacco, come nel widget dell'iPhone.
- Voti: la media di una materia è un numero grande nel colore del tono con una barra sotto (`WatchAverage`,
  `WatchProgressBar`), i singoli voti restano nella forma di biscotto (`GradeBadge`). Scelta lasciata dall'utente.
- Account BCW in Altro e Account: si scriveva `"\(cloud.user)"`, cioè l'intera struct `BCWUser`; ora `username`
  (`AppModel.shownCloudUser`). Provato con `-BCWFakeCloudUser nome`, non con un account BCW vero.
- Testi e angoli: ogni testo in una card sta a `WatchMetrics.inset` (12) dal bordo, anche etichette dei gruppi e note
  (`WatchEyebrow`, `WatchFootnote`); i testi centrati fuori dalle card hanno lo stesso margine. Nei Compiti la casella e
  le forme occupano la stessa larghezza, quindi i testi sono allineati. Un pulsante spento ha contenitore e testo nel
  colore del testo, come in Material 3 (sbiadito nel primario "Accedi" non si leggeva). Guardate tutte le pagine, i
  dettagli, i moduli di accesso e BCW+ bloccata su 40 e 46 mm con la demo.
- Menu di debug (solo build GitHub, anche in Release; non compilato con `APPSTORE`, verificato cercando le sue stringhe nei
  binari): si mostra con 7 tocchi su "Versione" in Altro › Impostazioni o dall'iPhone; poi c'è Build GitHub › "Mostra il
  menu di debug" (vedi "Terza serie di richieste").
  `Features/Debug/WatchDebugView.swift` e `WatchDebugOverrides.swift` (`DebugOverrides` dell'orologio, stesso nome e
  proprietà di quello dell'iPhone, più `WatchDiagnostics`): evento finto in Adesso (`NowScene`), ora simulata (va avanti da
  sola), BCW+ (Build GitHub, App Store senza o con BCW+; dalla schermata bloccata si esce con "Togli la prova"), rete,
  dati e demo, complicazioni, notifiche, iPhone, diagnostica. Restano salvati solo BCW+, la lezione in corso nelle
  complicazioni e la voce del menu. "Togli tutte le prove" è sempre in cima, spento senza prove attive: comparendo solo
  quando serve spostava la voce appena toccata.
- iPhone, Impostazioni › Debug › BCW Companion (`CompanionDebugSection`, solo con `SettingsPane.showsCompanion`): stato di
  WatchConnectivity, prova del collegamento con il tempo di risposta, sincronizzazione subito, dialogo "Accedere su Apple
  Watch?"; le prove dell'orologio scelte dall'iPhone (`CompanionDebugState`), i suoi comandi, la notifica di prova e la
  sua diagnostica. Messaggi e tipi comuni in `Store/CompanionDebug.swift`, in `CompanionLink` i metodi `debug…`
  (`CompanionPayload.debug`).
- Verificato toccando l'orologio da 46 mm: interruttore e voce Debug, evento finto, ora simulata, BCW+ bloccata e acquisto
  finto, "Togli tutte le prove", notifica di prova ricevuta, prova del collegamento senza risposta.
- Sezione dell'iPhone guardata sull'iPhone 17 simulato (impostazioni senza orologio: voci spente, il dialogo
  "Accedere su Apple Watch?" si apre). I pulsanti spenti sbiadiscono da sé (`ListRowButtonStyle`): l'opacità va sulle
  singole righe, non sul gruppo, altrimenti il testo spariva quasi.
- Collegamento provato con iPhone 17 e Apple Watch SE 3 simulati e abbinati (`simctl pair`, poi il primo avvio dura una
  decina di minuti; subito dopo l'iPhone può dire "Non raggiungibile" finché non si riaprono le due app): "Raggiungibile",
  ultimo contatto, risposta in 4,8 s con il Mac molto carico, interruttore del menu di debug salvato sull'orologio, evento
  finto in Adesso comparso in 2 s, "Togli tutte le prove dell'orologio", diagnostica dell'orologio. Non provati
  dall'iPhone: notifica di prova, ora simulata, build e rete (sull'orologio sì, tranne la rete).
- Prove (solo DEBUG): `-BCWPage timetable|agenda|grades|more`, `-BCWOpenPage account|note|assenze|calendario|impostazioni|
  debug|accesso|classeviva|accountbcw|lezione|materia|voto|compito|nota`, `-BCWScroll 0.4` (parte della pagina già
  scorsa), `-BCWNowScene lesson|longName|long|ending|pause|empty`, `-BCWFakeCloudUser nome`.
- Da verificare: l'aggiornamento in background (`.appRefresh` senza identificatore è deprecato in
  watchOS 27), l'acquisto di BCW+ sull'orologio, l'accesso con l'iPhone e la sincronizzazione su dispositivi veri.

### Terza serie di richieste (dicembre 2026)
- Orario: toccando il nome del giorno si apre `WatchDayPicker` (in un foglio, `Features/Timetable/WatchDayPicker.swift`):
  i mesi dell'anno scolastico (`CVDate.schoolYear`) uno sotto l'altro, da scorrere con la corona, aperto sul mese del giorno
  mostrato (`scrollTo` in una `task` dopo una breve attesa: in `onAppear` restava su settembre; `VStack`, non pigro, così
  il mese c'è già). Giorno scelto pieno nel primario, oggi con il contorno, domeniche e vacanze (`calendarStatus`) in
  grigio, un punto sotto i giorni con una verifica; "Oggi" in basso se il giorno mostrato non è oggi. Sul 46 mm il nome
  grande nel contenuto è il pulsante (con l'icona del calendario); sul 40 mm la barra non ha titolo (che non si tocca) e
  il nome è un pulsante `.topBarLeading` accanto all'ora, abbreviato (`WatchDates.shortDayTitle`: "Oggi", "Domani",
  "Mer 23"; "Mercoledì 23" non ci stava): la prima lezione si vede tutta sopra le frecce. Provato su 40 e 46 mm.
- Voti: le medie delle materie stanno in una pagina a parte ("Materie", `SubjectAveragesView`), aperta dalla voce "Medie
  delle materie" sotto la media generale (`SubjectsLink`: quante materie e quante insufficienze; sul 40 mm senza la forma,
  accanto il titolo andava su tre righe e veniva troncato). Lo stesso nella pagina di un periodo, con le medie del periodo.
  Nella pagina principale restano media generale, periodi e voti recenti. Provato su 40 e 46 mm.
- Impostazioni: la sezione Build GitHub (interruttore "Mostra il menu di debug" e voce Debug) c'è solo con il menu di debug
  attivo, anche nella build GitHub; si attiva con 7 tocchi su "Versione" a meno di 1,5 s l'uno dall'altro (dal quarto la
  riga dice "Ancora N tocchi per il menu di debug") o dall'iPhone. Spegnendo l'interruttore sparisce tutta la sezione.
  L'iPhone resta com'era: lì l'interruttore sta in Impostazioni › Generale della build GitHub. Provato sul 40 mm: sezione nascosta, suggerimento al quarto tocco, sezione al settimo,
  sparita spegnendo l'interruttore.

### Impostazioni › Companion e accesso con l'iPhone (dicembre 2026)
Richiesta dell'utente, con due schizzi: in cima alla pagina una card con l'orologio disegnato a sinistra e il riassunto a
destra, il resto con una gerarchia e non in un elenco; nel dialogo dell'accesso l'account che passa dall'iPhone
all'orologio. Tutto su iPhone (precisazione dell'utente): la grafica di BCW Companion sull'orologio non cambia, l'attesa
di "Accedi con l'iPhone" resta quella di prima.
- Disegni (`Design/DeviceArt.swift`): `WatchArt` (anche `ghost`, la sagoma tratteggiata), `PhoneArt`, `DeviceBadge`. Gli
  schermi sono scuri anche con il tema chiaro, quindi i loro colori sono sempre i ruoli scuri (`DeviceArt.role`,
  `DeviceTone`); solo `muted`, sulla sagoma, segue il tema in uso.
- `CompanionStatus` (stato, segno sullo schermo, titolo, testo): segno di spunta = collegata o sincronizzata; "?" = mai
  aperta o senza notizie da 14 giorni; persona = manca l'accesso; X = non installata o collegamento assente; sagoma con "+" =
  nessun Apple Watch; lucchetto = build dell'App Store senza BCW+. Le notizie vengono dall'orologio (`CompanionWatchInfo`:
  account in uso, versione, ultimo aggiornamento, niente credenziali), l'ultima resta salvata; cambiando orologio si azzera.
- Pagina (`CompanionSettingsView.swift`): `CompanionHero` con "Invia account" e "Sincronizza" (`syncNow`, chiede lo stato con
  la richiesta "status": un contesto uguale a prima non partirebbe), "Uguali all'iPhone" o "Separate" (`PreviewChoice`
  dell'introduzione; separate apre aspetto, voti e orario, e l'orologio in cima prende il suo colore), notifiche in riquadri
  attaccati (`UnevenRoundedRectangle.connectedTile`, lo stesso delle funzioni intelligenti), dettagli in fondo. Senza BCW
  Companion sull'orologio: come averla e che cosa fa.
- Dialogo (`CompanionAccountsPopup`, con `m3Popup(isPresented:step:)`, un `m3Dialog` con un contenuto suo che resta aperto;
  `step` fa ridimensionare insieme pannello e contenuto): si apre quando l'orologio chiede gli account (`accountPrompt ==
  .requested`) o da "Invia account" (`.offered`), mai sopra avvio, introduzione o blocco; con BCW in secondo piano una
  notifica. Dopo "Invia" dice com'è andata (`accountTransfer`): `delivered` quando l'orologio risponde `adopted`, `queued`
  se non è raggiungibile o non risponde entro 10 s (arrivano all'apertura di BCW Companion).
- `AccountTransferArt` (solo nel dialogo): una copia dell'account vola lungo un arco cambiando forma, le iniziali restano
  sull'iPhone; i momenti li scandisce una `task`, niente `TimelineView`. Con il movimento ridotto è un disegno fermo.
- Prove: Impostazioni › Debug › BCW Companion › "Stato in Impostazioni › Companion", o `-BCWCompanionState
  connected|synced|quiet|neverOpened|needsAccount|notInstalled|unpaired|locked|failed|loading` (solo DEBUG): stato e account
  finti, e "Invia" fa solo l'animazione. `-BCWScript "3:companion=request;6:companion=send"` (anche `offer`, `close` o uno
  stato).
- Verificato con iPhone 17 e Apple Watch Ultra 4 simulati e abbinati (iOS e watchOS 27.0) e un account finto, con
  l'orologio senza rete: richiesta dall'orologio, dialogo, "Invia", accesso sull'orologio, "Accesso riuscito" e card aggiornata;
  colore separato scelto dall'iPhone e cambiato subito sull'orologio. Pagina e dialogo in chiaro e scuro, con e senza
  Liquid Glass, in verticale e in orizzontale.
  Non provati: dispositivi veri, l'account BCW, un orologio non raggiungibile davvero (solo simulato).

## Funzioni intelligenti (5.0)
Richiesta dell'utente (dicembre 2026): portare su iOS tutte le funzioni intelligenti di BCW per Android. Nate sul ramo `v4.2-ai`, ora in `v5.0`. La
sezione 3.7 di `AGENTS.md` di BCW-android spiega principi, prove dei modelli e come è fatto Gemma alleggerito: valgono anche
qui, e regole, domande ai modelli e chiavi sincronizzate vanno tenute uguali. Qui c'è solo ciò che è diverso o serve a
lavorare su iOS.
- Principi da non perdere: le regole fanno tutto e sono di serie, un modello aggiunge soltanto e non scrive mai voti o date;
  il registro non cambia (icona `SmartMark` accanto al titolo, il tocco spiega) e le correzioni dell'utente vincono; un
  evento è una verifica solo se è scritto chiaramente; niente docente al posto della materia; una comunicazione non si apre
  mai da sola; niente link inventati; al servizio online mai voti, file interi o credenziali.
- Tutto è in BCW+ (scelta dell'utente), anche le sole regole: il controllo sta in `Preferences.uses(_:)` e
  `SmartAssistant.effective`, non nelle schermate. Gratis restano rinominare a mano una materia e la card delle assenze.
- Modelli (scelte dell'utente): "Sull'iPhone" è Apple Intelligence dove c'è, altrimenti Gemma 4 (960 MB, gli stessi pesi di
  Android), anche sugli iPhone senza Apple Intelligence; con tutti e due si sceglie. Niente Private Cloud Compute. Terza
  strada: un servizio compatibile con le API di OpenAI con la propria chiave (solo https, chiave solo nel Portachiavi,
  consenso con l'elenco di ciò che esce; se si manda altro va aumentata `SmartAssistant.sentVersion`).
- Codice: `BCW/Smart` = regole senza interfaccia (`nonisolated`): `EventReader`, `SmartAgenda`, `DaySummary`,
  `NoticeReader`, `SmartQuery`/`SearchIndex`, `StudyPlanner`, `AverageForecast`, `SubjectNames`, `EffectiveSubjects`…;
  `BCW/Smart/Engine` = motori (`SmartAssistant` li fa lavorare sui dati, `AppleModel`, `GemmaModel`, `CloudModel`),
  domande (`SmartTask` in `SmartTuning.swift`, `SmartPrompts`) e orario col modello (`TimetableEvidence`);
  `AppModelSmart.swift` = i collegamenti con `AppModel`; schermate in `Features/Smart`, `SmartSettingsView`,
  `EngineSettingsView`, `OnboardingSmartPages`, `DebugModelView`.
- `registerAgenda`, `registerGrades`… sono ciò che dice il registro; `agenda`, `grades`, `subjects`, `lessonsByDay` ciò che
  si vede, ricavato con `Derived` (si ricalcola solo quando cambia ciò da cui dipende e avvisa solo se il risultato è
  diverso). Per sapere se i dati ci sono si guarda il registro.
- `PageRoute`: "Cosa studiare", la previsione e la comunicazione di un promemoria si aprono da righe e menu di più schede;
  la riga chiede a `pageRouter` (nell'ambiente), la pila le mette sopra la pagina in vista. Dove il router non c'è (anteprime
  dell'introduzione) il collegamento non compare.
- Stati di un modello: `ModelInstall` (da scaricare, in arrivo, spento, pronto), uno per Impostazioni e introduzione.
  Righe spente ma leggibili senza BCW+: `.locked(_:)` (`Lists.swift`: disabilita, opacità 0,5 e `isDimmed`, così pulsanti e
  interruttori non sbiadiscono due volte).
- `fingerprint` (`SmartEngine.swift`) non va cambiata: Android e web usano la stessa impronta per le risposte dei modelli
  sincronizzate con l'account BCW (chiave `smartReadings` delle impostazioni, formato in `AGENTS.md` di BCW-android, 3.4).
- Risposte dei modelli sull'account BCW (`SmartReadings`, prove in `SmartReadingsTests`): solo lettere e id (tipo di un avviso,
  voti su argomenti vicini, frasi di una comunicazione), mai i testi; le frasi del riassunto restano dove sono nate. Valgono
  dove il modello non c'è o non ha ancora risposto (`SmartAssistant.shared`), finché l'impronta del testo è la stessa. Si
  uniscono una per una (`SmartReadings.merge` in `CloudSync.resolved`); una già condivisa non si cambia, altrimenti due
  dispositivi con modelli diversi si correggerebbero per sempre. Voce "Funzioni intelligenti" di Da sincronizzare
  (`SyncCategory.smart`); all'orologio non vanno (`companionNeverShared`). Uscendo dall'account BCW si svuotano.
- Risparmio energetico (`SmartAssistant.isPaused`): i modelli del dispositivo non lavorano e la domanda in corso si ferma
  (`EngineError.paused`, non è un errore da mostrare); restano le regole, ciò che è già stato letto e il servizio online. Nel
  codice `engine` è il motore scelto anche in pausa (`hasAnswers`), `generator` quello a cui si può chiedere (`canWrite`).
  Prova: `-BCWLowPower YES` (solo DEBUG).
- Impostazioni › Funzioni intelligenti (`SmartSettingsSection`, come Android 5.0): in alto la card di chi legge il registro, che
  apre la pagina "Modello" (`SmartModelView`: Solo regole, Sull'iPhone, Servizio online), poi le funzioni con un esempio
  (`FeatureTile`, testi in `SmartPreviews.swift`, gli stessi dell'introduzione) e le correzioni; senza BCW+ l'invito.
- Download di Gemma (`DeviceModelStatus`): con la dimensione sconosciuta, in attesa del Wi-Fi o durante il controllo la barra è
  un'onda che scorre (`WavyProgress(value: nil)`, Core Animation). Eliminandolo il file sparisce subito e la cache quando il
  motore si è fermato (`GemmaModel.delete`).
- Sospendi, Riprendi e Ferma (come su Android): sospeso, ciò che è arrivato resta (`GemmaFiles` tiene i dati per riprendere, la
  barra è dritta e ferma); "Ferma" lo cancella, chiedendo conferma se c'è più di 1 MB. Il limite "solo Wi-Fi" sta nella
  sessione e non nella richiesta, che resta scritta nei dati per riprendere: per questo le sessioni in background sono due.
- Il download fuori da BCW (`GemmaActivity`, viste in `Shared/LiveActivity/ModelActivity*.swift`): un'attività in diretta con
  Sospendi e Ferma (`LiveActivityIntent`, eseguiti nel processo di BCW). Riprendi e Riprova aprono BCW
  (`bcw://modello?azione=riprendi`): un download chiesto in secondo piano iOS lo rimanda a quando gli conviene. iOS scarica con
  BCW sospesa e non la risveglia a ogni passo: gli aggiornamenti veri arrivano finché BCW gira, poi la barra va avanti con
  l'ultima velocità misurata (fino al 97%) finché iOS non riapre BCW a download finito. Uscendo, BCW resta sveglia ancora 20
  secondi per misurarla (`keepMeasuring`): alla partenza è molto più bassa. I byte arrivati con BCW sospesa si sanno solo
  fermando il download (`countOfBytesReceived` dopo `cancelByProducingResumeData`). Tolta dall'utente non torna; senza
  l'attività la fine arriva con una notifica, se il permesso c'è già. Con BCW aperta si chiude da sé.
  Provato sul simulatore (iPhone 17, iOS 27.2) con il download vero: sospeso e ripreso da BCW e dall'attività, anche con BCW
  chiusa e passando dal solo Wi-Fi a qualsiasi rete (riparte da dov'era), fermato, finito in secondo piano. Non provati su un
  iPhone vero né con i dati cellulari.
- LiteRT-LM (il motore di Gemma) è un pacchetto locale, `Packages/LiteRTLM`: i 17 file Swift della 0.21.0 non modificati e il
  framework già compilato (100 MB). Il pacchetto originale faceva scaricare a Xcode 2,7 GB e voleva Git LFS; come aggiornarlo
  è scritto nel suo `Package.swift`. Usa il processore e non la GPU (meno della metà della memoria). Il file del modello lo
  scarica iOS (`GemmaDownload`, sessione in background) in Application Support, fuori dai backup.
- Prove delle regole: `CoreTests` (`swift test` in quella cartella, anche su Linux e senza Xcode; non fa parte del progetto).
  I sorgenti sono collegamenti ai file dell'app: un file nuovo da provare va collegato in `Sources/BCWCore`. Solo nomi
  inventati.
- Prove dei modelli veri: `-BCWModelProbe apple|gemma` (solo DEBUG, `ModelProbe`) fa le 19 domande di
  `CoreTests/Resources/prove-modello.json`, copiato nei Documenti dell'app (o con `-BCWModelProbeFile percorso`), e scrive
  `BCW-PROBE` con risposte, attese, tempi e memoria; Gemma prima si scarica. Dal menu di debug (Modello) si provano le
  domande una per una.
- Modello di Apple (simulatore dell'iPhone 17, con Apple Intelligence del Mac): avvisi 42 giusti su 47, date delle
  comunicazioni 10 su 10, orario 16 ore su 21, nomi delle materie 5 su 9; deboli gli argomenti vicini e le parole per la
  ricerca (per "rivoluzione industriale" anche nomi che non c'entrano). Tempi su un iPhone vero non provati.
- Gemma sull'iPhone 15 (dicembre 2026, build di prova con `v4.2-spid-cie` unito in locale): avvisi 44 su 47, date 9 su 10,
  orario 18 ore su 21, nomi delle materie 6 su 9 (TPS diventa "Informatica"); gli argomenti vicini sono la prova più
  debole (1, 2, 4 invece di 2, 4 e 1, 3, 4 invece di 2, 3, come Apple Intelligence), le parole per la ricerca sono quasi
  tutte utili. Risposte identiche rifacendo la prova. Download in Wi-Fi meno di
  un minuto con il controllo del file, prima domanda 3,3–4,8 s, le altre 1,7–5,2 s, memoria al massimo 202 MB (letta alla
  fine di ogni risposta; i pesi, letti dal file, non contano).
- In `AppModel.loadGrades`/`loadGradeList` si assegnano `registerSubjects` e `registerGrades` (`subjects` e `grades` sono
  ricavati), con `section:` e `failures` dell'avviso delle sezioni.
- Prove delle schermate (solo DEBUG): `-BCWAppleModel unsupported|turnedOff|preparing|ready` e `-BCWGemma
  missing|waiting|downloading|paused|checking|ready|failed` fingono lo stato dei modelli; con `-BCWGemmaActivity YES` lo stato
  finto di Gemma va anche nell'attività in diretta.

## Altre novità di Android (5.0)
Richiesta dell'utente (26 dicembre 2026): portare su iOS tutte le novità di BCW per Android (4.1.1, 4.1.2, 5.0) che
mancavano. Ora in `v5.0`. Le funzioni intelligenti stanno nella sezione qui sopra.
- Attività in diretta › Avanzamento (`Preferences.liveActivityProgress`, `LiveActivityProgress`, solo su questo dispositivo): di
  serie la fase in corso, altrimenti tutta la giornata. La giornata (`TimetableActivityDay` nello stato: solo durate e colori,
  al massimo 15 tratti; lo stato resta sotto i 4 KB, provato nell'autotest dei widget) è una fila di
  `ProgressView(timerInterval:)`, una per lezione o pausa (`ActivityDayBar`): iOS riempie da sé ogni tratto, mentre una
  maschera sopra una barra sola resta ferma. L'anello dell'isola segue sempre la fase in corso. Il punto rosso delle verifiche
  di Android non c'è: la verifica ha già il suo chip.
- Documenti OpenDocument (`Models/OpenDocument.swift`, prove in `OpenDocumentTests`): Quick Look non li apre. Il contenuto (testo,
  elenchi, tabelle, immagini, fogli, diapositive) diventa una pagina HTML senza JavaScript né rete, nei colori del tema, con
  "Apri con…" per l'originale. Per aprire un file scaricato si usa `filePreview(_:)` (`Components/FilePreview.swift`), non
  `quickLookPreview`. Prova: `-BCWOpenFile <percorso>` (solo DEBUG).
- Arrivate con le modifiche di Android del 28–30 dicembre 2026 (richiesta dell'utente): il download di Gemma fuori da BCW con
  Sospendi, Riprendi e Ferma ("Funzioni intelligenti"), più cerchi dei colori insieme ("Introduzione") e, nella card "Adesso",
  l'ora della lezione dopo sempre intera (si accorcia la materia).
- Token di Classeviva scaduto con più richieste in corso (`ClassevivaClient.raw`): si rientra una volta sola, le altre usano il
  token nuovo.
- Non portato perché riguarda solo Android: Gemini Nano e AICore, build e acquisti del Play Store, firma, aggiornamenti
  dell'app da GitHub, revisione dei widget, gesto indietro predittivo, lettura dei PDF (su iOS c'è PDFKit). Restano fuori dalla
  5.0, per scelta dell'utente, BCW Companion per Wear OS e gli altri registri.
- Verificato sul simulatore (iPhone 17, iOS 27.2, con la demo): con la barra di tutta la giornata e l'app chiusa, finita una
  lezione si riempie il tratto dopo, anche dove iOS non ridisegna più e testo e tempo restano alla fase finita ("0:00").
  `QLPreviewController.canPreview` è falso per odt e ods. Nell'anteprima OpenDocument il margine in fondo sta in `DocumentPage`
  (`contentInset`): quello del `safeAreaInset` di "Apri con…" alla `WKWebView` non arriva.
- `SubjectDetailView` legge voti e materie dal modello: passati da chi la apre restavano quelli di allora
  (`navigationDestination` non li aggiorna) e, rinominando la materia da lì, titolo e righe tenevano il nome di prima.
- Guardate anche sull'iPad Pro 13" in verticale (iOS 27.2, chiaro) Funzioni intelligenti e Modello, con e senza Liquid Glass,
  e i passaggi 6 e 7 dell'introduzione larga. Con `-BCWGemma ready` il file del modello non c'è: dopo la prima domanda la
  card dice "Gemma non parte su questo dispositivo", ed è normale.
