import Foundation
@testable import BCWCore

/// I modelli di Classeviva si creano solo dal JSON del registro: gli esempi delle prove passano da lì, come i dati veri.
enum Fixture {
    static func day(_ year: Int, _ month: Int, _ day: Int) -> LocalDay { LocalDay(year, month, day)! }

    private static func decode<T: Decodable>(_ json: [String: Any]) -> T {
        try! JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: json))
    }

    static func event(_ id: Int, _ day: LocalDay, _ notes: String, subject: (id: Int, name: String)? = nil, author: String = "", code: String = "AGNT",
                      hour: Int? = nil, kind: AgendaEvent.Kind? = nil) -> AgendaEvent {
        var json: [String: Any] = [
            "evtId": id, "evtCode": code, "evtDatetimeBegin": time(day, hour ?? 0), "evtDatetimeEnd": time(day, (hour ?? 0) + 1), "isFullDay": hour == nil,
            "notes": notes, "authorName": author.uppercased(),
        ]
        if let subject { json["subjectId"] = subject.id; json["subjectDesc"] = subject.name.uppercased() }
        var event: AgendaEvent = decode(json)
        if let subject { event.subjectName = subject.name }
        if let kind { event.kind = kind }
        return event
    }

    private static func time(_ day: LocalDay, _ hour: Int) -> String {
        let offset = BCWShared.calendar.timeZone.secondsFromGMT(for: day.date.addingTimeInterval(TimeInterval(hour * 3600))) / 3600
        return "\(day.key)T\(String(format: "%02d", hour)):00:00+\(String(format: "%02d", offset)):00"
    }

    static func lesson(_ id: Int, _ day: LocalDay, hour: Int = 1, duration: Double = 1, author: String, subject: (id: Int, name: String), type: String = "Lezione",
                       topic: String = "") -> Lesson {
        var lesson: Lesson = decode([
            "evtId": id, "evtDate": day.key, "evtCode": "LSF0", "evtHPos": hour, "evtDuration": duration, "authorName": author, "subjectId": subject.id,
            "subjectDesc": subject.name, "lessonType": type, "lessonArg": topic,
        ])
        lesson.subjectName = subject.name
        return lesson
    }

    static func grade(_ id: Int, _ day: LocalDay, _ value: Double, subject: (id: Int, name: String), notes: String? = nil, component: String? = nil, period: Int = 1) -> Grade {
        var json: [String: Any] = [
            "evtId": id, "evtDate": day.key, "evtCode": "GRV0", "decimalValue": value, "displayValue": String(value).replacingOccurrences(of: ".0", with: ""),
            "color": "green", "subjectId": subject.id, "subjectDesc": subject.name, "periodPos": period, "periodDesc": "",
        ]
        json["notesForFamily"] = notes
        json["componentDesc"] = component
        var grade: Grade = decode(json)
        grade.subjectName = subject.name
        return grade
    }

    static func period(_ position: Int, _ name: String, from: LocalDay, to: LocalDay) -> Period {
        decode(["periodCode": "Q\(position)", "periodPos": position, "periodDesc": name, "isFinal": position > 1, "dateStart": from.key, "dateEnd": to.key])
    }
}

extension Subject {
    var pair: (id: Int, name: String) { (id, name) }
}
