import SwiftUI

/// Ultima pagina: l'account, note e annotazioni, assenze e ritardi, calendario scolastico e impostazioni.
struct MorePage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let unreadNotes = model.notes.filter { !$0.isRead }.count
        let attendance = Attendance(days: model.calendarDays, absences: model.absences)
        let year = SchoolYearProgress(days: model.calendarDays)
        ScrollView {
            VStack(spacing: 8) {
                NavigationLink {
                    WatchAccountsView()
                } label: {
                    AccountCard()
                }
                .buttonStyle(.watchRow)

                WatchListGroup {
                    NavigationLink {
                        NotesView()
                    } label: {
                        MoreRow(icon: "stickyNote", shape: .clover4Leaf, title: "Note e annotazioni",
                                detail: unreadNotes > 0 ? "\(unreadNotes) da leggere" : notesCount)
                    }
                    .buttonStyle(.watchRow)
                    NavigationLink {
                        AbsencesView()
                    } label: {
                        MoreRow(icon: "userClock", shape: .cookie6Sided, title: "Assenze e ritardi",
                                detail: attendance.map { "\($0.absences) \($0.absences == 1 ? "giorno" : "giorni") di assenza" }
                                    ?? absencesCount)
                    }
                    .buttonStyle(.watchRow)
                    NavigationLink {
                        SchoolYearView()
                    } label: {
                        MoreRow(icon: "calendarMonth", shape: .sunny, title: "Calendario scolastico",
                                detail: year.map { "\(Int(($0.progress * 100).rounded()))% dell'anno" })
                    }
                    .buttonStyle(.watchRow)
                }

                WatchListGroup {
                    NavigationLink {
                        WatchSettingsView()
                    } label: {
                        MoreRow(icon: "gear", shape: .circle, title: "Impostazioni", detail: nil)
                    }
                    .buttonStyle(.watchRow)
                }

                RefreshFooter()
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle("Altro")
        .watchPageBackground()
    }

    private var notesCount: String? {
        model.notes.isEmpty ? nil : "\(model.notes.count) in tutto"
    }

    private var absencesCount: String? {
        model.absences.isEmpty ? nil : "\(model.absences.count) in tutto"
    }
}

/// L'account in uso: iniziali, nome e scuola (o l'account BCW).
private struct AccountCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            ShapeBadge(text: initials, shape: .cookie9Sided, fill: Theme.primaryContainer,
                       ink: Theme.onPrimaryContainer, size: 38)
            VStack(alignment: .leading, spacing: 1) {
                WordText(model.displayName.nameCased, size: 14, weight: 650)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                subtitle
                    .font(.m3(11))
                    .foregroundStyle(Theme.secondaryInk)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            if !WatchScreen.isSmall {
                Icon("chevronRight", size: 16)
                    .foregroundStyle(Theme.secondaryInk)
            }
        }
        .watchCard(vertical: 10)
    }

    private var initials: String {
        let words = model.displayName.split(separator: " ").prefix(2)
        let letters = words.compactMap(\.first).map { String($0).uppercased() }.joined()
        return letters.isEmpty ? "?" : letters
    }

    /// Account BCW e nome utente (su due righe se non ci stanno su una), altrimenti scuola o classe.
    private var subtitle: some View {
        let cloud = model.isDemo && AppModel.fakeCloudUser == nil ? nil : model.shownCloudUser
        return PairText(first: cloud == nil ? accountDescription : "Account BCW", second: cloud?.username ?? "")
    }

    private var accountDescription: String {
        if model.isDemo { return "Demo" }
        let count = model.accounts.count
        return count > 1 ? "\(count) account" : (model.classDescription ?? model.activeAccount?.school ?? "Classeviva")
    }
}

/// Riga di una sezione con la sua forma.
private struct MoreRow: View {
    let icon: String
    let shape: MaterialShapeName
    let title: String
    let detail: String?

