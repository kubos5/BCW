import Foundation

#if DEBUG || !APPSTORE
/// Per gli screenshot di sviluppo: `-BCWTimetableDemo YES` crea l'orario della demo dalle
/// lezioni (se è vuoto), con un intervallo, note, una verifica e una palette;
/// `-BCWTimetableDraft YES` mostra invece la bozza generata in anteprima; `-BCWTimetableNow YES`
/// sposta gli eventi di oggi perché la prima lezione sia in corso. Nella build GitHub l'orario della demo si
/// crea anche dal menu di debug di BCW Companion (`createDemoTable`).
enum DebugTimetable {
    static func prepareIfRequested(model: AppModel) async {
        await prepareTable(model: model)
        fillTodayIfRequested(model: model)
        startTodayIfRequested(model: model)
        // Le verifiche arrivano con l'agenda, che può non essere ancora pronta.
        for _ in 0..<20 where model.agenda.isEmpty { try? await Task.sleep(for: .milliseconds(250)) }
        hideTestsIfRequested(model: model)
    }

    private static func hideTestsIfRequested(model: AppModel) {
        let defaults = UserDefaults.standard
        let store = model.timetable
        // `-BCWHideTests YES`: una regola (il docente della prima verifica) e una verifica nascosta a mano.
        if model.isDemo, defaults.bool(forKey: "BCWHideTests") {
            let tests = model.agenda.filter { $0.kind == .test }.sorted { $0.begin < $1.begin }
            var rules = TestHidingRules()
            if let teacher = tests.first(where: { !$0.authorName.isEmpty })?.authorName { rules.teachers = [teacher] }
            store.setTestRules(rules)
            if let other = tests.first(where: { store.hiddenReason(for: $0, unmatched: false) == nil && $0.begin > Date() }) {
                store.setTestHidden(true, test: other)
            }
        }
    }

    /// Crea l'orario della demo, se è vuoto. `false` se c'era già (o non si è nella demo).
    static func createDemoTable(model: AppModel) async -> Bool {
        guard model.isDemo, model.timetable.timetable.isEmpty else { return false }
        await prepareTable(model: model, wantsTable: true, wantsDraft: false)
        return !model.timetable.timetable.isEmpty
    }

    private static func prepareTable(model: AppModel) async {
        let defaults = UserDefaults.standard
        await prepareTable(model: model, wantsTable: defaults.bool(forKey: "BCWTimetableDemo"),
                           wantsDraft: defaults.bool(forKey: "BCWTimetableDraft"))
    }

    private static func prepareTable(model: AppModel, wantsTable: Bool, wantsDraft: Bool) async {
        guard model.isDemo, wantsTable || wantsDraft else { return }
        let store = model.timetable
        guard store.timetable.isEmpty, store.draft == nil else { return }
        var settings = GenerationSettings()
        settings.breaks = [.init(start: 10 * 60 + 50, duration: 10)]
        let range = TimetableGenerator.range(for: settings)
        guard let lessons = try? await model.fetchLessons(from: range.from, to: range.to) else { return }
        let result = TimetableGenerator.generate(from: lessons, settings: settings)
        store.draft = TimetableDraft(entries: store.alignment == .automatic
                                        ? result.entries.flatMap { $0.alignedPieces() } : result.entries, settings: settings, analyzedDays: result.analyzedDays,
                                     from: range.from, to: range.to)
        guard wantsTable else { return }
        store.applyDraft(replacing: true)
        // Un po' di varietà: due eventi contemporanei, una nota, una verifica a mano, una palette.
        if let first = store.entries(weekday: 1).first(where: { !$0.isBreak }) {
            store.setNote("Portare il libro di testo", for: first, scope: .everyWeek)
            var parallel = TimetableEntry(weekday: 1, start: first.start + 30, end: first.start + 90,
                                          title: "Sportello di fisica", room: "Lab 2")
            parallel.color = .pastel(5)
            store.add([parallel])
        }
        if let wednesday = store.entries(weekday: 3).filter({ !$0.isBreak }).last {
            store.setTest(true, for: wednesday, scope: .everyWeek)
        }
        let thursday = store.entries(weekday: 4).filter { !$0.isBreak }.map(\.id)
        store.applyPalette("builtin.lagoon", to: thursday)
    }

    /// `-BCWTimetableToday YES` (demo): se oggi non ha eventi (fine settimana) prende quelli del
    /// lunedì, per provare la giornata in corso e la card "Adesso" a qualsiasi giorno.
    private static func fillTodayIfRequested(model: AppModel) {
        let store = model.timetable
        let today = Date().timetableWeekday
        guard model.isDemo, UserDefaults.standard.bool(forKey: "BCWTimetableToday"),
              store.draft == nil, store.entries(weekday: today, includingDraft: false).isEmpty else { return }
        for entry in store.entries(weekday: 1, includingDraft: false) where entry.title != "Sportello di fisica" {
            _ = store.duplicate(entry, to: today)
        }
    }

    /// `-BCWTimetableNow YES` (demo): la prima lezione di oggi è cominciata da 20 minuti (o a mezzanotte),
    /// le altre seguono, per vedere la lezione in corso a qualsiasi ora.
    private static func startTodayIfRequested(model: AppModel) {
        let store = model.timetable
        guard model.isDemo, UserDefaults.standard.bool(forKey: "BCWTimetableNow") else { return }
        let entries = store.entries(weekday: Date().timetableWeekday, includingDraft: false)
        guard let first = entries.filter({ !$0.isBreak }).map(\.start).min() else { return }
        let delta = max(0, TimeOfDay.nowMinutes(of: Date()) - 20) - first
        store.shift(Dictionary(uniqueKeysWithValues: entries.map { ($0.id, delta) }), freeAlignment: true)
    }
}
#endif
