#if !APPSTORE
import SwiftUI

// Impostazioni › Debug › Modello (richiesta dell'utente, 5.0): che cosa si chiede al modello, con quali parametri e che
// cosa vede, da leggere, cambiare e provare. Le modifiche stanno in `SmartDebug` e valgono subito; ciò che BCW ha già
// letto si rifà con "Rileggi tutto". Come il resto del menu di debug, nella build dell'App Store non viene compilato.

/// Le voci nel menu di debug.
struct ModelDebugSection: View {
    var body: some View {
        ListGroup("Modello", footer: "Le domande cambiate restano salvate su questo dispositivo finché non le ripristini.") {
            NavigationLink {
                DebugModelView()
            } label: {
                NavigationRow("Domande e parametri", subtitle: SmartDebug.tuning.isDefault ? "Il prompt, i valori e ciò che il modello vede" : "Hai cambiato qualcosa", icon: "memory")
            }
            .buttonStyle(.listRow)
            ModelQuestionsLink()
        }
    }
}

private struct ModelQuestionsLink: View {
    var body: some View {
        NavigationLink {
            ModelQuestionsView()
        } label: {
            NavigationRow("Ultime domande", subtitle: "Con la risposta, così com'è", icon: "history")
        }
        .buttonStyle(.listRow)
    }
}

/// Le pagine del modello hanno tutte la stessa forma.
private struct ModelDebugPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(spacing: 24, content: content)
                .pagePadding()
                .padding(.bottom, Theme.bottomInset)
        }
        .scrollDismissesKeyboard(.interactively)
        .tracksPageScroll()
        .themedBackground()
        .pageChrome(title, style: .inline)
    }
}

private extension SmartTask {
    var icon: String {
        switch self {
        case .events: "test"
        case .phrases: "bookText"
        case .timetable: "timetable"
        case .subjects: "library"
        case .notices: "megaphone"
        case .similar: "target"
        case .search: "search"
        }
    }
}

private extension SmartAssistant {
    func engineName(_ id: String) -> String {
        if id == apple.id { return DeviceModel.apple.title }
        if id == gemma.id { return DeviceModel.gemma.title }
        return id.hasPrefix("cloud-") ? cloud.model : id
    }
}

private func seconds(_ duration: TimeInterval) -> String {
    "\(duration.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "it_IT")))) s"
}

// MARK: - Pagina principale

struct DebugModelView: View {
    @Environment(AppModel.self) private var model
    @Environment(OverlayHost.self) private var host: OverlayHost?

    var body: some View {
        ModelDebugPage(title: "Modello") {
            engine
            tasks
            ValuesGroup(title: "Parametri", footer: "Con temperatura 0 e Top-K 1 la stessa domanda ha sempre la stessa risposta: è ciò che serve a BCW. Cambiando il contesto Gemma riparte.",
                        values: SmartValue.allCases.filter(\.tasks.isEmpty))
            actions
            FreeQuestion()
        }
    }

    @ViewBuilder
    private var engine: some View {
        let smart = model.smart
        let generator = smart.generator
        ListGroup("Al lavoro", footer: smart.isPaused ? "Con il risparmio energetico i modelli del dispositivo non lavorano." : generator.flatMap { smart.error(of: $0) }
                  ?? (PlusStore.shared.isUnlocked ? "Download, consenso e chiave si gestiscono in Funzioni intelligenti." : "Senza BCW+ i modelli non lavorano.")) {
            // Il servizio online vuole prima il consenso, che si dà nelle Impostazioni.
            SelectRow("Motore", icon: "tune", selection: Binding { smart.chosen } set: { smart.choose($0) },
                      options: EngineKind.allCases.filter { $0 != .cloud || smart.hasConsent || smart.chosen == $0 }.map { ($0, $0.title, nil) })
            if smart.effective == .device, smart.deviceModels.count > 1, let chosen = smart.deviceModel {
                SelectRow("Modello", icon: "memory", selection: Binding { chosen } set: { smart.choose($0) }, options: smart.deviceModels.map { ($0, $0.title, nil) })
            }
            ValueRow("Risponde adesso", value: generator.map { smart.engineName($0.id) } ?? (smart.isPaused ? "In pausa" : "Solo regole"), icon: smart.isPaused ? "leaf" : "sparkles")
            ValueRow(DeviceModel.apple.title, value: appleState, icon: "iphone")
            ValueRow(DeviceModel.gemma.title, value: gemmaState, icon: "download")
            if smart.gemma.isLoaded {
                ButtonRow("Libera la memoria", icon: "x", subtitle: "Gemma riparte alla prossima domanda") { smart.gemma.stop() }
            }
        }
    }