    var body: some View {
        WatchRow {
            HStack(spacing: 10) {
                ShapeIcon(icon: icon, shape: shape, fill: Theme.secondaryContainer, ink: Theme.onSecondaryContainer, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    WordText(title, size: 14)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                    if let detail {
                        Text(detail)
                            .font(.m3(11))
                            .foregroundStyle(Theme.secondaryInk)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// Ultimo aggiornamento e pulsante per aggiornare.
private struct RefreshFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 6) {
            if let error = model.refreshMessage {
                Text(error)
                    .font(.m3(11))
                    .foregroundStyle(Theme.onErrorContainer)
                    .multilineTextAlignment(.center)
                    .watchCard(Theme.errorContainer, vertical: 9)
            }
            Button {
                Task { await model.refreshAll() }
            } label: {
                if model.isRefreshing {
                    ProgressView().tint(Theme.onSecondaryContainer)
                } else {
                    WatchLabel("Aggiorna", icon: "refresh", size: 16)
                }
            }
            .buttonStyle(.watchTonal)
            .disabled(model.isRefreshing)
            if let updated = model.lastUpdated {
                Text("Aggiornato \(updated.formatted(.relative(presentation: .named).locale(Locale(identifier: "it_IT"))))")
                    .font(.m3(11))
                    .foregroundStyle(Theme.secondaryInk)
            }
        }
        .padding(.top, 4)
    }
}

// MARK: - Note e annotazioni

struct NotesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let notes = model.notes.sorted { $0.date > $1.date }
        ScrollView {
            VStack(spacing: 8) {
                if notes.isEmpty {
                    WatchEmptyState(icon: "stickyNote", title: "Nessuna nota",
                                    message: "Qui compaiono note disciplinari, annotazioni, richiami e sanzioni.",
                                    shape: .clover4Leaf)
                } else {
                    WatchListGroup {
                        ForEach(notes) { note in
                            NavigationLink {
                                NoteDetail(note: note)
                            } label: {
                                WatchRow {
                                    HStack(alignment: .top, spacing: 8) {
                                        ShapeIcon(icon: note.category.icon, shape: .clover4Leaf,
                                                  fill: note.category == .annotation ? Theme.secondaryContainer : Theme.errorContainer,
                                                  ink: note.category == .annotation ? Theme.onSecondaryContainer : Theme.onErrorContainer,
                                                  size: 26)
                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 4) {
                                                Text(note.category.singular)
                                                    .font(.m3(12, weight: 650))
                                                    .foregroundStyle(Theme.secondaryInk)
                                                if !note.isRead {
                                                    Circle().fill(Theme.primary).frame(width: 6, height: 6)
                                                        .accessibilityLabel("Da leggere")
                                                }
                                            }
                                            Text(note.text.isEmpty ? "Tocca per leggere" : note.text)
                                                .font(.m3(13))
                                                .foregroundStyle(Theme.ink)
                                                .lineLimit(3)
                                            Text(WatchDates.short(note.date))
                                                .font(.m3(11))
                                                .foregroundStyle(Theme.secondaryInk)
                                        }
                                    }
                                }
                            }
                            .buttonStyle(.watchRow)
                        }
                    }
                }
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle("Note")
        .watchBackground()
    }
}

struct NoteDetail: View {
    let note: DisciplinaryNote
    @Environment(AppModel.self) private var model

    var body: some View {
        // La nota aggiornata (aprendola Classeviva la segna come letta e a volte manda il testo intero).
        let current = model.notes.first { $0.id == note.id && $0.category == note.category } ?? note
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(current.category.singular)
                        .font(.m3(12, weight: 650))
                        .foregroundStyle(Theme.primary)
                    Text(current.date.longDay)
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                }
                .padding(.horizontal, WatchMetrics.inset)
                Text(current.text.isEmpty ? "Caricamento…" : current.text)
                    .font(.m3(14))
                    .foregroundStyle(Theme.ink)
                    .watchCard()
                if !current.authorName.isEmpty {
                    WatchLabel(current.authorName.nameCased, icon: "person", size: 13)
                        .font(.m3(12))
                        .foregroundStyle(Theme.secondaryInk)
                        .padding(.horizontal, WatchMetrics.inset)
                }
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle(current.category.title)
        .watchBackground()
        .task { await model.readNote(note) }
    }
}

// MARK: - Assenze e ritardi

