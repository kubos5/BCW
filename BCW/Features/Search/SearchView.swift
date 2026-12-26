import SwiftUI

/// Ricerca globale su compiti, voti, lezioni, comunicazioni, materiale e note. Capisce le frasi (`SmartQuery`, 4.2): ciò
/// che ha capito sta nei chip in cima ai risultati, che si tolgono con un tocco.
struct SearchView: View {
    static let prompt = "Compiti, voti, altro…"

    @Environment(AppModel.self) private var model
    /// Testo cercato (appartiene a chi mostra la pagina).
    @Binding var query: String
    /// Aperta dalla barra di ricerca della Dashboard (senza Liquid Glass): sta nella pila della
    /// Dashboard e il campo è nella barra in alto.
    var embedded = false

    @FocusState private var fieldFocused: Bool
    @Environment(\.windowClass) private var windowClass
    @Environment(\.phoneLandscape) private var phoneLandscape
    /// Il registro pronto per la ricerca: si rifà solo quando cambiano i dati.
    @State private var index: SearchIndex?
    @State private var isLoadingLessons = false
    @State private var related: RelatedSearch?
    /// La frase per cui l'utente ha chiesto la ricerca per significato al servizio online.
    @State private var requested = ""
    @State private var opener = DidacticOpener()

    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }
    /// Sull'iPad largo e sull'iPhone in orizzontale i gruppi di risultati stanno in colonne (come la versione web).
    private var usesColumns: Bool { windowClass == .regular || phoneLandscape }

    var body: some View {
        if embedded {
            page
        } else {
            PlatformNavigationStack { page }
        }
    }

    private var page: some View {
        let text = trimmed
        let isSmart = model.preferences.uses(.search)
        let search = text.isEmpty ? nil : index.map { isSmart ? $0.parse(text) : .plain(text) }
        let meaning = MeaningRequest(mode: model.smart.meaningSearch, search: search, text: text, requested: requested)
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Sull'iPad largo il campo è nella barra superiore della finestra.
                if !ThemeStore.shared.liquidGlass && !embedded && windowClass == .compact {
                    PageLargeTitle()
                        .padding(.bottom, -4)
                    M3SearchBar(text: $query, prompt: Self.prompt, focus: $fieldFocused)
                        .padding(.bottom, 4)
                }
                if let error = opener.error { StatusBanner(message: error, icon: "alertTriangle") }
                if text.isEmpty {
                    suggestions(isSmart: isSmart)
                } else if let index, let search {
                    results(Results(index: index, search: search, related: related), search: search, meaning: meaning)
                }
            }
            .pagePadding()
            .padding(.top, embedded ? 4 : 0)
            .padding(.bottom, 32)
            // Sull'iPad largo i suggerimenti sono più stretti della pagina: senza, l'intera pagina si
            // stringeva attorno a loro e ai lati restava lo sfondo bianco di sistema (verificato).
            .frame(maxWidth: usesColumns ? .infinity : nil, alignment: .leading)
            .animation(Motion.spatial, value: text.isEmpty)
        }
        .tracksPageScroll()
        .scrollDismissesKeyboard(.immediately)
        .themedBackground()
        .modifier(SearchChrome(query: $query, embedded: embedded, focus: $fieldFocused))
        .opensDidactics(with: opener)
        .task { if model.didactics.isEmpty { await model.loadDidactics() } }
        .task(id: SearchData(model)) {
            let index = await model.searchIndex()
            if !Task.isCancelled { self.index = index }
        }
        .task(id: LessonsRequest(text: text, isWanted: isSmart && text.count >= 4 && search?.wantsLessons == true)) {
            await loadLessons(isWanted: isSmart && text.count >= 4 && search?.wantsLessons == true)
        }
        .task(id: RelatedRequest(search: meaning.isActive ? search : nil, index: index.map(ObjectIdentifier.init), isWaiting: isLoadingLessons)) {
            await searchMeaning(meaning.isActive ? search : nil, text: text, waits: meaning.mode == .automatic)
        }
    }

    // MARK: Dati

    /// Gli argomenti delle lezioni si scaricano solo se servono, quando si smette di scrivere.
    private func loadLessons(isWanted: Bool) async {
        guard isWanted, !model.hasAllLessons else { return }
        try? await Task.sleep(for: .milliseconds(600))
        guard !Task.isCancelled else { return }
        isLoadingLessons = true
        await model.loadYearLessons()
        isLoadingLessons = false
    }

    /// La ricerca per significato si aggiunge a quella per parole. Con un modello sul dispositivo parte da sola quando si
    /// smette di scrivere, altrimenti la chiede l'utente.
    private func searchMeaning(_ search: SmartQuery?, text: String, waits: Bool) async {
        guard let search, let index else {
            related = nil
            return
        }
        if related?.query != text { related = RelatedSearch(query: text) }
        // Le lezioni che stanno arrivando cambierebbero i risultati: si aspettano.
        guard !isLoadingLessons else { return }
        do {
            if waits { try await Task.sleep(for: .milliseconds(900)) }
            related?.isWorking = true
            let docs = try await model.smart.related(to: search, in: index)
            try Task.checkCancellation()
            related = RelatedSearch(query: text, docs: docs, isWorking: false)
        } catch is CancellationError {
            // Ne è già partita un'altra.
        } catch {
            guard !Task.isCancelled else { return }
            related = RelatedSearch(query: text, docs: related?.docs ?? [], isWorking: false, error: error.localizedDescription)
        }
    }

    // MARK: Prima di scrivere

    /// Scorciatoie per tipo, frasi d'esempio e suggerimenti dalle materie.
    private func suggestions(isSmart: Bool) -> some View {
        let kinds = isSmart
            ? [("Verifiche", "test"), ("Interrogazioni", "person"), ("Compiti", "book"), ("Comunicazioni", "megaphone")]
            : [("Verifica", "test"), ("Interrogazione", "person"), ("Compiti", "book"), ("Comunicazione", "megaphone")]
        return VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 0) {
                ListHeader("Cerca per tipo")
                FlowLayout(spacing: 8) {
                    ForEach(kinds, id: \.0) { item in
                        Button {
                            query = item.0
                            fieldFocused = true
                        } label: {
                            Label { Text(item.0) } icon: { Icon(item.1, size: 18) }
                                .labelStyle(M3ButtonLabelStyle(iconSize: 18))
                                .font(.m3(14, weight: 600))
                                .padding(.leading, 12)
                                .padding(.trailing, 16)
                                .frame(height: 40)
                        }
                        .buttonStyle(.m3(.tonal, size: .s))
                    }
                }
                .padding(.horizontal, 4)
            }
            if isSmart {
                ListGroup("Prova a scrivere") {
                    ForEach(examples, id: \.self) { example in
                        Button {
                            query = example
                            Platform.dismissKeyboard()
                        } label: {
                            ListRow(example) { FormIcon("search") } trailing: { EmptyView() }
                        }
                        .buttonStyle(.listRow)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                ListHeader("Materie")
                FlowChips(items: Array(Set(model.grades.map(\.subjectName))).sorted().prefix(10).map { $0 }) {
                    query = $0
                    fieldFocused = true
                }
                .padding(.horizontal, 4)
            }
        }
    }

    /// Frasi che rispondono qualcosa: la materia è quella della prossima verifica.
    private var examples: [String] {
        let next = model.agenda.filter { $0.isActiveTest && $0.localDay >= .today && $0.subjectName != nil }.min { $0.begin < $1.begin }
        let subject = next?.subjectName ?? model.subjects.first?.name
        let lastMonth = CVDate.calendar.date(byAdding: .month, value: -1, to: Date())
        return [
            subject.map { "Verifiche di \(SubjectNames.inSentence($0))" },
            "Voti sotto il 6",
            "Compiti della prossima settimana",
            lastMonth.map { "Lezioni di \($0.it("MMMM"))" },
        ].compactMap(\.self)
    }

    // MARK: Risultati

    @ViewBuilder
    private func results(_ results: Results, search: SmartQuery, meaning: MeaningRequest) -> some View {
        understood(search)
        if results.isEmpty {
            if isLoadingLessons {
                LoadingCard(text: "Cerco negli argomenti delle lezioni…")
            } else if related?.isWorking != true {
                EmptyState("Nessun risultato per \"\(trimmed)\"", icon: "search", description: emptyHint(search, meaning: meaning))
            }
        } else {
            if results.isLoose {
                StatusBanner(message: "Niente risponde a tutta la frase: ecco dove compaiono le parole.", icon: "search")
            }
            if usesColumns {
                AdaptiveColumns(minimum: phoneLandscape ? 300 : 360, spacing: 20) { groups(results) }
            } else {
                groups(results)
            }
            if isLoadingLessons { LoadingCard(text: "Cerco negli argomenti delle lezioni…") }
        }
        if !isLoadingLessons { meaningStatus(results, meaning: meaning) }
    }

    private func emptyHint(_ search: SmartQuery, meaning: MeaningRequest) -> String {
        if meaning.canSearch { return "Prova con altre parole." }
        return search.terms.isEmpty ? "Controlla l'ortografia o prova con un'altra ricerca." : "Prova a togliere uno dei filtri qui sopra."
    }

    /// Ciò che BCW ha capito della frase.
    @ViewBuilder
    private func understood(_ search: SmartQuery) -> some View {
        if search.isCorrected || !search.terms.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if search.isCorrected {
                    Text("Risultati per \"\(search.text.trimmingCharacters(in: .whitespaces))\"")
                        .font(.m3(14))
                        .foregroundStyle(Theme.secondaryInk)
                }
                if !search.terms.isEmpty {
                    FlowLayout(spacing: 8) {
                        ForEach(search.terms) { term in
                            FilterChip(title: term.label, icon: term.icon, isSelected: true, trailingIcon: "x") {
                                query = search.removing(term)
                            }
                            .accessibilityHint("Toglie il filtro")
                        }
                    }
                }
            }
            .padding(.horizontal, 4)
        }
    }

    @ViewBuilder
    private func groups(_ results: Results) -> some View {
        ForEach(results.groups) { group in
            SearchGroup(title: group.title, docs: group.docs, opener: opener)
                // Con altri risultati il gruppo torna chiuso.
                .id("\(group.title) \(group.docs.count)")
        }
        if !results.related.isEmpty {
            SearchGroup(title: results.groups.isEmpty ? "Per significato" : "Potrebbero c'entrare", docs: results.related, opener: opener)
        }
    }

    /// A che punto è la ricerca per significato.
    @ViewBuilder
    private func meaningStatus(_ results: Results, meaning: MeaningRequest) -> some View {
        if let related {
            if let error = related.error {
                StatusBanner(message: error, icon: "info")
            } else if related.isWorking {
                LoadingCard(text: "Cerco anche per significato…")
            } else if meaning.mode == .onRequest, results.related.isEmpty {
                StatusBanner(message: "Per significato non c'è altro.", icon: "search")
            }
        } else if meaning.mode == .onRequest, meaning.canSearch {
            ListGroup {
                ButtonRow("Cerca anche per significato", icon: "sparkles", subtitle: "Manda a \(model.smart.cloud.host) solo le parole cercate") {
                    requested = trimmed
                    Platform.dismissKeyboard()
                }
            }
        }
    }
}

