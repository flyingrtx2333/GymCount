import Foundation
#if !os(watchOS)
import Compression
import CryptoKit

// Keep the original path and replace a single file atomically. Watch wire files remain JSON.
enum SensorStorage {
    static let signature = Data("GC-LZFSE1".utf8)
    static func pack(_ data: Data) throws -> Data {
        guard !data.isEmpty, data.count <= WorkoutTimeline.maximumFileBytes else { throw WorkoutTimeline.Failure.invalid }
        var bytes = Data(count: data.count)
        let capacity = bytes.count
        let size = bytes.withUnsafeMutableBytes { dst in
            data.withUnsafeBytes { src in
                compression_encode_buffer(dst.bindMemory(to: UInt8.self).baseAddress!, capacity,
                                          src.bindMemory(to: UInt8.self).baseAddress!, data.count, nil, COMPRESSION_LZFSE)
            }
        }
        guard size > 0, size + signature.count + 36 < data.count else { return data }
        var count = UInt32(data.count).bigEndian
        var result = signature
        withUnsafeBytes(of: &count) { result.append(contentsOf: $0) }
        result.append(contentsOf: SHA256.hash(data: data))
        result.append(bytes.prefix(size))
        guard try unpack(result) == data else { throw WorkoutTimeline.Failure.invalid }
        return result
    }

    static func unpack(_ bytes: Data) throws -> Data {
        guard bytes.starts(with: signature) else { return bytes }
        let header = signature.count + 36
        guard bytes.count > header else { throw WorkoutTimeline.Failure.invalid }
        let count = bytes.dropFirst(signature.count).prefix(4).reduce(0) { ($0 << 8) | Int($1) }
        guard count > 0, count <= WorkoutTimeline.maximumFileBytes else { throw WorkoutTimeline.Failure.invalid }
        var data = Data(count: count + 1)
        let size = data.withUnsafeMutableBytes { dst in
            bytes.withUnsafeBytes { src in
                compression_decode_buffer(dst.bindMemory(to: UInt8.self).baseAddress!, count + 1,
                                          src.bindMemory(to: UInt8.self).baseAddress! + header, bytes.count - header, nil, COMPRESSION_LZFSE)
            }
        }
        guard size == count else { throw WorkoutTimeline.Failure.invalid }
        data.removeLast()
        guard bytes.prefix(header).suffix(32).elementsEqual(SHA256.hash(data: data)) else { throw WorkoutTimeline.Failure.invalid }
        return data
    }
}
#endif

// Independent from the bounded feedback outbox: unacknowledged workout traces
// survive feedback cleanup, process restarts and a replacement phone receiver.
final class WorkoutTimelineArchive {
    let folder: URL
    init(folder: URL) { self.folder = folder }
    func fileURL(_ id: UUID) -> URL { folder.appendingPathComponent(id.uuidString + ".json") }

    func load(_ id: UUID) throws -> WorkoutTimeline? {
        let url = fileURL(id)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let attributes = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard attributes.isRegularFile == true, attributes.isSymbolicLink != true,
              let size = attributes.fileSize, size <= WorkoutTimeline.maximumFileBytes else { throw WorkoutTimeline.Failure.invalid }
        let data = try Data(contentsOf: url)
        guard data.count <= WorkoutTimeline.maximumFileBytes else { throw WorkoutTimeline.Failure.invalid }
        #if os(watchOS)
        let raw = data
        #else
        let raw = try SensorStorage.unpack(data)
        #endif
        let timeline = try JSONDecoder().decode(WorkoutTimeline.self, from: raw)
        try timeline.validate()
        guard timeline.id == id else { throw WorkoutTimeline.Failure.invalid }
        return timeline
    }

