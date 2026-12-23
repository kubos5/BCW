import Foundation

/// Le domande che BCW fa a un modello. Il testo è quello di BCW per Android, provato con Gemma 4 e Gemini Nano: se lo
/// cambi, riprovalo e cambia anche `cacheName`, così le risposte alla domanda di prima non valgono più. Tra graffe, il
/// posto dei dati.
nonisolated enum SmartTask: String, CaseIterable, Identifiable {
    case events, phrases, timetable, subjects, notices, similar, search

    var id: String { rawValue }

    var title: String {
        switch self {
        case .events: "Avvisi dell'agenda"
        case .phrases: "Frasi del riassunto"
        case .timetable: "Orario dalle lezioni"
        case .subjects: "Nomi delle materie"
        case .notices: "Date delle comunicazioni"
        case .similar: "Argomenti vicini"
        case .search: "Ricerca per significato"
        }
    }

    var detail: String {
        switch self {
        case .events: "Verifica, compito o altro, per quelli che le regole lasciano in dubbio"
        case .phrases: "Come si raccontano gli eventi che le regole non conoscono"
        case .timetable: "Quale materia c'è a ogni ora, un giorno per domanda"
        case .subjects: "Il nome breve di quelle che le regole non sanno accorciare"
        case .notices: "Che cosa succede nei giorni nominati da una circolare"
        case .similar: "Quali prove già fatte servono a ripassare per la prossima"
        case .search: "Le parole vicine a quelle cercate"
        }
    }

    /// Dove si salvano le risposte.
    var cacheName: String {
        switch self {
        case .events: "events.3"
        case .phrases: "phrases.2"
        case .timetable: "timetable"
        case .subjects: "subjects.2"
        case .notices: "notices.2"
        case .similar: "similar.2"
        case .search: "search"
        }
    }

    var maximumTokens: Int {
        switch self {
        case .events, .phrases: 400
        case .timetable, .search: 120
        case .subjects: 250
        case .notices: 200
        case .similar: 60
        }
    }

    var prompt: String {
        switch self {
        case .events: """
            Leggi gli avvisi di un registro scolastico italiano. Per ognuno scegli che cosa succede quel giorno e scrivi una lettera:
            V = quel giorno gli studenti vengono valutati: verifica, compito in classe, interrogazione (anche "volontari" o "sentirò chi manca"), prova scritta o orale, recupero, simulazione;
            C = per quel giorno c'è un lavoro da fare a casa: esercizi, pagine da leggere o studiare, video da guardare, file o schede da completare, relazioni da finire, anche se serve a preparare una verifica;
            E = tutto il resto: uscite, incontri, riunioni, verifiche già fatte che vengono corrette o riconsegnate, prove rinviate, moduli da riportare, cose da portare.
            Rispondi solo con una riga per avviso, numero e lettera, per esempio "1 V". Non spiegare.

            {avvisi}
            """
        case .phrases: """
            Questi sono avvisi del registro di una scuola italiana. Riscrivi ognuno come una cosa che succede, con l'articolo davanti, con le maiuscole solo per nomi propri e sigle, al massimo 8 parole.
            Usa solo le parole dell'avviso, senza aggiungere niente. Scrivi 0 se non si capisce che cosa succede.
            Esempi: "INCONTRO ESPERTO DROGHE" diventa "un incontro con un esperto sulle droghe"; "Foto annuario palestra" diventa "le foto per l'annuario in palestra".
            Rispondi con una riga per avviso, numero e testo. Non spiegare.

            {avvisi}
            """
        case .timetable: """
            Queste sono le materie che una classe italiana ha avuto di {giorno}. Ogni lettera è una materia:
            {materie}

            Quante volte c'è stata ogni materia, ora per ora:
            {ore}

            Scrivi l'orario di {giorno} che vale adesso: per ogni ora la materia più frequente, o quella nuova se nelle ultime 3 settimane c'è sempre lei. \
            Una materia che c'è una volta sola è una supplenza e non conta. \
            Se la più frequente è un'attività che si fa nelle ore di altre materie (educazione civica, orientamento, sostegno, assemblee, progetti), scrivi la seconda più frequente.
            Rispondi con una riga per ora: numero, spazio e lettera ("A+B" se sono due insieme, "-" se di solito non c'è lezione), per esempio "1 A". Non spiegare.
            """
        case .subjects: """
            Queste sono le materie di una scuola superiore italiana, con i nomi lunghi del registro. Scrivi per ognuna il nome breve che userebbe uno studente: una o due parole, o la sigla se tutti la chiamano così.
            Esempi: "Lingua e letteratura italiana" diventa "Italiano", "Disegno e storia dell'arte" diventa "Arte", "Lingua e cultura straniera (Francese)" diventa "Francese".
            Rispondi con una riga per materia: il numero e solo il nome breve, senza ripetere quello lungo. Per esempio "1 Italiano".

            {materie}
            """
        case .notices: """
            Queste frasi vengono dalla circolare di una scuola italiana intitolata "{titolo}". Ognuna contiene una data. Scrivi per ognuna che cosa bisogna fare o che cosa succede quel giorno, con una lettera:
            P = scadenza per pagare;
            C = scadenza per consegnare o firmare qualcosa;
            I = scadenza per iscriversi, aderire o rispondere;
            E = quel giorno c'è un evento: uno spettacolo, un'uscita, un ritrovo, una riunione, un cambio d'orario;
            N = la data è solo un riferimento a un altro documento o a qualcosa di già successo (una delibera, una circolare precedente).
            Rispondi solo con una riga per frase, numero e lettera, per esempio "1 E". Non spiegare.

            {frasi}
            """
        case .similar: """
            La prossima verifica di {materia} è su: {argomento}.
            Questi sono gli argomenti delle prove già fatte:
            {prove}
            Se uno studente è andato male in una di queste prove, quali argomenti deve ripassare per la prossima, perché ne sono la base o ne fanno parte? \
            Scegli al massimo i tre più vicini. Rispondi solo con i numeri separati da virgole, oppure 0 se nessuno.
            """
        case .search: """
            Uno studente cerca "{ricerca}" nel suo registro scolastico, dove i professori scrivono gli argomenti delle lezioni, le verifiche e i compiti.
            Scrivi 10 parole o nomi propri che un professore scriverebbe parlando proprio di questo: argomenti vicini, persone, luoghi, termini tecnici, sinonimi. Niente parole generiche come "lezione" o "analisi".
            Rispondi solo con le parole, in italiano, separate da virgole.
            """
        }
    }

    static let slot = TextRule("\\{[a-z]+\\}")

    /// I posti dei dati nella domanda di serie: senza, il modello non li vedrebbe.
    var slots: [String] { Self.slot.all(in: prompt).map(\.text).uniqued() }
}