    private var appleState: String {
        switch model.smart.apple.state {
        case .unsupported: "Non c'è"
        case .turnedOff: "Spenta"
        case .preparing: "In arrivo"
        case .ready: "Pronta"
        }
    }

    private var gemmaState: String {
        let gemma = model.smart.gemma
        return switch gemma.state {
        case .missing: gemma.isSupported ? "Da scaricare" : "Non supportato"
        case .waiting: "In attesa"
        case .downloading: "In arrivo"
        case .paused: "Sospeso"
        case .checking: "Controllo…"
        case .ready: gemma.isLoaded ? "In memoria" : "Pronto"
        case .failed: "Errore"
        }
    }

    private var tasks: some View {
        ListGroup("Domande", footer: "Tocca una domanda per leggere e cambiare il prompt, vedere quali dati riceve il modello e provarla.") {
            ForEach(SmartTask.allCases) { task in
                let isChanged = SmartDebug.isChanged(task)
                NavigationLink {
                    ModelTaskView(task: task)
                } label: {
                    NavigationRow(task.title, subtitle: SmartDebug.tuning.off.contains(task) ? "Spenta: decidono le regole" : isChanged ? "Cambiata" : task.detail,
                                  icon: task.icon, tint: isChanged ? Theme.primary : Theme.onSurfaceVariant)
                }
                .buttonStyle(.listRow)
            }
        }
    }

    private var actions: some View {
        ListGroup("Azioni", footer: "Le risposte avute con le domande di serie restano da parte: ripristinandole BCW non deve chiedere tutto di nuovo.") {
            ButtonRow("Rileggi tutto", icon: "refresh", subtitle: "Rifà le domande con ciò che hai cambiato") {
                model.smart.askAgain()
                host?.showToast(model.smart.canWrite ? "Il modello rilegge agenda e voti" : "Nessun modello al lavoro", icon: "refresh")
            }
            ModelQuestionsLink()
            if !SmartDebug.tuning.isDefault {
                ButtonRow("Ripristina domande e parametri", icon: "arrowUturn", destructive: true) {
                    withAnimation(Motion.spatial) { SmartDebug.reset() }
                    model.smart.refresh()
                    host?.showToast("Tutto come di serie")
                }
            }
        }
    }
}

// MARK: - Valori

private extension SmartValue {
    func text(_ number: Int) -> String {
        switch self {
        case .temperature, .topP: (Double(number) / 10).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "it_IT")))
        case .idle: "\(number) s"
        default: "\(number)"
        }
    }

    var hint: String? {
        switch self {
        case .temperature: "Quanto si allontana dalla risposta più probabile"
        case .topK: "Tra quante parole sceglie"
        case .topP: "Vale per Gemma e il servizio online"
        case .contextSize: "Domanda e risposta insieme, in token"
        case .idle: "Dopo l'ultima domanda"
        case .pastDays, .phraseDays, .testDays: "Contando da oggi"
        default: nil
        }
    }
}

/// Un numero con il valore di serie accanto quando è cambiato.
private struct NumberRow: View {
    let title: String
    let hint: String?
    @Binding var number: Int
    let defaultValue: Int
    let range: ClosedRange<Int>
    let step: Int
    var text: (Int) -> String = { "\($0)" }

    var body: some View {
        StepperRow(title: title, subtitle: number == defaultValue ? hint : "Di serie \(text(defaultValue))", value: $number, range: range, step: step, format: text)
    }
}

private struct ValueNumberRow: View {
    let value: SmartValue

    var body: some View {
        NumberRow(title: value.title, hint: value.hint, number: Binding { SmartDebug.tuning[value] } set: { SmartDebug.set($0, for: value) },
                  defaultValue: value.defaultValue, range: value.range, step: value.step, text: { value.text($0) })
    }
}

private struct ValuesGroup: View {
    let title: String
    let footer: String
    let values: [SmartValue]

