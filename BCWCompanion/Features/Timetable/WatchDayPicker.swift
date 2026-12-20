import SwiftUI

/// Calendario per scegliere il giorno dell'orario (richiesta dell'utente, dicembre 2026: si apre toccando il nome del
/// giorno). I mesi dell'anno scolastico stanno uno sotto l'altro e si scorrono con la corona, come nel Calendario
/// dell'orologio; si apre sul mese del giorno mostrato. Il giorno scelto è pieno nel primario, oggi ha il contorno,
/// le vacanze e la domenica sono in grigio, un punto segna i giorni con una verifica.
struct WatchDayPicker: View {
    let selection: Date
    let onPick: (Date) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let months = Self.months(around: selection)
        let selectedMonth = Self.startOfMonth(selection)
        ScrollViewReader { proxy in
            ScrollView {
                // Non pigro: il mese da mostrare deve esserci già quando si scorre fin lì.
                VStack(spacing: 14) {
                    ForEach(months, id: \.self) { month in
                        WatchMonthGrid(month: month, selection: selection, onPick: pick)
                            .id(month)
                    }
                }
                .padding(.horizontal, 2)
            }
            // Dopo la prima impaginazione: in `onAppear` lo scorrimento non avveniva e si partiva da settembre.
            .task {
                try? await Task.sleep(for: .milliseconds(60))
                proxy.scrollTo(selectedMonth, anchor: .top)
            }
        }
        .navigationTitle("Vai al giorno")
        .watchBackground()
        .toolbar {
            if !selection.isToday {
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        pick(Date().startOfDay)
                    } label: {
                        Text("Oggi")
                            .font(.m3(13, weight: 600))
                            .foregroundStyle(Theme.onSecondaryContainer)
                    }
                    .tint(Theme.secondaryContainer)
                }
            }
        }
    }

    private func pick(_ day: Date) {
        Haptics.selection()
        dismiss()
        onPick(day)
    }

    /// I mesi dell'anno scolastico del giorno mostrato (da settembre ad agosto).
    static func months(around day: Date) -> [Date] {
        let year = CVDate.schoolYear(containing: day)
        var months: [Date] = []
        var month = startOfMonth(year.start)
        while month <= year.end, months.count < 12 {
            months.append(month)
            month = CVDate.calendar.date(byAdding: .month, value: 1, to: month) ?? year.end.adding(days: 1)
        }
        return months
    }

    static func startOfMonth(_ day: Date) -> Date {
        CVDate.calendar.dateInterval(of: .month, for: day)?.start ?? day.startOfDay
    }
}

/// Un mese: nome, iniziali dei giorni della settimana (da lunedì) e i giorni in sette colonne.
private struct WatchMonthGrid: View {
    let month: Date
    let selection: Date
    let onPick: (Date) -> Void
    @Environment(AppModel.self) private var model

    private static let weekdays = ["L", "M", "M", "G", "V", "S", "D"]
    private static let locale = Locale(identifier: "it_IT")
    private var cell: CGFloat { WatchScreen.isSmall ? 21 : 26 }

    var body: some View {
        let calendar = CVDate.calendar
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 30
        // Giorni vuoti prima del primo: con il lunedì come primo giorno della settimana.
        let leading = (calendar.component(.weekday, from: month) + 5) % 7
        let days = (0..<count).map { month.adding(days: $0) }
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.watchTitle(WatchScreen.isSmall ? 15 : 16))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, WatchMetrics.inset)
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(Array(Self.weekdays.enumerated()), id: \.offset) { _, letter in
                    Text(letter)
                        .font(.m3(10, weight: 600))
                        .foregroundStyle(Theme.secondaryInk)
                        .accessibilityHidden(true)
                }
                ForEach(0..<leading, id: \.self) { _ in
                    Color.clear.frame(height: cell)
                }
                ForEach(days, id: \.self) { day in
                    dayCell(day)
                }
            }
        }
    }

    /// "Dicembre 2026".
    private var title: String {
        let style = Date.FormatStyle(locale: Self.locale, calendar: CVDate.calendar, timeZone: CVDate.calendar.timeZone)
            .month(.wide).year()
        return month.formatted(style).capitalized(with: Self.locale)
    }

    private func dayCell(_ day: Date) -> some View {
        let selected = day.isSameDay(as: selection)
        let today = day.isToday
        let holiday = model.calendarStatus(on: day)?.isHoliday == true
            || CVDate.calendar.component(.weekday, from: day) == 1
        let hasTest = model.events(on: day).contains { $0.kind == .test }
        let ink = selected ? Theme.onPrimary : (today ? Theme.primary : (holiday ? Theme.secondaryInk : Theme.ink))
        return Button {
            onPick(day)
        } label: {
            ZStack {
                if selected {
                    Circle().fill(Theme.primary)
                } else if today {
                    Circle().strokeBorder(Theme.primary, lineWidth: 1.5)
                }
                Text("\(CVDate.calendar.component(.day, from: day))")
                    .font(.m3(WatchScreen.isSmall ? 12 : 13, weight: selected || today ? 650 : 500).monospacedDigit())
                    .foregroundStyle(ink)
                    .minimumScaleFactor(0.8)
                    .lineLimit(1)
            }
            .frame(width: cell, height: cell)
            .overlay(alignment: .bottom) {
                if hasTest {
                    Circle()
                        .fill(selected ? Theme.onPrimary : Theme.tertiary)
                        .frame(width: 3.5, height: 3.5)
                        .offset(y: -1.5)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.watchRow)
        .accessibilityLabel(Text(day.longDay) + Text(hasTest ? ", verifica" : ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
