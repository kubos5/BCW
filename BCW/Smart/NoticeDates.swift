import Foundation
import Observation

/// Le date trovate nelle circolari (`NoticeReader`) e i promemoria scelti dall'utente. BCW legge una circolare solo
/// quando l'utente la apre, perché aprirla la segna come letta. Ciò che ha trovato resta nella cache dell'account; i
/// promemoria stanno sul dispositivo, fuori dalla sincronizzazione, e se ne vanno con l'account.
@Observable
final class NoticeDates {
    /// Ciò che si sa di una circolare. `attachments`: letti anche gli allegati.
    private struct Reading: Codable {
        var dates: [NoticeDate]
        var attachments: Bool
    }

    @ObservationIgnored private weak var model: AppModel?
    @ObservationIgnored private let defaults = UserDefaults.standard

    private var readings: [Int: Reading] = [:]
    /// Le date che si capiscono già dal titolo ("Sciopero del 22 gennaio"), senza aprire la circolare.
    private var fromTitles: [Int: [NoticeDate]] = [:]
    private(set) var reminders: [NoticeReminder] = []
    @ObservationIgnored private var owner: String?
    /// La sessione di cui sono già state riprese le circolari lette.
    @ObservationIgnored private weak var loaded: ClassevivaClient?

    private static let path = "smart/notices"
    private static let maximumFiles = 3

    func start(model: AppModel) { self.model = model }

    /// Le date ancora da venire, dalla circolare aperta o almeno dal titolo.
    func upcoming(_ notice: Notice) -> [NoticeDate] {
        guard model?.preferences.uses(.notices) == true else { return [] }
        let today = LocalDay.today
        return (readings[notice.id]?.dates ?? fromTitles[notice.id] ?? []).filter { ($0.to ?? $0.day) >= today }
    }

    func hasReadAttachments(_ notice: Notice) -> Bool { readings[notice.id]?.attachments == true }

    /// Gli allegati di cui BCW sa leggere il testo.
    func readable(_ notice: Notice) -> [NoticeAttachment] { Array(notice.attachments.filter { AttachmentText.canRead($0.fileName) }.prefix(Self.maximumFiles)) }

    // MARK: Lettura

    private func published(_ notice: Notice) -> LocalDay { (notice.publishedAt ?? notice.validFrom).map { LocalDay($0) } ?? .today }

    /// I titoli delle circolari degli ultimi mesi, e ciò che si sapeva già di quelle aperte.
    func readTitles() async {
        guard let model, let session = model.client else { return }
        let recent = LocalDay.today - 120
        let titles = model.notices.map { (id: $0.id, title: $0.title, published: published($0)) }.filter { $0.published >= recent }
        let found = await Task.detached(priority: .utility) {
            titles.reduce(into: [Int: [NoticeDate]]()) { found, notice in
                let dates = NoticeReader.read(title: notice.title, texts: [], published: notice.published).dates
                if !dates.isEmpty { found[notice.id] = dates }
            }
        }.value
        guard model.client === session else { return }
        fromTitles = found
        guard loaded !== session else { return }
        loaded = session
        if let saved = session.cache.load(Self.path).flatMap({ try? JSONDecoder().decode([Int: Reading].self, from: $0) }) {
            readings.merge(saved) { new, _ in new }
        }
    }

    /// Legge la circolare aperta e, con `attachments`, anche i suoi allegati. Restituisce se dentro c'era del testo.
    @discardableResult
    func read(_ notice: Notice, detail: NoticeDetail, attachments: Bool) async -> Bool {
        guard let model, let session = model.client else { return false }
        var isComplete = attachments
        var files: [String] = []
        for attachment in attachments ? readable(notice) : [] {
            guard let file = try? await model.downloadAttachment(attachment, of: notice) else {
                isComplete = false
                continue
            }
            files.append(await AttachmentText.read(file, name: attachment.fileName))
        }
        let title = detail.title?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? notice.title
        let texts = [detail.text].compactMap(\.self) + files
        let published = published(notice)
        let reading = await Task.detached(priority: .userInitiated) { NoticeReader.read(title: title, texts: texts, published: published) }.value
        keep(reading.dates, of: notice, isComplete: isComplete, session)
        if !reading.doubts.isEmpty {
            let answers = await model.smart.readNoticeDates(notice, doubts: reading.doubts)
            let decided = reading.doubts.enumerated().compactMap { index, doubt -> NoticeDate? in
                guard let action = answers[index] else { return nil }
                var date = doubt
                date.action = action
                if action.isDeadline { date.title = action.title }
                return date
            }
            if !decided.isEmpty { keep((reading.dates + decided).sorted { $0.day < $1.day }, of: notice, isComplete: isComplete, session) }
        }
        return files.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private func keep(_ dates: [NoticeDate], of notice: Notice, isComplete: Bool, _ session: ClassevivaClient) {
        // Senza rete gli allegati già letti contano ancora.
        guard let model, model.client === session, isComplete || readings[notice.id]?.attachments != true else { return }
        readings[notice.id] = Reading(dates: dates, attachments: isComplete)
        let known = Set(model.notices.map(\.id)).union([notice.id])
        if let data = try? JSONEncoder().encode(readings.filter { known.contains($0.key) }) { session.cache.store(data, for: Self.path) }
    }

    // MARK: Promemoria

    private static func key(_ owner: String) -> String { "noticeReminders.\(owner)" }

    func load(owner: String?) {
        self.owner = owner
        // Quelli passati da un po' non servono più.
        let limit = LocalDay.today - 60
        reminders = owner.flatMap { defaults.data(forKey: Self.key($0)) }.flatMap { try? JSONDecoder().decode([NoticeReminder].self, from: $0) }?.filter { $0.date.day >= limit } ?? []
    }

    /// Altro account: le circolari lette sono nella sua cache.
    func reset() {
        readings = [:]
        fromTitles = [:]
        loaded = nil
    }

    func removeData(owner: String) {
        defaults.removeObject(forKey: Self.key(owner))
        if owner == self.owner { reminders = [] }
    }

    func isReminded(_ notice: Notice, _ date: NoticeDate) -> Bool {
        let id = NoticeReminder.id(noticeId: notice.id, date: date)
        return reminders.contains { $0.id == id }
    }

    func remind(_ notice: Notice, _ date: NoticeDate) {
        let reminder = NoticeReminder(noticeId: notice.id, noticeTitle: notice.title, date: date)
        save(reminders.filter { $0.id != reminder.id } + [reminder])
    }

    func forget(_ notice: Notice, _ date: NoticeDate) { forget(NoticeReminder.id(noticeId: notice.id, date: date)) }
    func forget(_ id: Int) { save(reminders.filter { $0.id != id }) }

    private func save(_ list: [NoticeReminder]) {
        guard let owner else { return }
        reminders = list
        defaults.set(try? JSONEncoder().encode(list), forKey: Self.key(owner))
        model?.remindersChanged()
    }
}
