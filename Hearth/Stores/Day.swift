import EventKit
import SwiftUI

struct Plan: Identifiable { var id: String; var title: String; var start: Date; var end: Date; var allDay: Bool; var color: Color; var place: String }
struct Todo: Identifiable { var id: String; var title: String; var done = false }

/// The person's own Calendar and Reminders, read on the device.
@MainActor @Observable final class Day {
    var plans: [Plan] = []
    var todos: [Todo] = []
    var calendarOn = EKEventStore.authorizationStatus(for: .event) == .fullAccess
    var remindersOn = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var real: [String: EKReminder] = [:]
    @ObservationIgnored private var month = Date.now
    @ObservationIgnored private var watch: Task<Void, Never>?
    @ObservationIgnored var frozen = false

    var next: Plan? { plans.first { !$0.allDay && $0.end > .now && $0.start < .now.addingTimeInterval(172_800) } }
    func on(_ day: Date) -> [Plan] { let a = Calendar.current.startOfDay(for: day), b = a.addingTimeInterval(86_400); return plans.filter { $0.start < b && $0.end > a } }
    func begin() {
        watch = watch ?? Task { [weak self] in for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged).map({ _ in true }) { self?.refresh() } }
        refresh()
    }
    func allow() async { calendarOn = (try? await store.requestFullAccessToEvents()) ?? false; remindersOn = (try? await store.requestFullAccessToReminders()) ?? false; refresh() }
    func look(at d: Date) { month = d; refresh() }
    func refresh() {
        guard !frozen else { return }
        if calendarOn {
            let c = Calendar.current, first = min(month, .now), last = max(month, .now)
            let found = store.events(matching: store.predicateForEvents(withStart: c.date(byAdding: .day, value: -40, to: first)!, end: c.date(byAdding: .day, value: 40, to: last)!, calendars: nil))
            plans = found.sorted { $0.startDate < $1.startDate }.map { Plan(id: "\($0.eventIdentifier ?? "")\($0.startDate.timeIntervalSince1970)", title: $0.title ?? "Event", start: $0.startDate, end: $0.endDate, allDay: $0.isAllDay, color: Color(cgColor: $0.calendar.cgColor), place: $0.location ?? "") }
        }
        if remindersOn {
            store.fetchReminders(matching: store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)) { [weak self] found in
                let list = found ?? []
                Task { @MainActor in self?.real = Dictionary(list.map { ($0.calendarItemIdentifier, $0) }) { a, _ in a }; self?.todos = list.prefix(40).map { Todo(id: $0.calendarItemIdentifier, title: $0.title ?? "") } }
            }
        }
    }
    func addPlan(_ title: String, at start: Date) -> Bool {
        guard calendarOn, let c = store.defaultCalendarForNewEvents else { return false }
        let e = EKEvent(eventStore: store); e.title = title; e.startDate = start; e.endDate = start.addingTimeInterval(3600); e.calendar = c
        guard (try? store.save(e, span: .thisEvent)) != nil else { return false }; refresh(); return true
    }
    func addTodo(_ title: String) -> Bool {
        guard remindersOn, let c = store.defaultCalendarForNewReminders() else { return false }
        let r = EKReminder(eventStore: store); r.title = title; r.calendar = c
        guard (try? store.save(r, commit: true)) != nil else { return false }; refresh(); return true
    }
    func flip(_ t: Todo) {
        guard let i = todos.firstIndex(where: { $0.id == t.id }) else { return }
        todos[i].done.toggle(); if let r = real[t.id] { r.isCompleted = todos[i].done; try? store.save(r, commit: true) }
    }
}
