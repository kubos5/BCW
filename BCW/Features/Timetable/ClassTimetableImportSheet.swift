import SwiftUI
import UniformTypeIdentifiers

/// Un orario di Class Timetable letto da un file, pronto da mostrare in un foglio.
struct ClassTimetableImportRequest: Identifiable {
    let id = UUID()
    let file: ClassTimetableFile
    let fileName: String
}

extension ClassTimetableImportRequest {
    /// Legge il file scelto (anche fuori dalla sandbox dell'app, con l'accesso concesso dal selettore).
    static func read(_ url: URL) throws -> ClassTimetableImportRequest {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        return ClassTimetableImportRequest(file: try ClassTimetableFile.read(data),
                                           fileName: url.deletingPathExtension().lastPathComponent)
    }
}

extension View {
    /// Selettore dei file per importare un orario di Class Timetable, con il foglio d'importazione e gli
    /// errori. Accetta qualsiasi file: se Class Timetable è installata, i suoi `.timetable` hanno il tipo
    /// dichiarato da lei e un filtro sul nostro li lascerebbe grigi; il contenuto si controlla leggendolo.
    func classTimetableImporter(isPresented: Binding<Bool>) -> some View {
        modifier(ClassTimetableImporter(isPresented: isPresented))
    }
}

private struct ClassTimetableImporter: ViewModifier {
    @Binding var isPresented: Bool
    @State private var request: ClassTimetableImportRequest?
    @State private var error: String?

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $isPresented, allowedContentTypes: [.item]) { outcome in
                switch outcome {
                case let .success(url):
                    do {
                        request = try ClassTimetableImportRequest.read(url)
                    } catch {
                        self.error = error.localizedDescription
                    }
                case let .failure(failure):
                    error = failure.localizedDescription
                }
            }
            .sheet(item: $request) { request in
                ClassTimetableImportSheet(request: request)
            }
            .m3Dialog("Importazione non riuscita", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } }),
                      message: error) {
                [.cancel("OK")]
            }
    }
}