/// Una cosa che il modello può vedere o no insieme ai testi.
nonisolated enum SmartDetail: String, CaseIterable, Identifiable {
    case eventSubject, eventTeacher, eventTime, timetableTeacher, timetableShared, noticeTitle, similarSubject

    var id: String { rawValue }

    var title: String {
        switch self {
        case .eventSubject: "Materia dell'avviso"
        case .eventTeacher: "Docente dell'avviso"
        case .eventTime: "Giorno e ora dell'avviso"
        case .timetableTeacher: "Docenti, come numeri"
        case .timetableShared: "Attività che non sono la materia dell'ora"
        case .noticeTitle: "Titolo della comunicazione"
        case .similarSubject: "Materia della prova"
        }
    }

    var task: SmartTask {
        switch self {
        case .eventSubject, .eventTeacher, .eventTime: .events
        case .timetableTeacher, .timetableShared: .timetable
        case .noticeTitle: .notices
        case .similarSubject: .similar
        }
    }

    var isDefault: Bool { task != .events }
    /// Solo con un modello sul dispositivo: il consenso per il servizio online non ne parla.
    var isLocal: Bool { task == .events }
}

/// Un numero che cambia le risposte: quanto si chiede e quanto si manda.
nonisolated enum SmartValue: String, CaseIterable, Identifiable {
    /// In decimi. A zero, e con una scelta sola, la stessa domanda ha sempre la stessa risposta.
    case temperature
    case topK
    /// In decimi.
    case topP
    /// Domanda e risposta insieme. Le domande di BCW stanno in circa 2.000.
    case contextSize
    /// Gemma occupa molta memoria: dopo questi secondi senza domande si libera.
    case idle
    case batch, textLength, pastDays, maximumEvents, phraseDays, maximumPhrases, testDays, maximumTests, maximumTopics

    var id: String { rawValue }

    private var info: (title: String, value: Int, range: ClosedRange<Int>, step: Int, tasks: [SmartTask]) {
        switch self {
        case .temperature: ("Temperatura", 0, 0...20, 1, [])
        case .topK: ("Top-K", 1, 1...64, 1, [])
        case .topP: ("Top-P", 10, 1...10, 1, [])
        case .contextSize: ("Contesto di Gemma", 3072, 1024...8192, 512, [])
        case .idle: ("Gemma resta in memoria", 60, 10...600, 10, [])
        case .batch: ("Testi per domanda", 12, 1...30, 1, [.events, .phrases])
        case .textLength: ("Lettere per testo", 300, 50...1000, 50, [.events, .phrases, .notices, .similar])
        case .pastDays: ("Giorni passati", 14, 0...60, 1, [.events])
        case .maximumEvents: ("Avvisi al massimo", 40, 5...200, 5, [.events])
        case .phraseDays: ("Giorni futuri", 14, 1...60, 1, [.phrases])
        case .maximumPhrases: ("Eventi al massimo", 24, 4...100, 4, [.phrases])
        case .testDays: ("Giorni futuri", 21, 1...90, 1, [.similar])
        case .maximumTests: ("Verifiche al massimo", 6, 1...20, 1, [.similar])
        case .maximumTopics: ("Prove già fatte al massimo", 20, 2...60, 2, [.similar])
        }
    }

    var title: String { info.title }
    var defaultValue: Int { info.value }
    var range: ClosedRange<Int> { info.range }
    var step: Int { info.step }
    /// Vuoto = vale per il modello.
    var tasks: [SmartTask] { info.tasks }
    /// Con la stessa domanda il modello può rispondere in un altro modo.
    var changesAnswers: Bool { self == .temperature || self == .topK || self == .topP }
}