    var body: some View {
        ListGroup(title, footer: footer) {
            ForEach(values) { ValueNumberRow(value: $0) }
        }
    }
}

// MARK: - Prove

/// Fa una domanda e tiene la risposta.
@Observable
private final class Asker {
    /// Una riga della prova e ciò che BCW ne ha capito.
    typealias Understood = (text: String, meaning: String)

    struct Answer {
        let text: String?
        let error: String?
        let duration: TimeInterval
        let understood: [Understood]
    }

    private(set) var isWorking = false
    private(set) var answer: Answer?

    func ask(_ smart: SmartAssistant, _ task: SmartTask?, _ prompt: String, maximumTokens: Int, read: @escaping (String) -> [Understood] = { _ in [] }) {
        isWorking = true
        Task {
            let start = Date.now
            let answer: Answer
            do {
                let text = try await smart.ask(task, prompt: prompt, maximumTokens: maximumTokens)
                answer = Answer(text: text, error: nil, duration: -start.timeIntervalSinceNow, understood: read(text))
            } catch {
                answer = Answer(text: nil, error: error.localizedDescription, duration: -start.timeIntervalSinceNow, understood: [])
            }
            withAnimation(Motion.spatial) {
                self.answer = answer
                isWorking = false
            }
        }
    }
}

private struct SmallLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.m3(13, weight: 600))
            .foregroundStyle(Theme.onSurfaceVariant)
    }
}

/// Domande e risposte così come sono, a capo comprese.
private struct RawText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.mono(13))
            .foregroundStyle(Theme.ink)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct CopyButton: View {
    var title = "Copia"
    let text: String
    @Environment(OverlayHost.self) private var host: OverlayHost?

    var body: some View {
        Button(title) {
            Platform.copy(text)
            host?.showToast("Copiato", icon: "copy")
        }
        .buttonStyle(.m3(.text, size: .s))
    }
}

private struct AnswerView: View {
    let answer: Asker.Answer

    var body: some View {
        SegmentCell {
            VStack(alignment: .leading, spacing: 8) {
                if let text = answer.text {
                    if !answer.understood.isEmpty {
                        SmallLabel(text: "BCW ha capito")
                        ForEach(answer.understood.indices, id: \.self) { index in
                            VStack(alignment: .leading, spacing: 0) {
                                Text(answer.understood[index].text)
                                    .font(.m3(13))
                                    .foregroundStyle(Theme.onSurfaceVariant)
                                    .lineLimit(2)
                                Text(answer.understood[index].meaning)
                                    .font(.m3(15, weight: 550))
                                    .foregroundStyle(Theme.ink)
                            }
                        }
                    }
                    SmallLabel(text: "Risposta in \(seconds(answer.duration))")
                    RawText(text: text)
                    CopyButton(text: text)
                } else {
                    Text(answer.error ?? "")
                        .font(.m3(14))
                        .foregroundStyle(Theme.error)
                }
            }
        }
    }
}

/// Testo su più righe dentro una voce di una lista.
private struct TextArea: View {
    let prompt: String
    @Binding var text: String
    var isWrong = false
    @FocusState private var isFocused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.radii.m, style: .continuous)
        TextField(prompt, text: $text, axis: .vertical)
            .textFieldStyle(.plain)
            .font(.m3(14))
            .foregroundStyle(Theme.ink)
            .autocorrectionDisabled()
            .focused($isFocused)
            .padding(12)
            .background(Theme.surfaceContainerHighest, in: shape)
            .overlay(shape.strokeBorder(isWrong ? Theme.error : Theme.primary, lineWidth: isWrong || isFocused ? 2 : 0))
            .animation(Motion.effects, value: isFocused)
    }
}

private struct FreeQuestion: View {
    @Environment(AppModel.self) private var model
    @State private var asker = Asker()
    @State private var text = ""

    var body: some View {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        ListGroup("Domanda libera", footer: "Va al modello così com'è, senza i tuoi dati. La risposta si ferma a 256 token.") {
            SegmentCell {
                VStack(alignment: .leading, spacing: 8) {
                    TextArea(prompt: "Domanda", text: $text)
                    Button(asker.isWorking ? "Aspetto la risposta…" : "Chiedi") {
                        Platform.dismissKeyboard()
                        asker.ask(model.smart, nil, question, maximumTokens: 256)
                    }
                    .buttonStyle(.m3(.filled, size: .s))
                    .disabled(asker.isWorking || question.isEmpty)
                }
            }
            if let answer = asker.answer { AnswerView(answer: answer) }
        }
    }
}