// MARK: - Dati della ricerca

/// I dati del registro da cui dipende l'indice. I confronti tra elenchi non cambiati costano nulla: hanno la stessa memoria.
private struct SearchData: Equatable {
    let agenda: [AgendaEvent]
    let grades: [Grade]
    let notices: [Notice]
    let notes: [DisciplinaryNote]
    let didactics: [DidacticTeacher]
    let lessons: [String: [Lesson]]
    let absences: [AbsenceEvent]
    let subjects: [Subject]

    init(_ model: AppModel) {
        agenda = model.agenda
        grades = model.grades
        notices = model.notices
        notes = model.notes
        didactics = model.didactics
        lessons = model.lessonsByDay
        absences = model.absences
        subjects = model.subjects
    }
}

private struct LessonsRequest: Equatable {
    let text: String
    let isWanted: Bool
}

private struct RelatedRequest: Equatable {
    let search: SmartQuery?
    let index: ObjectIdentifier?
    let isWaiting: Bool
}

/// Se e come si cerca per significato ciò che è scritto.
private struct MeaningRequest {
    let mode: MeaningSearch
    /// C'è qualcosa da cercare, oltre ai filtri.
    let canSearch: Bool
    let isActive: Bool

    init(mode: MeaningSearch, search: SmartQuery?, text: String, requested: String) {
        self.mode = mode
        canSearch = mode != .off && (search?.meaning.count ?? 0) >= 3
        isActive = canSearch && (mode == .automatic || requested == text)
    }
}

