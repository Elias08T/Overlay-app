import EventKit
import UIKit

/// Your own calendar, read on the phone and never sent anywhere.
final class Day {
    struct Event { let title: String, when: String, color: UIColor, start: Date }
    private let store = EKEventStore()
    private(set) var events: [Event] = [], allowed = true
    var asked = 0.0, onChange: (() -> Void)?
    private var told: [String] = []

    func read() {
        if EKEventStore.authorizationStatus(for: .event) == .fullAccess { fill(); return }
        store.requestFullAccessToEvents { ok, _ in DispatchQueue.main.async { self.allowed = ok; if ok { self.fill() } else { self.onChange?() } } }
    }
    private func fill() {
        allowed = true
        let now = Date(), p = store.predicateForEvents(withStart: now, end: now.addingTimeInterval(7 * 86400), calendars: nil), c = Calendar.current
        let t = DateFormatter(); t.timeStyle = .short; t.dateStyle = .none
        let d = DateFormatter(); d.setLocalizedDateFormatFromTemplate("EEEMMMd")
        events = store.events(matching: p).sorted { $0.startDate < $1.startDate }.prefix(12).map { e in
            let day = c.isDateInToday(e.startDate) ? "Today" : c.isDateInTomorrow(e.startDate) ? "Tomorrow" : d.string(from: e.startDate)
            return Event(title: e.title ?? "Event", when: e.isAllDay ? day + ", all day" : day + ", " + t.string(from: e.startDate), color: UIColor(cgColor: e.calendar.cgColor), start: e.startDate)
        }
        onChange?()
    }
    /// something that starts within ten minutes, said once
    func soon() -> (String, String)? {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return nil }
        fill()
        for e in events { let m = e.start.timeIntervalSinceNow / 60, k = e.title + e.when; if m > 0, m < 10, !told.contains(k) { told.append(k); return (e.title, "In \(max(1, Int(m.rounded()))) min") } }
        return nil
    }
}