// MARK: - Una domanda

private struct ModelTaskView: View {
    let task: SmartTask

    /// Che cosa finisce in ogni posto tra graffe.
    private static let slots = [
        "{avvisi}": "I testi degli avvisi, numerati",
        "{giorno}": "Il giorno della settimana",
        "{materie}": "I nomi delle materie",
        "{ore}": "Per ogni ora, quante settimane c'è stata ogni materia",
        "{titolo}": "Il titolo della comunicazione",
        "{frasi}": "Solo le frasi con una data, numerate",
        "{materia}": "La materia della prossima verifica",
        "{argomento}": "L'argomento della prossima verifica",
        "{prove}": "Gli argomenti delle prove già fatte, mai i voti",
        "{ricerca}": "Le parole cercate",
    ]

    var body: some View {
        ModelDebugPage(title: task.title) {
            toggle
            prompt
            seen
            limits
            if task == .timetable { TimetableTrial() } else { TextTrial(task: task) }
        }
    }

    private var toggle: some View {
        let isOn = !SmartDebug.tuning.off.contains(task)
        return ListGroup(footer: "\(task.detail).") {
            ToggleRow("Chiedi al modello", subtitle: isOn ? nil : "Decidono solo le regole", icon: task.icon,
                      isOn: Binding { !SmartDebug.tuning.off.contains(task) } set: { SmartDebug.set(isOn: $0, for: task) })
            if SmartDebug.isChanged(task) {
                ButtonRow("Ripristina questa domanda", icon: "arrowUturn") { withAnimation(Motion.spatial) { SmartDebug.restore(task) } }
            }
        }
    }

    private var prompt: some View {
        let prompt = SmartDebug.tuning.prompt(task)
        let missing = task.slots.filter { !prompt.contains($0) }
        return ListGroup("Prompt", footer: "Le parole tra graffe sono il posto dei dati. BCW capisce solo risposte nel formato chiesto qui.") {
            SegmentCell {
                VStack(alignment: .leading, spacing: 8) {
                    TextArea(prompt: "Prompt", text: Binding { SmartDebug.tuning.prompt(task) } set: { SmartDebug.set($0, for: task) }, isWrong: !missing.isEmpty)
                    if !missing.isEmpty {
                        Text("Manca \(missing.joined(separator: " e ")): il modello non vede quei dati.")
                            .font(.m3(13))
                            .foregroundStyle(Theme.error)
                    }
                    if prompt != task.prompt {
                        Button("Torna al prompt di serie") { SmartDebug.set(task.prompt, for: task) }
                            .buttonStyle(.m3(.text, size: .s))
                    }
                }
            }
        }
    }

    private var seen: some View {
        let details = SmartDetail.allCases.filter { $0.task == task }
        return ListGroup("Cosa vede il modello", footer: "Mai i voti né i dati dell'account."
                         + (details.contains(where: \.isLocal) ? " Materia, docente e giorno vanno solo a un modello sul dispositivo, mai al servizio online." : "")) {
            ForEach(task.slots, id: \.self) { slot in
                ListRow(Self.slots[slot] ?? slot, subtitle: slot) { FormIcon("eye") } trailing: { EmptyView() }
            }
            ForEach(details) { detail in
                ToggleRow(detail.title, icon: SmartDebug.tuning.shows(detail) ? "eye" : "eyeOff",
                          isOn: Binding { SmartDebug.tuning.shows(detail) } set: { SmartDebug.set($0, for: detail) })
            }
        }
    }

    private var limits: some View {
        ListGroup("Limiti", footer: "Una risposta troppo lunga si interrompe.") {
            ForEach(SmartValue.allCases.filter { $0.tasks.contains(task) }) { ValueNumberRow(value: $0) }
            NumberRow(title: "Risposta al massimo", hint: "In token", number: Binding { SmartDebug.tuning.maximumTokens(task) } set: { SmartDebug.set(maximumTokens: $0, for: task) },
                      defaultValue: task.maximumTokens, range: 20...1000, step: 20)
        }
    }
}