/// Ciò che ha trovato la ricerca per significato della frase `query`.
private struct RelatedSearch {
    let query: String
    var docs: [SearchDoc] = []
    var isWorking = true
    var error: String?
}

private extension SmartQuery {
    var wantsLessons: Bool { kinds.contains(.lessons) || (kinds.isEmpty && !words.isEmpty) }
}

/// Risultati della ricerca, calcolati una volta per aggiornamento (a ogni lettera digitata).
private struct Results {
    struct Group: Identifiable {
        let title: String
        let docs: [SearchDoc]
        var id: String { title }
    }

    let groups: [Group]
    /// Trovati solo per significato.
    let related: [SearchDoc]
    /// Niente risponde a tutta la frase: le stesse parole, ovunque siano.
    let isLoose: Bool

    var isEmpty: Bool { groups.isEmpty && related.isEmpty }

    init(index: SearchIndex, search: SmartQuery, related: RelatedSearch?) {
        let exact = index.search(search)
        let loose = exact.isEmpty && search.hasFilters ? index.search(search.loose) : []
        isLoose = !loose.isEmpty
        let found = isLoose ? loose : exact
        // Il titolo dice cosa si è cercato: "Verifiche", o "Agenda" se c'è di tutto.
        let agenda = found.filter { $0.kind <= .events }
        var groups: [Group] = []
        if agenda.count == 1 {
            groups.append(Group(title: agenda[0].kind.title, docs: agenda[0].docs))
        } else if !agenda.isEmpty {
            groups.append(Group(title: "Agenda", docs: index.sorted(agenda.flatMap(\.docs), for: search)))
        }
        groups += found.filter { $0.kind > .events }.map { Group(title: $0.kind.title, docs: $0.docs) }
        self.groups = groups
        let shown = Set(found.flatMap(\.docs).map(\.id))
        self.related = related?.docs.filter { !shown.contains($0.id) } ?? []
    }
}