struct AbsencesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let events = model.absences.sorted { $0.date > $1.date }
        let attendance = Attendance(days: model.calendarDays, absences: model.absences,
                                    customLimit: model.preferences.absenceLimits[model.cacheOwner])
        ScrollView {
            VStack(spacing: 8) {
                if let attendance {
                    AttendanceCard(attendance: attendance)
                }
                CountsGrid(events: model.absences)
                if events.isEmpty {
                    WatchEmptyState(icon: "userClock", title: "Nessuna assenza",
                                    message: "Qui compaiono assenze, ritardi e uscite anticipate.", shape: .cookie6Sided)
                } else {
                    WatchEyebrow("Tutte")
                        .padding(.top, 4)
                    WatchListGroup {
                        ForEach(events) { event in
                            WatchRow {
                                HStack(spacing: 8) {
                                    ShapeBadge(text: event.kind.letter, shape: .cookie6Sided,
                                               fill: event.isJustified ? Theme.secondaryContainer : Theme.errorContainer,
                                               ink: event.isJustified ? Theme.onSecondaryContainer : Theme.onErrorContainer,
                                               size: 28)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(event.kind.title)
                                            .font(.m3(13, weight: 600))
                                            .foregroundStyle(Theme.ink)
                                        Group {
                                            Text(WatchDates.short(event.date))
                                            if !event.detail.isEmpty { Text(event.detail) }
                                        }
                                        .font(.m3(11))
                                        .foregroundStyle(Theme.secondaryInk)
                                        Text(event.isJustified ? "Giustificata" : "Da giustificare")
                                            .font(.m3(11, weight: 600))
                                            .foregroundStyle(event.isJustified ? Theme.secondaryInk : Theme.error)
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle("Assenze")
        .watchBackground()
    }
}

/// Giorni di assenza e quanti se ne possono ancora fare (come nel Calendario scolastico dell'iPhone).
private struct AttendanceCard: View {
    let attendance: Attendance

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(attendance.absences)")
                    .font(.numeral(28))
                    .foregroundStyle(Theme.ink)
                Text(attendance.absences == 1 ? "giorno di assenza" : "giorni di assenza")
                    .font(.m3(12))
                    .foregroundStyle(Theme.secondaryInk)
            }
            if let present = attendance.presentShare {
                WatchProgressBar(progress: present, color: Theme.primary, track: Theme.errorContainer)
                Text("Presente il \(Int((present * 100).rounded()))% dei giorni di lezione")
                    .font(.m3(11))
                    .foregroundStyle(Theme.secondaryInk)
            }
            Text(attendance.remaining >= 0
                 ? "Ancora \(attendance.remaining) su \(attendance.limit) consentite"
                 : "Limite di \(attendance.limit) superato di \(-attendance.remaining)")
                .font(.m3(12, weight: 600))
                .foregroundStyle(attendance.remaining >= 0 ? Theme.ink : Theme.error)
        }
        .watchCard()
    }
}

/// Quante assenze, ritardi e uscite.
private struct CountsGrid: View {
    let events: [AbsenceEvent]

    var body: some View {
        let kinds: [AbsenceEvent.Kind] = [.absence, .late, .earlyExit]
        HStack(spacing: 2) {
            ForEach(Array(kinds.enumerated()), id: \.offset) { index, kind in
                let count = events.filter { kind == .late ? ($0.kind == .late || $0.kind == .shortLate) : $0.kind == kind }.count
                VStack(spacing: 1) {
                    Text("\(count)")
                        .font(.numeral(20))
                        .foregroundStyle(Theme.ink)
                    Text(kind.pluralTitle)
                        .font(.m3(10, weight: 600))
                        .foregroundStyle(Theme.secondaryInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Theme.card, in: UnevenRoundedRectangle(
                    topLeadingRadius: index == 0 ? Theme.radii.li : Theme.radii.xs,
                    bottomLeadingRadius: index == 0 ? Theme.radii.li : Theme.radii.xs,
                    bottomTrailingRadius: index == kinds.count - 1 ? Theme.radii.li : Theme.radii.xs,
                    topTrailingRadius: index == kinds.count - 1 ? Theme.radii.li : Theme.radii.xs,
                    style: .continuous))
            }
        }
    }
}

// MARK: - Calendario scolastico

/// Avanzamento dell'anno scolastico: giorni di lezione passati sul totale.
struct SchoolYearProgress: Equatable {
    let done: Int
    let total: Int
    let first: Date
    let last: Date

    var progress: Double { total > 0 ? Double(done) / Double(total) : 0 }
    var remaining: Int { total - done }

    /// `nil` senza il calendario della scuola.
    init?(days: [CalendarDay], today: Date = Date()) {
        let school = days.filter(\.isSchoolDay).map(\.date).sorted()
        guard let first = school.first, let last = school.last else { return nil }
        let end = today.startOfDay
        done = school.filter { $0.startOfDay < end }.count
        total = school.count
        self.first = first
        self.last = last
    }
}

struct SchoolYearView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let year = SchoolYearProgress(days: model.calendarDays)
        ScrollView {
            VStack(spacing: 8) {
                if let year {
                    ZStack {
                        WatchRing(progress: year.progress, lineWidth: 9)
                        VStack(spacing: 0) {
                            Text("\(Int((year.progress * 100).rounded()))%")
                                .font(.numeral(28))
                                .foregroundStyle(Theme.ink)
                            Text("dell'anno")
                                .font(.m3(11))
                                .foregroundStyle(Theme.secondaryInk)
                        }
                    }
                    .frame(width: 110, height: 110)
                    .accessibilityElement(children: .combine)
                    WatchListGroup {
                        infoRow("Giorni di lezione passati", "\(year.done) su \(year.total)")
                        infoRow("Giorni di lezione rimasti", "\(year.remaining)")
                        infoRow("Primo giorno", year.first.longDay)
                        infoRow("Ultimo giorno", year.last.longDay)
                    }
                } else {
                    WatchEmptyState(icon: "calendarMonth", title: "Calendario non disponibile",
                                    message: "La scuola non ha ancora pubblicato il calendario su Classeviva.", shape: .sunny)
                }
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle("Calendario")
        .watchBackground()
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        WatchRow {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.m3(11, weight: 600))
                    .foregroundStyle(Theme.secondaryInk)
                Text(value)
                    .font(.m3(14, weight: 600))
                    .foregroundStyle(Theme.ink)
            }
        }
    }
}
