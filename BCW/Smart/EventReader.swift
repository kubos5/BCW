import Foundation

/// Cosa dice il testo di un evento sulle prove.
nonisolated enum TestFinding: Equatable {
    /// Non ne parla.
    case none
    /// È una verifica o un'interrogazione.
    case sure
    /// Potrebbe esserlo ("orale", "recupero", "con voto"): lo decide l'utente, o il modello.
    case unsure
    /// Ne parla, ma l'evento è altro: "correzione della verifica", "studiare per la verifica", "prova di evacuazione".
    case other
}

/// Uno spostamento o un annullamento letto nel testo.
nonisolated struct TextChange: Equatable {
    let cancelled: Bool
    /// Il giorno di prima, se è scritto.
    let from: LocalDay?
    /// Il giorno nuovo; `nil` se è annullata o se non si sa ancora.
    let to: LocalDay?
}

/// Tutto ciò che BCW ricava dal solo testo di un evento, senza guardare gli altri.
nonisolated struct TextReading {
    let finding: TestFinding
    /// Comincia come un compito ("Studiare…", "Esercizi…").
    let isHomework: Bool
    /// Dice quali pagine o esercizi ("Geometria pag. 155", "es. 37 p. 645"), senza essere il racconto di una lezione.
    let hasPages: Bool
    /// Tra questi, degli esercizi o qualcosa "per casa": è un compito anche se non si sa di che materia.
    let hasExercises: Bool
    /// Racconta solo ciò che si fa o si è fatto in classe.
    let isClassWork: Bool
    /// Riguarda moduli, quote o autorizzazioni.
    let isAdministrative: Bool
    /// La prova è la prima cosa di cui si parla (serve per i compiti: "Studiare… e verifica" resta un compito).
    let startsWithTest: Bool
    let change: TextChange?
    /// Un giorno scritto accanto alla prova, diverso da quello dell'evento.
    let announcedDay: LocalDay?
    let hours: LessonHours?
}