/// Una prova con i testi scritti a mano, d'esempio o presi dal registro.
private struct Trial {
    let label: String
    let example: String
    var register: ((AppModel) -> [String])?
    let prompt: ([String]) -> String
    let read: (_ answer: String, _ lines: [String]) -> [Asker.Understood]

    init(_ task: SmartTask) {
        func nearest(_ events: [AgendaEvent]) -> ArraySlice<AgendaEvent> {
            events.sorted { abs($0.localDay - .today) < abs($1.localDay - .today) }.prefix(SmartDebug.tuning[.batch])
        }
        switch task {
        case .events:
            label = "Un avviso per riga"
            example = "Verifica di storia sul Risorgimento\nSentirò chi manca sul capitolo 4\nPortare il modulo firmato per la gita"
            register = { model in
                nearest(model.registerAgenda).sorted { $0.localDay < $1.localDay }.map { SmartPrompts.event($0, isRemote: model.smart.generator?.isRemote == true) }
            }
            prompt = { SmartPrompts.classify($0) }
            read = { answer, lines in
                let kinds = SmartPrompts.readClasses(answer, count: lines.count)
                return lines.enumerated().map { ($1, kinds[$0].map { Self.name($0) } ?? "Non capito: decidono le regole") }
            }
        case .phrases:
            label = "Un evento per riga"
            example = "INCONTRO ESPERTO SICUREZZA STRADALE\nFoto annuario palestra"
            register = { model in nearest(model.registerAgenda.filter { $0.kind == .event && !$0.notes.isEmpty }).map(\.notes) }
            prompt = { SmartPrompts.phrases($0) }
            read = { answer, lines in
                let said = SmartPrompts.readPhrases(answer, notes: lines)
                return lines.enumerated().map { index, line in (line, said[index].flatMap { $0.isEmpty ? nil : $0 } ?? "Scartata: resta il testo dell'avviso") }
            }
        case .subjects:
            label = "Una materia per riga"
            example = "Lingua e cultura greca\nTecnologie e progettazione di sistemi informatici"
            register = { $0.subjects.map(\.registerName) }
            prompt = { SmartPrompts.subjectNames($0) }
            read = { answer, lines in
                let names = SmartPrompts.readSubjectNames(answer, names: lines)
                return lines.enumerated().map { ($1, names[$0] ?? "Scartato: resta il nome lungo") }
            }
        case .notices:
            label = "Il titolo, poi una frase per riga"
            example = "Viaggio di istruzione a Napoli\nIl saldo va versato entro il 12 marzo\nIl ritrovo è il 20 marzo alle 7:30 davanti alla scuola"
            register = { model in
                model.notices.lazy.compactMap { notice -> [String]? in
                    let doubts = NoticeReader.read(title: notice.title, texts: [], published: notice.publishedAt.map { LocalDay($0) } ?? .today).doubts
                    return doubts.isEmpty ? nil : [notice.title] + doubts.map(\.quote)
                }.first ?? []
            }
            prompt = { SmartPrompts.noticeDates(title: $0[0], sentences: Array($0.dropFirst())) }
            read = { answer, lines in
                let actions = SmartPrompts.readNoticeDates(answer, count: lines.count - 1)
                return lines.dropFirst().enumerated().map { ($1, actions[$0]?.title ?? "Nessun promemoria") }
            }
        case .similar:
            label = "Materia, argomento, poi una prova per riga"
            example = "Storia\nLa Seconda guerra mondiale\nIl Risorgimento\nIl fascismo in Italia\nLa Prima guerra mondiale"
            register = { model in
                model.agenda.filter { $0.isActiveTest && $0.localDay >= .today }.sorted { $0.localDay < $1.localDay }.lazy.compactMap { test -> [String]? in
                    let past = model.smart.pastTopics(for: test)
                    guard let topic = TestTopic.of(test.notes), past.count >= 2 else { return nil }
                    return [test.subjectName ?? "", topic] + past.map(\.topic)
                }.first ?? []
            }
            prompt = { SmartPrompts.similar(topic: $0.count > 1 ? $0[1] : "", subject: $0[0], past: Array($0.dropFirst(2))) }
            read = { answer, lines in
                let past = Array(lines.dropFirst(2))
                let near: [Asker.Understood] = SmartPrompts.readNumbers(answer, count: past.count).sorted().map { (past[$0], "Da ripassare") }
                return near.isEmpty ? [(lines.count > 1 ? lines[1] : "", "Nessuna prova vicina")] : near
            }
        case .search, .timetable:
            // L'orario ha la sua prova (`TimetableTrial`).
            label = "Che cosa cerchi"
            example = "treno a vapore"
            prompt = { SmartPrompts.related($0.joined(separator: " ")) }
            read = { answer, lines in
                let query = lines.joined(separator: " ")
                let words = SmartPrompts.readRelated(answer, query: query).joined(separator: ", ")
                return [(query, words.isEmpty ? "Nessuna parola in più" : words)]
            }
        }
    }