// MARK: - Gruppi

/// I risultati di un tipo, ognuno nella sua riga.
private struct SearchGroup: View {
    /// Quanti se ne vedono prima di "Mostra tutti".
    private static let limit = 10

    @Environment(AppModel.self) private var model
    let title: String
    let docs: [SearchDoc]
    let opener: DidacticOpener
    @State private var showsAll = false

    var body: some View {
        ListGroup(docs.count > Self.limit ? "\(title) · \(docs.count)" : title) {
            ForEach(showsAll ? docs : Array(docs.prefix(Self.limit))) { doc in row(doc) }
            if docs.count > Self.limit {
                ButtonRow(showsAll ? "Mostra meno" : "Mostra tutti (\(docs.count))", icon: showsAll ? "chevronUp" : "chevronDown") {
                    withAnimation(Motion.spatial) { showsAll.toggle() }
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ doc: SearchDoc) -> some View {
        switch doc.item {
        case .event(let event):
            SegmentCell {
                AgendaEventRow(event: event, showsDate: true)
                    .equatable()
            }
        case .grade(let grade):
            HStack(spacing: 14) {
                GradeBadge(grade: grade, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    SubjectTag(name: grade.subjectName, id: grade.subjectId)
                    caption("\(grade.kind) · \(grade.date.shortDay)\(grade.notes.map { " · \($0)" } ?? "")")
                        .lineLimit(2)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        case .lesson(let lesson):
            VStack(alignment: .leading, spacing: 4) {
                SubjectTag(name: lesson.subjectName, id: lesson.subjectId)
                Text(lesson.topic)
                    .font(.m3(15))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                caption([lesson.date.relativeDayName, lesson.authorName].filter { !$0.isEmpty }.joined(separator: " · "))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        case .notice(let notice):
            NavigationLink {
                NoticeDetailView(notice: notice)
                    .themedBackground()
                    .pageChrome("", style: .inline)
            } label: {
                NavigationRow(notice.title, subtitle: [notice.category, notice.publishedAt?.shortDay].compactMap(\.self).joined(separator: " · "),
                              icon: "megaphone", tint: Theme.primary)
            }
            .buttonStyle(.listRow)
        case let .file(content, folder, teacher):
            Button { opener.open(content, model: model) } label: {
                ListRow(content.name, subtitle: "\(teacher) · \(folder)") {
                    IconBadge(icon: content.icon, tint: Theme.tertiary, size: 40)
                } trailing: {
                    if opener.opening == content.id { InlineProgress() }
                }
            }
            .buttonStyle(.listRow)
        case .note(let note):
            ListRow(note.text, subtitle: "\(note.category.singular) · \(note.date.shortDay)") {
                IconBadge(icon: "messageAlert", tint: Theme.poor, size: 40)
            } trailing: {
                EmptyView()
            }
        case .absence(let absence):
            NavigationLink {
                AbsencesView()
            } label: {
                NavigationRow(absence.kind.title, subtitle: [absence.date.shortDayWithYear, absence.justificationReason].compactMap(\.self).joined(separator: " · "),
                              icon: absence.kind.icon, tint: Theme.secondary)
            }
            .buttonStyle(.listRow)
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.m3(13))
            .foregroundStyle(Theme.secondaryInk)
    }
}

/// Barra della ricerca. Con Liquid Glass il campo è quello di sistema (nella barra delle schede);
/// nella Dashboard (Material) il campo è la barra di ricerca sospesa della Dashboard; altrimenti il
/// titolo con il campo nel contenuto.
private struct SearchChrome: ViewModifier {
    @Binding var query: String
    let embedded: Bool
    var focus: FocusState<Bool>.Binding

    func body(content: Content) -> some View {
        if ThemeStore.shared.liquidGlass {
            content
                .pageChrome("Cerca")
                .searchable(text: $query, prompt: SearchView.prompt)
                // Con la tastiera aperta il titolo "Cerca" resta visibile.
                .searchPresentationToolbarBehavior(.avoidHidingContent)
        } else if embedded {
            content
        } else {
            content.pageChrome("Cerca")
        }
    }
}

/// Chip che vanno a capo automaticamente.
struct FlowChips: View {
    let items: [String]
    let onTap: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(items, id: \.self) { item in
                FilterChip(title: item, isSelected: false) { onTap(item) }
            }
        }
    }
}

/// Elementi su più righe, andando a capo quando non ci stanno. Le righe si calcolano allo stesso
/// modo nelle due fasi (dalla larghezza proposta, partendo da 0, con mezzo punto di tolleranza):
/// prima `placeSubviews` usava le coordinate assolute e la larghezza restituita, e con una fila
/// piena al punto l'ultimo elemento saltava tra la riga e una riga a capo durante lo scorrimento.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    /// Posizione di ogni elemento rispetto all'angolo in alto a sinistra, e misura totale.
    private func arrange(_ subviews: Subviews, width: CGFloat) -> (origins: [CGPoint], sizes: [CGSize], size: CGSize) {
        var origins: [CGPoint] = []
        var sizes: [CGSize] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width + 0.5 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            sizes.append(size)
            maxX = max(maxX, x + size.width)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return (origins, sizes, CGSize(width: maxX, height: y + rowHeight))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let layout = arrange(subviews, width: proposal.width ?? bounds.width)
        for (index, view) in subviews.enumerated() {
            let origin = layout.origins[index]
            view.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                       proposal: ProposedViewSize(layout.sizes[index]))
        }
    }
}
