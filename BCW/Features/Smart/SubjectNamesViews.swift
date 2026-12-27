import SwiftUI

/// In cima a Materie: i nomi più corti che BCW propone, da guardare prima di usarli (5.0).
struct SubjectNamesCard: View {
    let names: [String]
    let hide: () -> Void
    let open: () -> Void

    private var text: String {
        let shown = names.prefix(3)
        let more = names.count - shown.count
        let list = more > 0 ? "\(shown.joined(separator: ", ")) e \(more == 1 ? "un'altra" : "altre \(more)")" : DaySummary.joined(Array(shown))
        return "\(list) al posto dei nomi lunghi del registro."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Shaped(shape: .cookie9Sided, fill: Theme.secondary, size: 44) {
                    Icon("sparkles", size: 22)
                        .foregroundStyle(Theme.onSecondary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nomi più corti")
                        .font(.m3(17, weight: 600, rounded: true))
                    Text(text)
                        .font(.m3(14))
                        .opacity(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Theme.onSecondaryContainer)
            }
            HStack(spacing: 4) {
                Spacer(minLength: 0)
                Button("Non ora", action: hide)
                    .buttonStyle(.m3(.text, size: .s))
                Button("Vedi i nomi", action: open)
                    .buttonStyle(.m3(.filled, size: .s))
            }
        }
        .padding(EdgeInsets(top: 16, leading: 16, bottom: 12, trailing: 16))
        .background(Theme.secondaryContainer, in: .rect(cornerRadius: Theme.radii.xl, style: .continuous))
    }
}

/// I nomi delle materie, uno per campo: si scrivono a mano o si parte da quelli proposti. Un campo vuoto vale il nome
/// del registro. Valgono ovunque in BCW, anche per le lezioni nell'orario; sul registro non cambia nulla.
struct SubjectNamesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(OverlayHost.self) private var host: OverlayHost?
    let subjects: [Subject]
    @State private var names: [Int: String]
    @State private var isSearching = false
    /// Cosa è successo toccando "Proponi", se non c'era nulla da proporre.
    @State private var hasNothingToPropose = false
    @FocusState private var focused: Int?

    init(subjects: [Subject], proposals: [Int: String] = [:]) {
        self.subjects = subjects
        _names = State(initialValue: Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, proposals[$0.id] ?? $0.name) }))
    }

    private var isSingle: Bool { subjects.count == 1 }

    private func name(of subject: Subject) -> String {
        names[subject.id]?.trimmingCharacters(in: .whitespaces).nilIfEmpty ?? subject.registerName
    }

    /// Due materie con lo stesso nome non si distinguerebbero più.
    private var duplicates: Set<Int> {
        let used = Dictionary(grouping: model.subjects) { SmartText.normalized(names[$0.id] == nil ? $0.name : name(of: $0)) }
        return Set(subjects.filter { subject in
            name(of: subject) != subject.registerName
                && used[SmartText.normalized(name(of: subject)), default: []].contains { $0.id != subject.id }
        }.map(\.id))
    }

    var body: some View {
        let duplicates = duplicates
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !isSingle { tools }
                    VStack(spacing: 14) {
                        ForEach(subjects) { field($0, isDuplicate: duplicates.contains($0.id)) }
                    }
                    ListFooter("I nomi valgono in tutta BCW, anche per le lezioni già nell'orario. Sul registro non cambia nulla.")
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .sheetChrome(isSingle ? "Rinomina la materia" : "Nomi delle materie", leading: .cancel { dismiss() },
                         trailing: [.confirm("Salva", disabled: !duplicates.isEmpty) {
                             let changed = subjects.contains { name(of: $0) != $0.name }
                             model.renameSubjects(Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, name(of: $0)) }))
                             Haptics.success()
                             if changed { host?.showToast(isSingle ? "Materia rinominata." : "Nomi delle materie aggiornati.") }
                             dismiss()
                         }])
        }
        .m3Sheet()
        .m3Detents(isSingle ? [.medium, .large] : [.large])
        .onAppear { if isSingle { focused = subjects.first?.id } }
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                // Proporli è una funzione intelligente, di BCW+; scriverli a mano no.
                if PlusStore.shared.isUnlocked {
                    Button { Task { await propose() } } label: {
                        Label { Text("Proponi") } icon: { if isSearching { InlineProgress() } else { Icon("sparkles", size: 20) } }
                    }
                    .buttonStyle(.m3(.tonal, size: .s, wide: true))
                    .disabled(isSearching)
                }
                Button {
                    withAnimation(Motion.spatial) { for subject in subjects { names[subject.id] = subject.registerName } }
                } label: {
                    Label { Text("Ripristina") } icon: { Icon("arrowUturn", size: 20) }
                }
                .buttonStyle(.m3(.tonal, size: .s, wide: true))
                .disabled(subjects.allSatisfy { name(of: $0) == $0.registerName })
            }
            if hasNothingToPropose {
                Text("Non ci sono altri nomi da accorciare.")
                    .font(.m3(13))
                    .foregroundStyle(Theme.onSurfaceVariant)
                    .padding(.leading, 4)
            }
        }
    }

    private func propose() async {
        isSearching = true
        defer { isSearching = false }
        let current = subjects.map { subject in
            var subject = subject
            subject.name = name(of: subject)
            return subject
        }
        let extra = await model.smart.subjectNames(current.filter { $0.name == $0.registerName })
        let found = SubjectNames.proposals(current, extra: extra)
        withAnimation(Motion.spatial) {
            names.merge(found) { $1 }
            hasNothingToPropose = found.isEmpty
        }
    }

    private func field(_ subject: Subject, isDuplicate: Bool) -> some View {
        let isRenamed = name(of: subject) != subject.registerName
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                TextField(subject.registerName, text: Binding {
                    names[subject.id] ?? ""
                } set: { text in
                    names[subject.id] = String(text.prefix(SubjectNames.maxLength))
                    hasNothingToPropose = false
                })
                .font(.m3(16))
                .foregroundStyle(Theme.ink)
                .textFieldStyle(.plain)
                .textInputAutocapitalization(.sentences)
                .submitLabel(subject.id == subjects.last?.id ? .done : .next)
                .focused($focused, equals: subject.id)
                .onSubmit {
                    let next = subjects.firstIndex { $0.id == subject.id }.map { $0 + 1 } ?? 0
                    focused = next < subjects.count ? subjects[next].id : nil
                }
                .accessibilityLabel("Nome di \(subject.registerName)")
                if isRenamed {
                    IconButton("arrowUturn", label: "Torna al nome del registro") { names[subject.id] = subject.registerName }
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, isRenamed ? 6 : 16)
            .frame(minHeight: 52)
            .background(Theme.surfaceContainerHighest, in: .rect(cornerRadius: Theme.radii.m, style: .continuous))
            .overlay {
                if isDuplicate {
                    RoundedRectangle(cornerRadius: Theme.radii.m, style: .continuous).strokeBorder(Theme.poor, lineWidth: 2)
                }
            }
            if isDuplicate || isRenamed {
                Text(isDuplicate ? "Un'altra materia si chiama già così." : "Sul registro: \(subject.registerName)")
                    .font(.m3(12))
                    .foregroundStyle(isDuplicate ? Theme.poor : Theme.onSurfaceVariant)
                    .padding(.leading, 16)
            }
        }
    }
}