    private static func name(_ kind: AgendaEvent.Kind) -> String {
        switch kind {
        case .test: "Verifica"
        case .homework: "Compito"
        case .event: "Evento"
        }
    }
}

private struct TextTrial: View {
    @Environment(AppModel.self) private var model
    @Environment(OverlayHost.self) private var host: OverlayHost?
    let task: SmartTask
    @State private var asker = Asker()
    @State private var text: String

    init(task: SmartTask) {
        self.task = task
        _text = State(initialValue: Trial(task).example)
    }

    var body: some View {
        let trial = Trial(task)
        let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let prompt = lines.isEmpty ? "" : trial.prompt(lines)
        ListGroup("Prova", footer: "Usa il motore al lavoro e ciò che hai cambiato qui sopra, senza toccare i dati di BCW.") {
            SegmentCell {
                VStack(alignment: .leading, spacing: 8) {
                    SmallLabel(text: trial.label)
                    TextArea(prompt: trial.label, text: $text)
                    HStack(spacing: 8) {
                        Button(asker.isWorking ? "Aspetto…" : "Chiedi") {
                            Platform.dismissKeyboard()
                            asker.ask(model.smart, task, prompt, maximumTokens: SmartDebug.tuning.maximumTokens(task)) { trial.read($0, lines) }
                        }
                        .buttonStyle(.m3(.filled, size: .s))
                        .disabled(asker.isWorking || lines.isEmpty)
                        if let register = trial.register {
                            Button("Prendi dal registro") { take(register(model)) }
                                .buttonStyle(.m3(.text, size: .s))
                        }
                    }
                }
            }
            FullPrompt(prompt: prompt)
            if let answer = asker.answer { AnswerView(answer: answer) }
        }
    }

    private func take(_ texts: [String]) {
        // Un testo su più righe sarebbe più di un avviso.
        let found = texts.map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }.filter { !$0.isEmpty }
        if found.isEmpty { host?.showToast("Nel registro non c'è niente di adatto", icon: "info") } else { text = found.joined(separator: "\n") }
    }
}

/// La domanda come arriva al modello, con i dati al loro posto.
private struct FullPrompt: View {
    let prompt: String
    @State private var isOpen = false

    var body: some View {
        SegmentCell {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    withAnimation(Motion.spatial) { isOpen.toggle() }
                } label: {
                    HStack(spacing: 12) {
                        Text("Domanda completa")
                            .font(.m3(16, weight: 500))
                            .foregroundStyle(Theme.ink)
                        Spacer(minLength: 0)
                        Text("\(prompt.count) lettere")
                            .font(.m3(14))
                            .foregroundStyle(Theme.onSurfaceVariant)
                        Chevron(collapsed: !isOpen)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(HeaderButtonStyle())
                CollapsibleContent(isExpanded: isOpen, spacing: 8) {
                    VStack(alignment: .leading, spacing: 8) {
                        RawText(text: prompt)
                        CopyButton(text: prompt)
                    }
                }
            }
        }
    }
}

/// L'orario di un giorno, dalle lezioni già scaricate.
private struct TimetableTrial: View {
    @Environment(AppModel.self) private var model
    @State private var asker = Asker()
    @State private var evidence: TimetableEvidence?
    @State private var weekday = 1
    @State private var isLoading = false