/// Importazione di un orario di Class Timetable (richiesta dell'utente, 4.1): l'anteprima della settimana,
/// la settimana della rotazione (se ce n'è più di una), i colori e gli intervalli da aggiungere (Class
/// Timetable non li ha), poi l'orario si sostituisce o si aggiunge dove è libero.
struct ClassTimetableImportSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(OverlayHost.self) private var host: OverlayHost?
    let request: ClassTimetableImportRequest
    @State private var week: Int
    @State private var includesColors: Bool
    /// Intervalli fissi, come nella generazione dalle lezioni: nei giorni con lezione a quell'ora.
    @State private var breaks: [GenerationSettings.BreakRule] = []
    @State private var confirmingReplace = false

    init(request: ClassTimetableImportRequest) {
        self.request = request
        _week = State(initialValue: request.file.currentWeek)
        _includesColors = State(initialValue: request.file.hasColors)
    }

    private var store: TimetableStore { model.timetable }

    var body: some View {
        let file = request.file
        let lessons = file.entries(week: week, includingColors: includesColors)
        let entries = withBreaks(lessons)
        let weekdays = Set(lessons.map(\.weekday)).sorted()
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 14) {
                        Shaped(shape: .cookie9Sided, fill: Theme.secondaryContainer, size: 52) {
                            Icon("download")
                                .foregroundStyle(Theme.onSecondaryContainer)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(request.fileName)
                                .font(.m3(18, weight: 600))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(2)
                            Text(summary(lessons.count, weekdays: weekdays))
                                .font(.m3(14))
                                .foregroundStyle(Theme.secondaryInk)
                        }
                    }
                    .padding(.horizontal, 4)

                    if lessons.isEmpty {
                        EmptyState("Settimana vuota", icon: "calendar", description: "In questa settimana della rotazione non ci sono lezioni.")
                    } else {
                        DraftWeekGlance(draft: TimetableDraft(entries: entries, settings: store.timetable.generation,
                                                              analyzedDays: 0, from: .now, to: .now))
                            .id("\(week)-\(includesColors)")
                    }

                    if file.weeks > 1 || file.hasColors {
                        ListGroup(footer: footer(file)) {
                            if file.weeks > 1 {
                                SelectRow("Settimana", subtitle: "Class Timetable ha una rotazione di \(file.weeks) settimane",
                                          icon: "repeat", selection: $week.animation(Motion.spatial),
                                          options: (0..<file.weeks).map { index in
                                              (index, index == file.currentWeek ? "Settimana \(index + 1) (in corso)" : "Settimana \(index + 1)", nil)
                                          })
                            }
                            if file.hasColors {
                                ToggleRow("Usa i colori di Class Timetable", subtitle: "Spento, ogni materia prende il colore di BCW",
                                          icon: "palette", isOn: $includesColors.animation(Motion.spatial))
                            }
                        }
                    }

                    if !lessons.isEmpty {
                        TimetableBreaksGroup(breaks: $breaks.animation(Motion.spatial), suggestedStart: suggestedBreakStart(lessons))
                    }

                    if store.alignment == .automatic && entries.contains(where: { !$0.isAutoAligned }) {
                        Text("Alcune lezioni non cominciano all'ora o alla mezz'ora: per tenere gli orari esatti l'orario passerà all'allineamento libero, che si cambia in Modifica orario.")
                            .font(.m3(13))
                            .foregroundStyle(Theme.secondaryInk)
                            .padding(.horizontal, 16)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .sheetChrome("Class Timetable", leading: .cancel { dismiss() },
                         trailing: [.confirm("Importa", disabled: lessons.isEmpty) { importTapped() }])
            // Dentro il foglio (sotto il suo `overlayHost`): fuori il dialogo finirebbe dietro.
            .m3Dialog("Hai già un orario", isPresented: $confirmingReplace,
                      message: "Sostituendolo, eventi, note, file e verifiche segnate a mano dell'orario attuale verranno eliminati.",
                      stacked: true) {
                [DialogAction(title: "Sostituisci l'orario attuale", style: .destructive) { apply(replacing: true) },
                 DialogAction(title: "Aggiungi solo dove è libero") { apply(replacing: false) },
                 .cancel()]
            }
        }
        .m3Sheet(size: .page)
    }

    private func summary(_ count: Int, weekdays: [Int]) -> String {
        let lessons = count == 1 ? "1 lezione" : "\(count) lezioni"
        guard let first = weekdays.first, let last = weekdays.last else { return lessons }
        if first == last { return "\(lessons), il \(Weekday.name(first).lowercased())" }
        return "\(lessons), da \(Weekday.name(first).lowercased()) a \(Weekday.name(last).lowercased())"
    }

    /// Il primo intervallo proposto: dieci minuti prima della fine della terza ora, come nella generazione
    /// (con la durata più comune delle lezioni).
    private func suggestedBreakStart(_ lessons: [TimetableEntry]) -> Int {
        let first = lessons.map(\.start).min() ?? 8 * 60
        let lengths = Dictionary(lessons.map { ($0.duration, 1) }, uniquingKeysWith: +)
        let length = lengths.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key ?? 60
        return first + length * 3 - 10
    }

    private func footer(_ file: ClassTimetableFile) -> String {
        file.weeks > 1
            ? "BCW ha un orario solo, uguale ogni settimana: scegli quale settimana importare."
            : "Le informazioni aggiunte in Class Timetable diventano le note degli eventi."
    }

    /// Le lezioni con gli intervalli, in ordine.
    private func withBreaks(_ lessons: [TimetableEntry]) -> [TimetableEntry] {
        (lessons + TimetableGenerator.breaks(breaks, over: lessons)).sorted { ($0.weekday, $0.start) < ($1.weekday, $1.start) }
    }

    private func importTapped() {
        if store.timetable.isEmpty {
            apply(replacing: true)
        } else {
            confirmingReplace = true
        }
    }

    /// Gli eventi si calcolano qui, dallo stato del momento: la barra del foglio di Material non si
    /// ridisegna quando cambia solo l'azione del pulsante, che con gli eventi del corpo importava quelli
    /// di prima (senza gli intervalli appena aggiunti, visto sul simulatore).
    private func apply(replacing: Bool) {
        let entries = withBreaks(request.file.entries(week: week, includingColors: includesColors))
        store.importEntries(entries, replacing: replacing)
        Haptics.success()
        let count = store.timetable.entries.count
        host?.showToast(count == 1 ? "Orario importato: 1 evento" : "Orario importato: \(count) eventi", icon: "checkCircle")
        dismiss()
    }
}