/// Legge il testo di un evento dell'agenda con regole scritte a mano, senza modelli: funziona su tutti i
/// dispositivi, senza rete, e dà sempre la stessa risposta. Quando non è sicuro lo dice (`unsure`).
nonisolated enum EventReader {
    private static let adjectives = "(?:scritt\\w+|oral\\w+|pratic\\w+|struttur\\w+|semi ?-?struttur\\w+|grafic\\w+|comun[ei]|parallel\\w+|espert\\w+|d'ascolto|di ascolto|di comprensione|di laboratorio|di recupero|di competenz\\w+|d'ingresso|di ingresso|in classe|a crocette|a risposta \\w+|valutat\\w+|sommativ\\w+|finale)"
    private static let subjects = "matematica|italiano|latino|greco|inglese|francese|tedesco|spagnolo|storia|filosofia|fisica|scienze|chimica|biologia|informatica|diritto|economia|arte|disegno|musica|geografia"
    private static let about = "(?:sul?|sull[ae']|su[ig]|sugli)"

    /// Verifiche, interrogazioni e compiti in classe, nei modi in cui li scrivono i docenti.
    private static let testNoun = TextRule([
        "\\b(?:",
        "verific(?:a|he)\\b",
        "|verif\\.?(?= )",
        "|compit[oi] in classe",
        "|compito (?:scritto )?(?:di |d'|in )(?!(?:realta|casa|gruppo|oggi|domani|ieri|vista|preparazion))",
        "|compito (?=(?:\(subjects)|\(about)(?! (?:libro|quaderno|foglio|classroom|drive|registro)\\b))\\b)|(?<=^ )compito (?=$)",
        "|(?:tema|versione|dettato|problema|relazione) in classe",
        "|(?<=^ )tema (?=$|(?:di |d')(?:\(subjects)|attualita)\\b|argomentativ|scritt|storico|\(about)\\b)(?!.*\\b(?:per casa|a casa|da (?:consegnare|fare|finire|svolgere|scrivere))\\b)",
        "|interrogazion[ei]|interroghe?r\\w+|interrogh?[oi]\\b|interrogat[ieoa]\\b|interroga\\b",
        "|test\\b|prov[ae] \(adjectives)|prov[ae] (?:di |d')(?=(?:\(subjects))\\b)|prov[ae] (?=\(about)\\b)",
        "|simulazion[ei] (?:della |delle |dell'|di |d'|del )?(?:(?:prima|seconda|terza|1|2|i|ii)[°ªa^]? )?(?:prov[ae]\\b|esame|maturita|colloquio|orale)",
        "|(?:written|oral|reading|listening|speaking|grammar|vocabulary|unit|progress|final|mid-?term|english|class) (?:test|exam|assessment)s?",
        "|schularbeit|klassenarbeit|klausur|examen (?:escrito|oral)|controle (?:ecrit|oral)",
        "|quiz (?:valutat\\w+|con voto)|(?:oral[ei]|scritt[oi]) (?:di |d')(?!recuper)",
        "|esame (?:scritto|orale|di recupero)|colloquio orale",
        ")",
    ].joined())

    /// Parole che da sole non bastano.
    private static let doubtfulNoun = TextRule(
        "\\b(?:oral[ei]|scritt[oi]|parziale|quiz|listening|speaking|use of english|esposizion[ei]|recuper[oi]|con voto|valutazion[ei]|valutat[oiae]|a voto|dettato|"
            + "esame|esami|simulazion[ei]|prova|accertament[oi]|controllo (?:quadern\\w+|appunt\\w+|compit\\w+)|colloqui[oi]?|presentazion[ei] (?:oral[ei]|in classe|dei lavori|dei progetti)|compito di realta)\\b"
    )

    /// Prove che non sono di una materia: evacuazione, certificazioni, orientamento, esame di Stato.
    private static let notSchoolTest = TextRule([
        "\\b(?:simulazion[ei]|prov[ae]|esercitazion[ei]) (?:pratic\\w+ )?(?:di |d'|dell'|della |del )?(?:evacuazion|terremot|sismic|incendi|antincendio|emergenz|sgomber|volo|impresa|coro|general|costum|teatral|microfon|audio)\\w*",
        "|\\b(?:esam[ei]|test|prov[ae]|simulazion[ei]|certificazion[ei]) (?:di |del |della |per |per il |per la |d'|dell'|scritt\\w+ |oral\\w+ |esame )*(?:certificazion|cambridge|pet\\b|ket\\b|first\\b|fce\\b|cae\\b|ielts|toefl|delf|dalf|dele\\b|goethe|fit in|trinity|ecdl|icdl|eipass|hsk|patent|abilitazion|ammission|idoneita|integrativ|privatist|universit|orientament|orientativ|attitudinal|tolc|sierologic|antigen|covid|rapid|tampon|alcol|invalsi)\\w*",
        "|\\bverific(?:a|he) (?:dei |delle |di |del |degli |della |dell')?(?:presen|document|pagament|autorizz|iscriz|green|versament|dat[io]\\b|contatt|password|credenzial|attestat|funzionament|impiant|apprendiment)\\w*",
        "|\\besam[ei] di stato\\b|\\bcommission[ei] d'esame\\b|\\bcalendario (?:degli |delle )?(?:esam|prov|scrutin|verific)\\w+|\\bprov[ae] invalsi\\b|\\binvalsi\\b",
        "|\\b(?:cors[oi]|sportell[oi]|attivita|lezion[ei]|ore) di recuper[oi]\\b|\\bcolloqui[oi]? (?:con |dei |coi |per |individual|scuola|genitor|docent|famigl|settimanal|generali)\\w*|\\brecuper[oi] (?:ore|orari\\w*|lezion\\w+|delle ore|del \\w+)\\b",
    ].joined())

    /// La prova è lo scopo, non l'evento: "studiare per la verifica", "in vista del compito in classe".
    private static let purposeBefore = TextRule(
        "(?:\\bper|\\bx|\\bin vista|\\bprima (?=d)|\\bdopo|\\bpre|preparazion\\w+|preparar\\w+|\\bripass\\w+(?: general\\w+)?|esercitazion\\w+|allenament\\w+|esercizi\\w*|\\bcirca|\\bdurante|\\bmaterial[ei]|\\bspiegazion\\w+|\\binformazion\\w+)"
            + "(?: ?(?:l'|la|le|il|i|lo|gli|alla|alle|al|ai|all'|della|delle|dell'|del|dei|di|a|una|un|prossim[aeoi]|eventual[ei]|tipo|futur\\w+))* ?$"
    )

    /// Parla di una prova già fatta.
    private static let doneBefore = TextRule(
        "(?:\\bcorrezion\\w+|\\bcorregg\\w+|\\briconsegna\\w*|\\brestituzion\\w+|\\brestituit\\w+|\\bconsegna\\w*|\\bvision\\w+|\\brisultat\\w+|\\besit[oi]|\\bvot[oi]|\\bfirm\\w+|\\brevision\\w+|\\briportare|\\brifare|\\bsvolgimento|\\bsoluzion\\w+|\\bcommento|\\banalisi|\\brivedere|\\bportare)"
            + "(?: (?:l'|la|le|il|i|gli|alla|alle|al|ai|all'|della|delle|dell'|del|dei|di|a casa|voti|error[ei]|firmat\\w+|in classe|e|consegna|ultim[aei]|scors[aei]|collettiva|prima|seconda|terza))* ?$"
    )
    private static let doneAfter = TextRule(
        "^(?:[^,:]{0,40}? )?(?:corrett[aeio]|gia (?:fatt|svolt)\\w+|da (?:firmare|far firmare|correggere|riportare|riconsegnare)|firmat[aeio]|consegnat[aeio] (?:e|ai|agli|corrett)|svolt[aeio] (?:ieri|oggi|il|la scorsa))\\b"
    )

    /// Gli argomenti di una prova: di solito sta nel giorno della prova, ma non è detto.
    private static let topicsBefore = TextRule("(?:\\bargoment\\w+|\\bprogramma|\\bscaletta|\\bcontenut\\w+|\\bdomande)(?: (?:l'|la|le|il|della|delle|dell'|del|dei|di|per))* ?$")
    private static let negatedBefore = TextRule("(?:\\bnon (?:ci sara|c'e|ci saranno|ci sono|si (?:fa|fara|svolge|svolgera|terra|tiene)|faremo|facciamo)|\\bniente|\\bnessuna?)(?: piu)?(?: (?:l'|la|le|il|una?|nessuna?|alcuna))* ?$")

    /// Eventi della classe o della scuola: quello che segue nella stessa frase non è una prova.
    private static let eventHead = TextRule(
        "^ (?:- |• )?(?:assemblea|consigli[oi] di|collegio|riunion[ei]|uscita|gita|visita|viaggio|incontro|conferenza|sciopero|vacanz[ae]|festa|open day|orientamento|spettacolo|teatro|cinema|colloqui con|ricevimento|scrutin[io]|entrata|ingresso|lezione sospesa|sospensione|pcto|corso|sportello|progetto)\\b"
    )

    private static let changeVerb = TextRule(
        "\\b(?:spostat[aeio]|sposto|spostiamo|si spostano?|spostamento|posticipat[aeio]|posticip[oa]|rinviat[aeio]|rinvio|rinvia|rimandat[aeio]|anticipat[aeio]|anticip[oa]|slittat[aeio]|slitta(?:no)?|differit[aeio]|riprogrammat[aeio]|fissata nuovamente)\\b"
    )
    private static let cancelVerb = TextRule(
        "\\b(?:annullat[aeio]|annullo|annullamento|cancellat[aeio]|sospes[aeio]|salta(?:no|ta|te)?|revocat[aeio]|non (?:si )?(?:svolgera|fara|terra|svolge|fa|tiene)(?:nno)?|non (?:ci )?sara(?:nno)?|non c'e piu|non e piu)\\b"
    )
    private static let heldOn = TextRule("\\bprevist[aei] .*\\bsi (?:terra|svolgera|fara)(?:nno)?\\b")
    private static let undecided = TextRule("\\bdestinar|\\bdefinir|\\bdecider|\\bstabilir|\\bconcordar")
    /// "Uscita anticipata alle 12" non sposta la verifica che la segue.
    private static let earlyExit = TextRule("\\b(uscit|entrat|usciamo|esc)\\w* (?:e )?(?:anticipat|posticipat)\\w*")
    private static let replacementVerb = TextRule("\\b(?:ma|bensi|si (?:fara|svolgera|terra)|sara|recuper\\w+|spostat\\w+|rinviat\\w+)\\b")

    private static let homeworkHead = TextRule(
        "^ (?:[-•*>] ?|\\d+[.)] )?(?:(?:per|x|entro) [^:,]{2,28}[:,] ?)?(?:compiti?(?: (?:di|per|a|x) [^:]{2,30})?:|compiti (?:per|di|a casa|assegnati|del)|compiti\\b"
            + "|(?:da )?(?:studiare|leggere|svolgere|fare|completare|finire|terminare|ripassare|rivedere|imparare|tradurre|scrivere|ricopiare|copiare|rispondere|risolvere|preparare|portare|memorizzare|riassumere|guardare|disegnare|consegnare|stampare)\\b"
            + "|studia(?:te)?\\b|leggete\\b|leggi\\b|completa(?:te)?\\b|eserciz\\w+|ess?\\. ?(?:da |n|pag|\\d)|pagg?\\.? ?\\d|pagin[ae] \\d|studio (?:di|del|dei|delle|della|individuale)|capitol[oi] \\d|cap\\.? ?\\d|corregg\\w+|riassunto\\b|consegna (?:di |della |del |delle |dei )?(?:relazion|tem[ai]|elaborat|ricerc|compit|progett|scheda|schede|tavol|lavor|esercizi))"
    )

    /// Pagine, capitoli ed esercizi, comunque li abbrevi il docente: "pag 155", "pp. 651-653", "ess. 42, 43", "ex 15,16".
    private static let pages = TextRule("\\b(?:pagg?|pgg?|pagin[ae]|pp|capp?|capitol[oi]|parr?|paragraf[oi]|sched[ae]|version[ei])\\.? ?(?:n\\w*[.°]? ?)?\\d|\\bp\\. ?\\d|\\bp ?\\d{2,3}\\b|§ ?\\d")
    private static let exercises = TextRule("\\b(?:ess?|eserc?|eserciz\\w+)\\.?:? ?(?:(?:da|dal|dall'|pagg?\\.?|n\\w*[.°]?) ?)*\\d|\\bexx?\\.?:? ?(?:n\\w*[.°]? ?)?\\d++(?![a-z])|\\b(?:compiti|esercizi) a casa\\b|\\bper casa\\b")
    /// Il racconto di una lezione, o qualcosa che si fa in classe: le pagine lì dicono cosa si è fatto.
    private static let classWork = TextRule("^ (?:[-•*>] ?)?(?:oggi |in classe |in aula )?(?:correzion|corrett|spiegazion|spiegat|lezion|svolt|fatt[oi]\\b|letto|letta|lettura in classe|esercitazion|in classe|supplenz|argoment\\w+ (?:svolt|trattat|spiegat|della lezion))")
    private static let administrative = TextRule(
        "autorizzazion|\\bmodul[oi]\\b|\\bquot[ae]\\b|€|\\beuro\\b|pagament|versament|\\bdocument[oi]\\b|carta d'identita|tagliand|ricevut|\\bsoldi\\b|contribut|liberatori|certificat[oi] medic|\\badesion[ei]\\b|\\bcircolar[ei]\\b|\\blibretto\\b|\\bfirm(?:a|are) (?:dei|di un|del) genitor"
    )
    private static let verb = TextRule("\\bverific(?:are|ato|ati|ata|ando|hi|hera|heremo|hino|hiamo)\\b")

    private struct Key: Hashable {
        let code: String
        let day: LocalDay
        let notes: String
    }

    /// Le letture già fatte: a ogni aggiornamento l'agenda si rilegge tutta, ma i testi cambiano di rado.
    private final class Cache: @unchecked Sendable {
        private let lock = NSLock()
        private var readings: [Key: TextReading] = [:]

        subscript(key: Key) -> TextReading? {
            get { lock.withLock { readings[key] } }
            set {
                lock.withLock {
                    if readings.count > 3000 { readings.removeAll(keepingCapacity: true) }
                    readings[key] = newValue
                }
            }
        }
    }
    private static let cache = Cache()

    /// `true` se il testo parla di una prova senza dire altro (per le comunicazioni e la ricerca).
    static func mentionsTest(_ text: String) -> Bool {
        SmartText.clauses(text).contains { testNoun.matches($0) && !notSchoolTest.matches($0) }
    }

    static func read(_ notes: String, code: String, day: LocalDay) -> TextReading {
        let key = Key(code: code, day: day, notes: notes)
        if let reading = cache[key] { return reading }
        let reading = analyze(notes, code: code, day: day)
        cache[key] = reading
        return reading
    }

    private static func analyze(_ notes: String, code: String, day: LocalDay) -> TextReading {
        let clauses = SmartText.clauses(notes)
        var sure = false
        var doubtful = false
        var other = false
        var startsWithTest = false
        var change: TextChange?
        var announced: LocalDay?
        var previousHadTest = false

        for (index, clause) in clauses.enumerated() {
            let excluded = notSchoolTest.all(in: clause).map(\.range)
            func isExcluded(_ range: Range<Int>) -> Bool { excluded.contains { $0.overlaps(range) } }
            let nouns = testNoun.all(in: clause)
            let valid = nouns.filter { !isExcluded($0.range) }
            if nouns.count > valid.count { other = true }
            if verb.matches(clause) { other = true }

            // Spostamenti e annullamenti: nella frase della prova o all'inizio di quella dopo ("Rinviata al 19").
            let noun = valid.first
            let isDone = valid.contains { doneBefore.matches(clause.slice(0, $0.range.lowerBound)) }
            if change == nil, !isDone, noun != nil || previousHadTest {
                change = readChange(clause, noun: noun?.range, day: day, requiresStart: noun == nil)
            }
            if change != nil, noun != nil {
                other = true
                previousHadTest = true
                continue
            }
            let isEvent = eventHead.matches(clause)
            for match in valid {
                let before = clause.slice(0, match.range.lowerBound)
                let after = String(clause.slice(match.range.upperBound).drop(while: \.isWhitespace))
                if isEvent || purposeBefore.matches(before) || doneBefore.matches(before) || doneAfter.matches(after) {
                    other = true
                } else if negatedBefore.matches(before) {
                    other = true
                    if change == nil {
                        change = TextChange(cancelled: true, from: SmartDates.find(clause, base: day).first(where: \.isSingleDay)?.from, to: nil)
                    }
                } else if topicsBefore.matches(before) {
                    if homeworkHead.matches(clause) { other = true } else { doubtful = true }
                } else {
                    if !sure {
                        startsWithTest = index == 0 && SmartText.words(before).count <= 2
                        announced = announcedDay(clause, noun: match.range, day: day)
                    }
                    sure = true
                }
            }
            if nouns.isEmpty, !isEvent, doubtfulNoun.all(in: clause).contains(where: { !isExcluded($0.range) }) { doubtful = true }
            if !excluded.isEmpty { other = true }
            previousHadTest = previousHadTest || !valid.isEmpty
        }

        // "Recupero" accanto a una prova già esclusa resta escluso.
        let finding: TestFinding = sure ? .sure : other ? .other : doubtful ? .unsure : .none
        let text = SmartText.ruleText(notes)
        let assigned = clauses.filter { !classWork.matches($0) && !eventHead.matches($0) }
        let startsAsHomework = clauses.first.map(homeworkHead.matches) == true
        return TextReading(
            finding: finding,
            isHomework: startsAsHomework
                || (clauses.count > 1 && clauses.contains(where: homeworkHead.matches) && !clauses.contains(where: eventHead.matches)),
            hasPages: assigned.contains(where: pages.matches),
            hasExercises: assigned.contains(where: exercises.matches),
            isClassWork: !clauses.isEmpty && assigned.isEmpty,
            isAdministrative: administrative.matches(text),
            startsWithTest: startsWithTest,
            change: code == AgendaEvent.homeworkModuleCode ? nil : change,
            announcedDay: announced,
            hours: SmartHours.find(text)
        )
    }

    private static let origins: Set<String> = ["dal", "dall'", "del", "dell'", "di", "dalla", "dell"]

    /// Lo spostamento o l'annullamento di una prova, con i giorni scritti nella frase.
    private static func readChange(_ clause: String, noun: Range<Int>?, day: LocalDay, requiresStart: Bool) -> TextChange? {
        let cleaned = earlyExit.replacing(in: clause) { String(repeating: " ", count: $0.range.count) }
        let held = heldOn.first(in: cleaned)
        let move = changeVerb.first(in: cleaned)
        let cancel = cancelVerb.first(in: cleaned)
        let cancelled = cancel != nil && (move == nil || cancel!.range.lowerBound < move!.range.lowerBound)
        guard let verb = cancelled ? cancel : move ?? held else { return nil }
        if requiresStart, SmartText.words(cleaned.slice(0, verb.range.lowerBound)).count > 2 { return nil }
        if let noun {
            let gap = verb.range.lowerBound >= noun.upperBound
                ? cleaned.slice(noun.upperBound, verb.range.lowerBound)
                : cleaned.slice(min(verb.range.upperBound, noun.lowerBound), noun.lowerBound)
            if SmartText.words(gap).count > 14 { return nil }
        }
        let dates = SmartDates.find(cleaned, base: day).filter(\.isSingleDay)
        // Una prova annullata e rifatta un altro giorno è spostata ("non si farà il 12 ma il 19").
        let split = held != nil && move == nil && cancel == nil ? held!.range.upperBound - 5 : verb.range.upperBound - 1
        let before = dates.filter { $0.range.upperBound - 1 < split }
        let after = dates.filter { $0.range.lowerBound > verb.range.lowerBound && !before.contains($0) }
        func isOrigin(_ date: DateMention) -> Bool { date.preposition.map(origins.contains) == true }
        let origin = before.last ?? after.first(where: isOrigin)
        let rest = after.filter { $0 != origin }
        if cancelled {
            if let replacement = replacementVerb.first(in: cleaned, from: verb.range.upperBound - 1),
               let target = dates.first(where: { $0.range.lowerBound > replacement.range.lowerBound }) {
                return TextChange(cancelled: false, from: dates.first { $0.range.upperBound <= target.range.lowerBound }?.from, to: target.from)
            }
            return TextChange(cancelled: true, from: origin?.from ?? rest.first?.from, to: nil)
        }
        let target = rest.last { !isOrigin($0) }
        // "Spostata dal 13", senza altro, è scritto nel giorno nuovo ("La verifica del 13 è rinviata" no).
        let isNewDay = target == nil && origin != nil && !before.contains(origin!) && origin!.from != day && !undecided.matches(cleaned)
        return TextChange(cancelled: false, from: origin?.from, to: isNewDay ? day : target?.from)
    }

    private static let notAnnounced: Set<String> = ["dal", "del", "dall'", "dell'", "di", "della", "dalla", "nel"]

    /// Il giorno scritto accanto alla prova ("Verifica di storia il 15 gennaio"), se non è quello dell'evento.
    private static func announcedDay(_ clause: String, noun: Range<Int>, day: LocalDay) -> LocalDay? {
        let dates = SmartDates.find(clause, base: day).filter(\.isSingleDay)
        if dates.contains(where: { $0.from == day }) { return nil }
        return dates.first { date in
            guard (1...45).contains(date.from - day), date.preposition.map(notAnnounced.contains) != true else { return false }
            // Subito prima o poco dopo la prova, non in fondo a un elenco di argomenti.
            if date.range.lowerBound >= noun.upperBound {
                return SmartText.words(clause.slice(noun.upperBound, date.range.lowerBound)).count <= 8
            }
            return SmartText.words(clause.slice(min(date.range.upperBound, noun.lowerBound), noun.lowerBound)).count <= 4
        }?.from
    }

    /// Il tipo dell'evento secondo il solo testo. `question`: BCW non è sicura che sia una verifica.
    struct Verdict: Equatable {
        let kind: AgendaEvent.Kind
        let question: Bool
    }

    /// Il tipo secondo il testo, con quello che direbbe il registro (`base`). `hasSubject`: si sa di che materia è.
    static func verdict(_ reading: TextReading, code: String, base: AgendaEvent.Kind, hasSubject: Bool) -> Verdict {
        let isHomeworkCode = code == "AGHW" || code == AgendaEvent.homeworkModuleCode
        let starts = reading.isHomework && !reading.isAdministrative && hasSubject
        // "Geometria pag. 155 es. 15, 16": pagine ed esercizi senza una prova sono un compito anche se il testo non comincia come tale.
        let homework = starts || (!reading.isAdministrative && (reading.hasExercises || (reading.hasPages && hasSubject)))
        if isHomeworkCode {
            if reading.finding != .sure || reading.change != nil { return Verdict(kind: .homework, question: false) }
            return reading.startsWithTest && !reading.isHomework ? Verdict(kind: .test, question: false) : Verdict(kind: .homework, question: true)
        }
        if reading.change != nil { return Verdict(kind: .event, question: false) }
        switch reading.finding {
        case .sure:
            return Verdict(kind: .test, question: false)
        case .other:
            return Verdict(kind: homework ? .homework : .event, question: false)
        case .unsure:
            if base == .test { return Verdict(kind: base, question: true) }
            // "Orale pag. 20-30" può essere una prova o la pagina da studiare: solo "studiare…" lo dice da sé.
            return starts ? Verdict(kind: .homework, question: false) : Verdict(kind: base, question: hasSubject)
        case .none:
            if homework { return Verdict(kind: .homework, question: false) }
            // Una verifica solo se è scritto: il testo non ne parla.
            if base == .test || (base == .homework && reading.isClassWork) { return Verdict(kind: .event, question: false) }
            return Verdict(kind: base, question: false)
        }
    }
}