    func entries() throws -> [WorkoutTimeline] {
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .compactMap { url -> WorkoutTimeline? in
                guard let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent) else { return nil }
                return try load(id)
            }.sorted { $0.source.date > $1.source.date }
    }

    func retain(_ timeline: WorkoutTimeline) throws {
        try timeline.validate()
        let saved = try load(timeline.id)
        let next = try saved.map { try $0.merging(timeline) } ?? timeline
        guard saved != next else { return }
        let data = try JSONEncoder().encode(next)
        guard data.count <= WorkoutTimeline.maximumFileBytes else { throw WorkoutTimeline.Failure.invalid }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #if os(watchOS)
        let payload = data
        #else
        let payload = try SensorStorage.pack(data)
        #endif
        try payload.write(to: fileURL(timeline.id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func remove(_ id: UUID) throws {
        let url = fileURL(id)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}

enum WorkoutReportSensors {
    static let fileKind = "gymcount.report-sensor.v1"
    static let receiptKind = "gymcount.report-sensor.receipt.v1"
    static let capabilityKey = "report_sensors_version"
    static let maximumSegments = 1_000
}

struct WorkoutReportSensorSummary: Identifiable, Equatable {
    let source: WorkoutSync.Record
    let origin: Date?
    var id: UUID { source.id }
}

// Individual sensor blocks keep their original sample clocks and precision.
// A whole workout never pretends that its last block covers the full session.
final class WorkoutReportSensorArchive {
    let folder: URL
    init(folder: URL) { self.folder = folder }
    func fileURL(workoutID: UUID, segmentID: UUID) -> URL {
        folder.appendingPathComponent(workoutID.uuidString).appendingPathComponent(segmentID.uuidString + ".json")
    }
    func load(workoutID: UUID, segmentID: UUID) throws -> WorkoutTimeline? {
        let directory = folder.appendingPathComponent(workoutID.uuidString)
        guard FileManager.default.fileExists(atPath: directory.path) else { return nil }
        let values = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true, values.isSymbolicLink != true else { throw WorkoutTimeline.Failure.invalid }
        return try WorkoutTimelineArchive(folder: directory).load(segmentID)
    }
    func index(for source: WorkoutSync.Record) throws -> [WorkoutReportSensorSummary] {
        guard source.valid, source.workoutReport != nil else { throw WorkoutTimeline.Failure.invalid }
        let directory = folder.appendingPathComponent(source.id.uuidString)
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        let values = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true, values.isSymbolicLink != true else { throw WorkoutTimeline.Failure.invalid }
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
        guard files.count <= WorkoutReportSensors.maximumSegments else { throw WorkoutTimeline.Failure.invalid }
        var summaries: [WorkoutReportSensorSummary] = []
        for file in files {
            let summary = try autoreleasepool { () throws -> WorkoutReportSensorSummary in
                guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
                      let timeline = try load(workoutID: source.id, segmentID: id) else { throw WorkoutTimeline.Failure.invalid }
                try Self.validate(timeline, for: source)
                return .init(source: timeline.source, origin: timeline.origin)
            }
            summaries.append(summary)
        }
        let sorted = summaries.sorted { $0.source.date == $1.source.date ? $0.id.uuidString < $1.id.uuidString : $0.source.date < $1.source.date }
        guard zip(sorted, sorted.dropFirst()).allSatisfy({ left, right in
            right.source.date >= left.source.date.addingTimeInterval(left.source.duration - 0.001)
        }) else { throw WorkoutTimeline.Failure.conflicting }
        return sorted
    }
    func retain(_ timeline: WorkoutTimeline, for source: WorkoutSync.Record) throws {
        try retain(timeline, for: source, existing: index(for: source))
    }

    // Import uses its own index on the serial file queue so each existing segment is read once.
    func retain(_ timeline: WorkoutTimeline, for source: WorkoutSync.Record, existing: [WorkoutReportSensorSummary]) throws {
        try Self.validate(timeline, for: source)
        guard existing.contains(where: { $0.id == timeline.id }) || existing.count < WorkoutReportSensors.maximumSegments else { throw WorkoutTimeline.Failure.invalid }
        let start = timeline.source.date, end = start.addingTimeInterval(timeline.source.duration)
        guard existing.filter({ $0.id != timeline.id }).allSatisfy({ item in
            let otherEnd = item.source.date.addingTimeInterval(item.source.duration)
            return end <= item.source.date.addingTimeInterval(0.001) || otherEnd <= start.addingTimeInterval(0.001)
        }) else { throw WorkoutTimeline.Failure.conflicting }
        try WorkoutTimelineArchive(folder: folder.appendingPathComponent(source.id.uuidString)).retain(timeline)
    }
    func remove(_ workoutID: UUID) throws {
        let directory = folder.appendingPathComponent(workoutID.uuidString)
        if FileManager.default.fileExists(atPath: directory.path) { try FileManager.default.removeItem(at: directory) }
    }
    static func validate(_ timeline: WorkoutTimeline, for source: WorkoutSync.Record) throws {
        try timeline.validate()
        guard source.valid, let report = source.workoutReport, timeline.source.workoutReport == nil,
              timeline.source.date >= report.startedAt,
              timeline.source.date.addingTimeInterval(timeline.source.duration) <= report.endedAt.addingTimeInterval(0.001)
        else { throw WorkoutTimeline.Failure.conflicting }
        let end = timeline.source.date.addingTimeInterval(timeline.source.duration)
        let repetitions = report.sets.filter { $0.exercise.rawValue == timeline.source.exercise }.flatMap(\.repetitions)
            .filter { $0.completedAt >= timeline.source.date && $0.completedAt <= end }
        guard repetitions.count == timeline.source.totalReps else { throw WorkoutTimeline.Failure.conflicting }
        if !repetitions.isEmpty {
            guard repetitions.map(\.weight).max() == timeline.source.maxWeight,
                  timeline.source.totalWeight.map({ abs($0 - repetitions.reduce(0) { $0 + $1.weight }) < 0.001 }) ?? true
            else { throw WorkoutTimeline.Failure.conflicting }
        }
    }
}
