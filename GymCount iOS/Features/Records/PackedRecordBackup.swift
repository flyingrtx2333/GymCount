import Foundation
import CryptoKit

// Large exports are valid JSON with one independent base64 block per line.
// A private, read-only mapping outlives the file picker's security scope.
struct PackedRecordBackup {
    enum Block: Codable {
        case timeline(WorkoutTimeline)
        case sensor(RecordReportSensorBackup)
    }

    static let prefix = Data("{\"format\":\"com.flyingrtx.powerreps.records\",\"version\":5,\"blocks\":[\n".utf8)
    static let maxFile = 2 * 1024 * 1024 * 1024
    static let maxExpanded = 4 * 1024 * 1024 * 1024
    private static let blockLimit = WorkoutTimeline.maximumFileBytes + 4096
    private static let maxBlocks = 100_000
    private let bytes: Data
    private let ranges: [Range<Int>]

    private static func trailer(_ digest: SHA256.Digest) -> Data {
        Data(("\n],\"sha256\":\"" + Data(digest).base64EncodedString() + "\"}").utf8)
    }

    static func write(header: Data, to url: URL, enumerate: ((Block) throws -> Void) throws -> Void) throws {
        try prefix.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        var hash = SHA256()
        var expanded = 0
        var count = prefix.count
        var blocks = 0
        func append(_ raw: Data) throws {
            let limit = blocks == 0 ? PhoneWorkoutStore.maximumBackupBytes : blockLimit
            guard raw.count <= limit, blocks < maxBlocks else { throw RecordFileError.tooLarge }
            blocks += 1
            // A header or wrapped trace can exceed the device segment limit.
            // Such blocks remain raw; the envelope digest still covers them.
            let block = raw.count > WorkoutTimeline.maximumFileBytes ? raw : try SensorStorage.pack(raw)
            var line = Data((expanded == 0 ? "\"" : ",\n\"").utf8)
            line.append(block.base64EncodedData())
            line.append(34)
            expanded += raw.count
            count += line.count
            guard expanded <= maxExpanded, count + 128 <= maxFile else { throw RecordFileError.tooLarge }
            hash.update(data: line)
            try handle.write(contentsOf: line)
        }
        try append(header)
        try enumerate { block in try autoreleasepool { try append(JSONEncoder().encode(block)) } }
        try handle.write(contentsOf: trailer(hash.finalize()))
        try handle.synchronize()
        try handle.close()
    }

    static func read(_ bytes: Data) throws -> (RecordBackup, PackedRecordBackup?) {
        guard bytes.count <= maxFile else { throw RecordFileError.tooLarge }
        guard bytes.starts(with: prefix) else {
            guard bytes.count <= PhoneWorkoutStore.maximumBackupBytes else { throw RecordFileError.tooLarge }
            guard let backup = try? JSONDecoder().decode(RecordBackup.self, from: bytes) else { throw RecordFileError.invalid }
            try PhoneWorkoutStore.validateBackup(backup)
            return (backup, nil)
        }
        var start = bytes.startIndex + prefix.count
        var ranges = [Range<Int>]()
        while let end = bytes.range(of: Data([10]), in: start..<bytes.endIndex)?.lowerBound {
            let limit = ranges.isEmpty ? PhoneWorkoutStore.maximumBackupBytes : blockLimit
            let last = bytes[end - 1] != 44
            let quote = last ? end - 1 : end - 2
            guard quote > start + 1, bytes[start] == 34, bytes[quote] == 34,
                  quote - start <= ((limit + 2) / 3) * 4 + 1, ranges.count < maxBlocks else { throw RecordFileError.invalid }
            ranges.append(start + 1 ..< quote)
            if last {
                let hash = SHA256.hash(data: bytes[(bytes.startIndex + prefix.count)..<end])
                guard bytes[end...].elementsEqual(trailer(hash)) else { throw RecordFileError.invalid }
                let packed = Self(bytes: bytes, ranges: ranges)
                let header = try JSONDecoder().decode(RecordBackup.self, from: packed.decode(ranges[0]))
                guard header.version == 4, header.timelines == nil, header.reportSensors == nil else { throw RecordFileError.invalid }
                try PhoneWorkoutStore.validateBackup(header)
                try packed.enumerate(header) { _ in }
                return (header, packed)
            }
            start = end + 1
        }
        throw RecordFileError.invalid
    }

    private func decode(_ range: Range<Int>) throws -> Data {
        let limit = range == ranges.first ? PhoneWorkoutStore.maximumBackupBytes : Self.blockLimit
        guard let data = Data(base64Encoded: bytes.subdata(in: range)), data.count <= limit else {
            throw RecordFileError.invalid
        }
        return try SensorStorage.unpack(data)
    }

    func enumerate(_ header: RecordBackup, consume: (Block) throws -> Void) throws {
        let records = Dictionary(uniqueKeysWithValues: header.snapshot.history.map { ($0.id, $0) })
        var ids = Set<UUID>(), segments = Set<UUID>()
        var counts = [UUID: Int]()
        var expanded = try decode(ranges[0]).count
        for range in ranges.dropFirst() {
            try autoreleasepool {
                let raw = try decode(range)
                expanded += raw.count
                guard expanded <= Self.maxExpanded else { throw RecordFileError.tooLarge }
                let block = try JSONDecoder().decode(Block.self, from: raw)
                switch block {
                case .timeline(let trace):
                    guard ids.insert(trace.id).inserted, let record = records[trace.id] else { throw RecordFileError.invalid }
                    guard try JSONEncoder().encode(trace).count <= WorkoutTimeline.maximumFileBytes else { throw RecordFileError.invalid }
                    try trace.validate()
                    try PhoneWorkoutStore.validate(trace, for: record)
                case .sensor(let sensor):
                    counts[sensor.workoutID, default: 0] += 1
                    guard counts[sensor.workoutID, default: 0] <= WorkoutReportSensors.maximumSegments,
                          segments.insert(sensor.timeline.id).inserted, let record = records[sensor.workoutID] else {
                        throw RecordFileError.invalid
                    }
                    guard try JSONEncoder().encode(sensor.timeline).count <= WorkoutTimeline.maximumFileBytes else { throw RecordFileError.invalid }
                    try WorkoutReportSensorArchive.validate(sensor.timeline, for: PhoneWorkoutStore.reportSource(record))
                }
                try consume(block)
            }
        }
    }
}

struct RecordRestorePreview: Identifiable {
    let id = UUID()
    let backup: RecordBackup
    var packed: PackedRecordBackup? = nil
    let added: Int
    let skipped: Int
    let drafts: Int
    let recoverable: Int
    let draftsIncludingDeleted: Int
}