    var body: some View {
        let lessons = model.lessonsByDay.values.flatMap(\.self)
        let days = evidence?.weekdays ?? []
        ListGroup("Prova", footer: "Con le lezioni già scaricate; il generatore dell'orario ne scarica molte di più. Le ore che mancano, o poco credibili, le decidono le regole.") {
            ButtonRow(isLoading ? "Scarico le lezioni…" : "Scarica le ultime 8 settimane", icon: "download", subtitle: "\(lessons.count) lezioni pronte") {
                isLoading = true
                Task {
                    await model.ensureLessons(from: Date().adding(days: -56), to: Date())
                    isLoading = false
                }
            }
            .disabled(isLoading)
            if let evidence, let day = days.contains(weekday) ? weekday : days.first {
                let prompt = evidence.prompt(day)
                SelectRow("Giorno", icon: "calendarDay", selection: Binding { day } set: { weekday = $0 }, options: days.map { ($0, Weekday.name($0), nil) })
                ButtonRow(asker.isWorking ? "Aspetto la risposta…" : "Chiedi", icon: "send") {
                    let names = Dictionary(lessons.map { (TimetableSubject($0), $0.subjectName) }) { first, _ in first }
                    asker.ask(model.smart, .timetable, prompt, maximumTokens: SmartDebug.tuning.maximumTokens(.timetable)) { answer in
                        evidence.choices(day, answer: answer).sorted { $0.key.hour < $1.key.hour }.map { slot, subjects in
                            ("\(slot.hour)ª ora", subjects.isEmpty ? "Nessuna lezione" : subjects.map { names[$0] ?? $0.name }.joined(separator: " e "))
                        }
                    }
                }
                .disabled(asker.isWorking)
                FullPrompt(prompt: prompt)
                if let answer = asker.answer { AnswerView(answer: answer) }
            }
        }
        // Come nel generatore: le lezioni con la materia vera di ogni ora.
        .task(id: lessons.count) {
            evidence = lessons.isEmpty ? nil : TimetableEvidence(EffectiveSubjects.resolve(lessons, subjects: model.subjects))
        }
    }
}

// MARK: - Ultime domande

private struct ModelQuestionsView: View {
    var body: some View {
        let questions = SmartDebug.questions
        ModelDebugPage(title: "Ultime domande") {
            ListGroup(footer: "Solo in memoria, finché BCW resta aperta: dentro ci sono i testi del tuo registro.") {
                ButtonRow("Svuota", icon: "trash", subtitle: subtitle(questions.count)) { withAnimation(Motion.spatial) { SmartDebug.clearQuestions() } }
                    .disabled(questions.isEmpty)
            }
            if !questions.isEmpty {
                ListGroup { ForEach(questions) { QuestionRow(question: $0) } }
            }
        }
    }

    private func subtitle(_ count: Int) -> String {
        switch count {
        case 0: DebugOverrides.shared.menuVisible ? "Nessuna domanda finora" : "Si raccolgono con il menu di debug visibile"
        case 1: "Una domanda"
        default: "\(count) domande"
        }
    }
}

private struct QuestionRow: View {
    @Environment(AppModel.self) private var model
    let question: SmartDebug.Question
    @State private var isOpen = false

    var body: some View {
        SegmentCell {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    withAnimation(Motion.spatial) { isOpen.toggle() }
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(question.task?.title ?? "Domanda libera")
                                .font(.m3(16, weight: 500))
                                .foregroundStyle(Theme.ink)
                            Text("\(TimeOfDay.string(TimeOfDay.minutes(of: question.date))) · \(model.smart.engineName(question.engine)) · \(seconds(question.duration))")
                                .font(.m3(14))
                                .foregroundStyle(Theme.onSurfaceVariant)
                            if let error = question.error {
                                Text(error)
                                    .font(.m3(14))
                                    .foregroundStyle(Theme.error)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .multilineTextAlignment(.leading)
                        Chevron(collapsed: !isOpen)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(HeaderButtonStyle())
                CollapsibleContent(isExpanded: isOpen, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        if let answer = question.answer {
                            SmallLabel(text: "Risposta")
                            RawText(text: answer)
                        }
                        SmallLabel(text: "Domanda")
                        RawText(text: question.prompt)
                        CopyButton(title: "Copia tutto", text: "\(question.prompt)\n\n---\n\(question.answer ?? question.error ?? "")")
                    }
                }
            }
        }
    }
}
#endif
