import Foundation

/// Che cosa chiede una circolare per una data.
nonisolated enum NoticeAction: String, Codable, CaseIterable {
    case pay, handIn, join, due, event

    var title: String {
        switch self {
        case .pay: "Da pagare"
        case .handIn: "Da consegnare"
        case .join: "Adesione"
        case .due: "Scadenza"
        case .event: "Appuntamento"
        }
    }

    var icon: String {
        switch self {
        case .pay: "euro"
        case .handIn: "signature"
        case .join: "thumbsUp"
        case .due: "hourglass"
        case .event: "calendar"
        }
    }

    var isDeadline: Bool { self != .event }
    /// L'ordine nell'elenco di una circolare.
    var order: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

/// Una data che conta trovata in una circolare: una scadenza o un appuntamento.
nonisolated struct NoticeDate: Codable, Hashable, Identifiable {
    var day: LocalDay
    /// L'ultimo giorno, per ciò che ne dura più di uno.
    var to: LocalDay?
    /// L'ora, in minuti dalla mezzanotte.
    var minute: Int?
    var action: NoticeAction
    /// "Da pagare", "Uscita didattica", "Sciopero"…
    var title: String
    /// "€ 25", com'è scritto nella circolare.
    var amount: String?
    /// La frase della circolare: chi legge deve poter controllare.
    var quote: String

    var id: String { "\(day.key)-\(action.rawValue)-\(title)" }
    var fullTitle: String { [title, amount].compactMap(\.self).joined(separator: " · ") }

    /// "Entro mercoledì 20 gennaio alle 12:00", "Venerdì 29 gennaio", "Dal 18 al 22 febbraio".
    var when: String {
        let hour = minute.map { " alle \(TimeOfDay.string($0))" } ?? ""
        if action.isDeadline { return "Entro \(day.longDay)\(hour)" }
        guard let to else { return String(day.longDay.prefix(1).uppercased() + day.longDay.dropFirst()) + hour }
        return SmartText.elided(to.month == day.month ? "Dal \(day.day) al \(to.dayMonth)" : "Dal \(day.dayMonth) al \(to.dayMonth)")
    }

    /// Nell'elenco della Bacheca: "Entro 20 gen".
    var shortWhen: String { action.isDeadline ? "Entro \(day.shortDay)" : day.shortDay }
}

/// Una data di una circolare che l'utente vuole ricordare: sta nell'agenda e nel promemoria della sera prima.
struct NoticeReminder: Codable, Hashable, Identifiable {
    let noticeId: Int
    let noticeTitle: String
    let date: NoticeDate

    var id: Int { Self.id(noticeId: noticeId, date: date) }

    static func id(noticeId: Int, date: NoticeDate) -> Int {
        StableID.make("notice", String(noticeId), date.day.key, date.action.rawValue)
    }
}

/// Le date sicure e le frasi con una data su cui le regole non sanno che dire.
nonisolated struct NoticeReading {
    var dates: [NoticeDate] = []
    var doubts: [NoticeDate] = []
}

/// Cerca nelle circolari le scadenze (moduli, pagamenti, adesioni) e gli appuntamenti. Le frasi con una data si
/// dividono per ciò che dicono: "entro", "scadenza" e simili fanno una scadenza, le parole di ciò che succede a scuola
/// un appuntamento. La data della circolare, quelle di leggi e protocolli e quelle passate non contano.
nonisolated enum NoticeReader {
    private static let maximumDates = 6
    private static let maximumQuote = 220
    private static let maximumSentence = 1500

    private static let deadline = TextRule("\\bentro\\b(?! \\d+ (?:giorn|ore|minut))|\\bnon oltre\\b|\\bscaden\\w+|\\bscad(?:e|ono|ra|ranno)\\b|(?<!\\bal )(?<!\\ba )\\btermine\\b(?! dell[ea] (?:lezion|attivit))|\\bultimo giorno\\b|\\bchiusura dell[ea] (?:iscrizion|adesion|domand)|\\bimprorogabil")
    private static let deadlineAfter = TextRule("^,? ?\\(?(?:(?:e|sara) (?:il |la |l')?(?:termine|scadenza|ultimo giorno)\\b|scad|termine ultimo|ultimo giorno)")
    private static let until = TextRule("\\bfino (?:al?\\b|all')[^,]*$|\\b(?:al\\b|all') ?(?:\\w+ )?$")
    private static let from = TextRule("\\b(?:dal?\\b|dall'|dalle (?:ore )?[\\d:.,]+ del\\b) ?(?:giorno )?(?:\\w+ )?$")
    private static let through = TextRule("^[°º^]?,? ?(?:\\w+ )?(?:fino )?(?:al?\\b|all'|alle (?:ore )?[\\d:.,]+ del\\b) ?(?:giorno )?(?:\\w+ )?$")
    /// "15-19 marzo".
    private static let dashed = TextRule("(?:\\bdal )?(?<![\\d/.-])(\\d{1,2}) ?[-–] ?(\\d{1,2}) (?=(?:\(SmartDates.months.joined(separator: "|")))\\b)")
    /// "Il corso si conclude il 30 aprile": la fine di una cosa che dura non è un appuntamento.
    private static let ending = TextRule("\\b(?:conclu\\w+|terminer\\w+|finir\\w+)\\b[^,]{0,14}$")
    private static let handIn = TextRule("\\b(?:ri)?consegn|\\brestitu|\\bpresentare\\b|\\bpresentat[aeio]\\b|\\bfar pervenire|\\bpervenire")
    private static let pay = TextRule("\\bpagament|\\bpagar|\\bpagat|\\bversa(?:re|ment|t[aeio]|ndo)|\\bquot[ae]\\b|\\bpagopa|\\bbonific|\\bbollettin|\\bacconto|\\bsaldo\\b|\\bcaparra")
    private static let cash = TextRule("\\bquot[ae]\\b|\\bsomm[ae]\\b|\\bimport[oi]\\b|\\bsaldo\\b|\\bacconto\\b|\\bcontribut")
    private static let form = TextRule("\\bautorizzazion|\\btagliand|\\bmodul[oi]\\b|\\bfirmat|\\bcertificat[oi]\\b|\\bdocumentazion|\\bliberatori|\\bricevut[ae]\\b")
    private static let join = TextRule("\\badesion|\\baderi|\\biscri[vtz]|\\bprenota|\\bcandidatur")
    private static let answer = TextRule("\\bregistrar|\\bcompila|\\bdomand[ae]\\b|\\bconfermar|\\bsegnalar|\\bcomunicar|\\bpartecipazione\\b|\\bintend\\w+ partecip")
    private static let held = TextRule("\\bsi (?:svolg|terr|effettu|riun)|\\bavr(?:a|anno) (?:luogo|inizio)|\\b(?:e|sono|sara|saranno|resta|stat[aeio]) (?:convocat|indett|fissat|previst|programmat|organizzat|proclamat)|\\bpartecip(?:er|an)|\\bavra inizio|\\binizier|\\bin programma\\b|\\bappuntamento\\b|\\bsar(?:a|anno) (?:present[ei] )?(?:a scuola|in istituto)")

    /// Come chiamare un appuntamento, dalla parola più precisa alla più generica.
    private static let kinds: [(rule: TextRule, title: String)] = [
        ("\\bscioper", "Sciopero"),
        ("\\bentr\\w+ (?:alle|dopo)\\b.{0,40}\\busci\\w+ (?:alle|dopo)", "Orario diverso"),
        ("\\buscit\\w+ anticipat|\\b(?:uscira|usciranno) (?:alle|dopo|in anticipo)|\\blezioni terminer\\w+|\\btermine anticipat", "Uscita anticipata"),
        ("\\b(?:entrat|ingress)\\w+ (?:posticipat|ritardat)|\\bentrer(?:a|anno) alle", "Entrata posticipata"),
        ("\\b(?:scuola|istituto|plesso|sede|edificio|uffici)\\b.{0,30}\\bchius|\\bchiusura (?:della scuola|dell'istituto|del plesso|della sede|prefestiv|straordinari|pomeridian)", "Scuola chiusa"),
        ("\\bsospension\\w+ (?:dell\\w+|di) (?:lezion|attivit)|\\blezioni.{0,20}\\bsospes", "Niente lezioni"),
        ("\\b(?:lezioni|attivita didattic\\w+) riprender|\\bripresa dell[ea] lezion", "Rientro a scuola"),
        ("\\bviagg\\w+ (?:d'|di )?istruzion|\\bgit[ae]\\b|\\bsoggiorn|\\bstage linguistic|\\bscambi\\w* cultural|\\bsettimana bianca", "Viaggio d'istruzione"),
        ("\\buscit\\w+ (?:didattic|sul territorio|a |al|di istruzion|d'istruzion|del|prevista)|\\bvisit[ae] (?:guidat|didattic|al|d'istruzion|di istruzion|a )", "Uscita didattica"),
        ("\\bassemble", "Assemblea"),
        ("\\bcolloqui|\\bricevimento\\b", "Colloqui"),
        ("\\bconsigl\\w+ (?:di class|di istitut|d'istitut)", "Consiglio di classe"),
        ("\\belezion|\\bsi voter|\\bvotazion", "Elezioni"),
        ("\\bolimpiad|\\bgiochi\\b|\\bgar[ae]\\b|\\btorne[oi]\\b|\\bcampionat|\\bcorsa campestre", "Gara"),
        ("\\bsimulazion", "Simulazione"),
        ("\\binvalsi\\b", "Prove Invalsi"),
        ("\\besam[ei]\\b", "Esame"),
        ("\\bspettacol|\\bteatr|\\bproiezion|\\bcinema\\b|\\bconcert[oi]\\b", "Spettacolo"),
        ("\\bopen day\\b|\\borientament|\\bscuola aperta\\b", "Orientamento"),
        ("\\bscrutin|\\bpagell", "Pagelle"),
        ("(?<!\\bin )(?<!\\bnel )\\bcors[oi]\\b|\\brecuper|\\blaborator", "Corso"),
        ("\\bsportell", "Sportello"),
        ("\\briunion", "Riunione"),
        ("\\bincontr[oi]\\b", "Incontro"),
        ("\\bconferenz|\\bconvegn|\\bseminar|\\bwebinar|\\bmanifestazion|\\bcelebrazion|\\bmostra\\b|\\bfesta\\b|\\bevento\\b", "Evento"),
    ].map { (TextRule($0.0), $0.1) }

    /// "Prot. n. 1234 del", "la circolare 41 del", "D.M. 5": la data di un altro documento.
    private static let reference = TextRule("\\b(?:circ\\w*|prot\\w*|not[ae]|decret\\w*|d\\. ?m|dm|d\\. ?l(?:gs)?|dl(?:gs)?|d\\. ?p\\. ?[rc](?:\\. ?m)?|dp[rc]m?|legg[ei]|l\\.|deliber\\w*|ordinanz\\w*|regolament\\w*|verbal\\w*|ccnl|c\\.c\\.n\\.l|contratt\\w*|accord\\w*|comunicazion\\w*|avvis[oi])\\b\\.?[^,;]{0,40}?\\b(?:del|dell'|in data|n\\.? ?\\d+/?\\d*)? ?$")
    /// L'intestazione: "Milano, 12 gennaio 2027", "Roma, lì 12/01/2027".
    private static let letterhead = TextRule("^ ?(?:[a-z']+(?: [a-z']+){0,3}(?:,| li'?)(?: li'?)?|data:?|in data) ?$")
    private static let clock = TextRule("\\b(?:(?:ore|h) ?(\\d{1,2})(?:[:.,](\\d{2}))?|(?:alle|dalle) (\\d{1,2})[:.](\\d{2}))(?!\\d|/)")
    private static let money = TextRule("(?:€|\\beuro\\b|\\beur\\b)\\s*(\\d{1,3}(?:\\.\\d{3})+|\\d{1,5})(?:[.,](\\d{2})(?!\\d))?|(?<![\\d.,/])(\\d{1,3}(?:\\.\\d{3})+|\\d{1,5})(?:[.,](\\d{2}))?(?:,=)?\\s*(?:€|euro\\b|eur\\b)", ignoringCase: true)

    /// `texts`: il testo della comunicazione e quello degli allegati. `published` è il giorno della circolare: le date
    /// senza anno partono da lì.
    static func read(title: String, texts: [String], published: LocalDay) -> NoticeReading {
        let titleKind = kind(SmartText.ruleText(title))
        var found = NoticeReading()
        // Una tabella senza punteggiatura può essere una "frase" lunghissima.
        let sentences = texts.flatMap(SmartText.sentences).flatMap(chunks) + [title]
        for sentence in sentences { readSentence(sentence, titleKind: titleKind, published: published, into: &found) }
        // Un solo importo in tutta la circolare è quello da pagare.
        let prices = sentences.flatMap(amounts).uniqued()
        var dates: [NoticeDate] = []
        for var date in found.dates {
            if date.action == .pay, date.amount == nil, prices.count == 1 { date.amount = prices[0] }
            // La stessa data torna spesso (nel titolo, nel testo e nell'allegato): vale la prima volta.
            let isKnown = dates.contains { other in
                other.day == date.day && other.action.isDeadline == date.action.isDeadline && (!date.action.isDeadline || other.action == date.action)
            }
            if !isKnown { dates.append(date) }
        }
        dates = dates.filter { date in
            date.action != .due || !dates.contains { $0.day == date.day && $0.action.isDeadline && $0.action != .due }
        }
        let known = Set(dates.map(\.day))
        var doubts: [NoticeDate] = []
        for doubt in found.doubts where !known.contains(doubt.day) && !doubts.contains(where: { $0.day == doubt.day }) { doubts.append(doubt) }
        let kept = (dates.filter(\.action.isDeadline) + dates.filter { !$0.action.isDeadline }).prefix(maximumDates)
        return NoticeReading(dates: kept.sorted { ($0.day, $0.action.order) < ($1.day, $1.action.order) }, doubts: Array(doubts.prefix(maximumDates)))
    }

    private static func chunks(_ sentence: String) -> [String] {
        guard sentence.count > maximumSentence else { return [sentence] }
        return stride(from: 0, to: sentence.count, by: maximumSentence).map { String(sentence.dropFirst($0).prefix(maximumSentence)) }
    }

    private static func kind(_ text: String) -> String? { kinds.first { $0.rule.matches(text) }?.title }

    private static func action(_ text: String) -> NoticeAction? {
        // "La quota va consegnata al rappresentante".
        if handIn.matches(text) { return cash.matches(text) && !form.matches(text) ? .pay : .handIn }
        if pay.matches(text) { return .pay }
        if join.matches(text) { return .join }
        if form.matches(text) { return .handIn }
        return answer.matches(text) ? .join : nil
    }

    private static func amounts(_ sentence: String) -> [String] {
        money.all(in: sentence).compactMap { match in
            let digits = (match.groups[1] ?? match.group(3)).replacingOccurrences(of: ".", with: "")
            guard let whole = Int(digits), whole > 0 else { return nil }
            let cents = match.groups[2] ?? match.group(4)
            return "€ \(whole)" + (cents.isEmpty || cents == "00" ? "" : ",\(cents)")
        }
    }

    private static func readSentence(_ sentence: String, titleKind: String?, published: LocalDay, into found: inout NoticeReading) {
        let text = dashed.replacing(in: SmartText.ruleText(sentence)) { "dal \($0.group(1)) al \($0.group(2)) " }
        let mentions = SmartDates.find(text, base: published)
        guard !mentions.isEmpty else { return }
        let days = resolve(text, mentions, published)
        let length = Double(text.utf16.count)
        var index = 0
        while index < mentions.count {
            let mention = mentions[index]
            let previous = index > 0 ? mentions[index - 1].range.upperBound : 0
            let first = index
            var last = index
            let before = text.slice(previous, mention.range.lowerBound)
            var resolved = days[index]
            var to: LocalDay?
            var between = ""
            // "Dal 18 al 22 febbraio": un periodo solo.
            if from.matches(before), index + 1 < mentions.count { between = text.slice(mention.range.upperBound, mentions[index + 1].range.lowerBound) }
            if !between.isEmpty, through.matches(between) {
                to = days[index + 1]
                last = index + 1
            }
            let after = text.slice(mentions[last].range.upperBound, last + 1 < mentions.count ? mentions[last + 1].range.lowerBound : nil)
            index = last + 1
            let isWritten = text.slice(mention.range.lowerBound, mention.range.upperBound).contains(where: \.isNumber)
            let isHeader = previous == 0 && letterhead.matchesWhole(before) && after.allSatisfy(\.isWhitespace)
            if resolved == nil || isHeader || reference.matches(before) || (to == nil && ending.matches(before)) { continue }
            let near = before + after
            let nearKind = kind(near)
            let asked = action(near) ?? action(text)
            let isPeriod = to != nil || until.matches(before)
            let isDue = deadline.matches(before) || deadlineAfter.matches(after) || (isPeriod && asked != nil && nearKind == nil) || (isPeriod && asked == .join)
            // "Il sabato" o "domani" contano solo come scadenza ("entro venerdì").
            if !isWritten, !isDue { continue }
            if isDue, let end = to {
                resolved = end
                to = nil
            }
            guard let day = resolved, day > published || (day == published && isDue) else { continue }
            if let end = to, end <= day { to = nil }
            let event = nearKind ?? (held.matches(near) ? kind(text) ?? titleKind ?? NoticeAction.event.title : nil)
            let minute = if !isDue {
                hour(after) ?? hour(before)
            } else if last > first {
                hour(between)
            } else {
                hour(before) ?? hour(after.slice(0, 20))
            }
            func date(_ action: NoticeAction, _ title: String) -> NoticeDate {
                NoticeDate(day: day, to: to, minute: to == nil ? minute : nil, action: action, title: title,
                           quote: quote(sentence, at: Double(mention.range.lowerBound) / length))
            }
            func priced(_ action: NoticeAction) -> NoticeDate {
                var result = date(action, action.title)
                if action == .pay {
                    result.amount = [sentence, before, near].lazy.map(amounts).first { $0.count == 1 }?.first
                }
                return result
            }
            if isDue {
                found.dates.append(priced(asked ?? .due))
            } else if let event {
                found.dates.append(date(.event, event))
            } else if let asked, asked == .pay || asked == .handIn {
                found.dates.append(priced(asked))
            } else if let event = kind(text) {
                found.dates.append(date(.event, event))
            } else if mention.explicit, SmartText.words(sentence).filter({ $0.count > 2 && !$0.contains(where: \.isNumber) }).count >= 5 {
                // Una riga di una tabella non dice abbastanza nemmeno a un modello.
                found.doubts.append(date(.due, titleKind ?? NoticeAction.event.title))
            }
        }
    }

    private static let sameMonth = TextRule("^[°º^]? ?(?:al?|all'|e|ed|o|,|-)(?: il| al| giorno)?(?: \\w+)? ?$")
    private static let writtenYear = TextRule("\\d{4}|/\\d{2}/\\d{2}\\b")

    /// I giorni delle date trovate: quelle senza mese prendono quello della data dopo, quelle senza anno vengono dopo la circolare.
    private static func resolve(_ text: String, _ mentions: [DateMention], _ published: LocalDay) -> [LocalDay?] {
        // L'ultimo giorno dell'anno scolastico (31 agosto).
        let end = LocalDay(published.month >= 9 ? published.year + 1 : published.year, 8, 31)!
        var result: [LocalDay?] = mentions.map(\.from)
        for index in mentions.indices.reversed() {
            let mention = mentions[index]
            var day = mention.from
            if !mention.explicit, index + 1 < mentions.count, let next = result[index + 1],
               sameMonth.matches(text.slice(mention.range.upperBound, mentions[index + 1].range.lowerBound)) {
                // "Dal 18 al 22 febbraio", "il 18 e il 22 febbraio".
                let number = mention.from.day
                let month = next.components
                let before = month.month == 1 ? (month.year - 1, 12) : (month.year, month.month - 1)
                if let same = LocalDay(month.year, month.month, number), same <= next { day = same } else { day = LocalDay(before.0, before.1, number) ?? day }
            }
            if day < published - 15, !writtenYear.matches(text.slice(mention.range.lowerBound, mention.range.upperBound)) {
                let parts = day.components
                let later = LocalDay(parts.year + 1, parts.month, min(parts.day, LocalDay.length(ofMonth: parts.month, year: parts.year + 1)))!
                result[index] = later <= end ? later : nil
            } else {
                result[index] = day
            }
        }
        return result
    }

    private static func hour(_ text: String) -> Int? {
        guard let match = clock.first(in: text), let hours = Int(match.groups[1] ?? match.group(3)) else { return nil }
        let minutes = Int(match.groups[2] ?? match.group(4)) ?? 0
        return (6...23).contains(hours) && (0...59).contains(minutes) ? hours * 60 + minutes : nil
    }

    private static let spaces = TextRule("\\s+")

    /// La frase com'è scritta; se è lunga, il pezzo attorno alla data (`position`: da 0 a 1).
    private static func quote(_ sentence: String, at position: Double) -> String {
        let plain = spaces.replacing(in: sentence) { _ in " " }.trimmingCharacters(in: .whitespaces)
        let text = Array(plain.drop { "•-· ".contains($0) })
        guard text.count > maximumQuote else { return String(text) }
        let center = Int(Double(text.count) * position)
        var start = min(max(center - maximumQuote * 2 / 3, 0), text.count - maximumQuote)
        var end = start + maximumQuote
        if start > 0, let space = text[start...].firstIndex(of: " "), space < center { start = space + 1 }
        if end < text.count, let space = text[...end].lastIndex(of: " "), space > center { end = space }
        return (start > 0 ? "…" : "") + String(text[start..<end]) + (end < text.count ? "…" : "")
    }
}
