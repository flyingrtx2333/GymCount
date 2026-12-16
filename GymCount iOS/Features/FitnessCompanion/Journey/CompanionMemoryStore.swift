import Foundation
import Combine

/// Only choices and periods of shared training live here. All workout facts
/// and achievements can be rebuilt from the corrected phone history.
struct CompanionMemory: Codable, Equatable {
    struct Period: Codable, Equatable {
        var start: Date
        var end: Date?
    }
    enum Encouragement: String, Codable, CaseIterable { case personal, quiet }
    var version = 1
    var periods: [Period] = []
    var appointments = CompanionAppointmentStore()
    var nickname = ""
    var encouragement = Encouragement.personal
    var isActive: Bool { periods.last.map { $0.end == nil } ?? false }

    mutating func setVisible(_ visible: Bool, at now: Date) {
        guard isActive != visible else { return }
        if visible {
            periods.append(Period(start: max(periods.last?.end ?? now, now)))
        } else {
            let start = periods[periods.count - 1].start
            periods[periods.count - 1].end = max(start, now)
        }
    }

    func includes(_ date: Date) -> Bool {
        periods.reversed().contains { date >= $0.start && date < ($0.end ?? .distantFuture) }
    }

    static func decode(_ data: Data) throws -> Self {
        let value = try JSONDecoder().decode(Self.self, from: data)
        guard value.version == 1, value.nickname.count <= 20,
              !value.nickname.contains(where: \.isNewline), value.appointments.valid else {
            throw RecordFileError.invalid
        }
        var boundary = Date.distantPast
        for period in value.periods {
            guard period.start >= boundary, period.start < .distantFuture,
                  (period.end ?? .distantFuture) >= period.start else { throw RecordFileError.invalid }
            boundary = period.end ?? .distantFuture
        }
        return value
    }
}

@MainActor
final class CompanionMemoryStore: ObservableObject {
    @Published private(set) var memory = CompanionMemory()
    @Published private(set) var insights = CompanionTrainingInsights()
    @Published private(set) var error: String?
    private let url: URL
    private var readable = false
    private var pending: CompanionMemory?
    private var refresh: Task<Void, Never>?
    var didChange: (() -> Void)?

    init(url: URL, visible: Bool, now: Date = .now) {
        self.url = url
        load(visible: visible, now: now)
    }

    private func load(visible: Bool, now: Date) {
        do {
            do { memory = try CompanionMemory.decode(Data(contentsOf: url)) }
            catch CocoaError.fileReadNoSuchFile { memory = CompanionMemory() }
            readable = true
            error = nil
            setVisible(visible, now: now)
        } catch {
            readable = false
            self.error = String(localized: "伴侣日记读取失败")
        }
    }

    func retry(visible: Bool) {
        if let pending {
            var next = pending
            next.setVisible(visible, at: .now)
            _ = save(next)
        } else {
            load(visible: visible, now: .now)
            didChange?()
        }
    }

    func setVisible(_ visible: Bool, now: Date = .now) {
        guard readable else { return }
        var next = pending ?? memory
        next.setVisible(visible, at: now)
        if next != memory || pending != nil { _ = save(next) }
    }

    @discardableResult
    func arrange(_ date: Date?, now: Date = .now, calendar: Calendar = TrainingPlanCalendar.local) -> Bool {
        var next = memory
        guard next.isActive, next.appointments.arrange(date, now: now, calendar: calendar,
                                                       fulfilled: insights.fulfilled) else { return false }
        return save(next)
    }

    func personalize(_ name: String, encouragement: CompanionMemory.Encouragement) -> Bool {
        var next = memory
        next.nickname = String(name.trimmingCharacters(in: .whitespacesAndNewlines)
            .filter { !$0.isNewline }.prefix(20))
        next.encouragement = encouragement
        return save(next)
    }

    func backupData() throws -> Data {
        guard readable, pending == nil else { throw RecordFileError.unavailable }
        return try JSONEncoder().encode(memory)
    }

    func restore(_ data: Data, visible: Bool, now: Date = .now) throws {
        var next = try CompanionMemory.decode(data)
        next.setVisible(visible, at: now)
        guard save(next) else { throw RecordFileError.unavailable }
    }

    private func save(_ value: CompanionMemory) -> Bool {
        guard readable else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(value).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            memory = value
            error = nil
            pending = nil
            didChange?()
            return true
        } catch {
            pending = value
            self.error = String(localized: "伴侣日记保存失败")
            return false
        }
    }

    func update(records: [PhoneTrainingSession], now: Date = .now) {
        refresh?.cancel()
        let snapshot = memory
        let worker = Task.detached(priority: .utility) {
            CompanionTrainingInsights(records: records, memory: snapshot, now: now)
        }
        refresh = Task { [weak self] in
            let result = await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
            guard !Task.isCancelled else { return }
            self?.insights = result
        }
    }
}