/// Come BCW interroga un modello. Qui dentro c'è solo ciò che è diverso dai valori di serie: lo cambia il menu di debug
/// della build GitHub (`SmartDebug`), in quella dell'App Store è sempre vuoto.
nonisolated struct SmartTuning: Equatable {
    var prompts: [SmartTask: String] = [:]
    var tokens: [SmartTask: Int] = [:]
    var values: [SmartValue: Int] = [:]
    var details: [SmartDetail: Bool] = [:]
    var off: Set<SmartTask> = []

    var isDefault: Bool { self == SmartTuning() }
    func prompt(_ task: SmartTask) -> String { prompts[task] ?? task.prompt }
    func maximumTokens(_ task: SmartTask) -> Int { tokens[task] ?? task.maximumTokens }
    subscript(value: SmartValue) -> Int { values[value] ?? value.defaultValue }
    func shows(_ detail: SmartDetail) -> Bool { details[detail] ?? detail.isDefault }

    /// Tiene a parte le risposte avute con un'altra domanda: tornando ai valori di serie quelle di prima valgono ancora.
    func mark(_ task: SmartTask) -> String {
        var changed = [prompts[task], tokens[task].map(String.init)].compactMap(\.self)
        changed += SmartValue.allCases.filter { $0.tasks.contains(task) || $0.changesAnswers }.compactMap { value in values[value].map { "\(value.rawValue)=\($0)" } }
        changed += SmartDetail.allCases.filter { $0.task == task }.compactMap { detail in details[detail].map { "\(detail.rawValue)=\($0)" } }
        return changed.isEmpty ? "" : "~" + fingerprint(changed.joined(separator: "\n"))
    }
}
