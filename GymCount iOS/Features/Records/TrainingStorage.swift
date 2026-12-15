import Foundation

struct TrainingStorage {
    var records: Int64 = 0
    var sensors: Int64 = 0
    var videos: Int64 = 0
    var samples: Int64 = 0
    var otherCaptures: Int64 = 0
    var uncompressed = [URL]()
    var total: Int64 { records + sensors + videos + samples + otherCaptures }

    static func children(_ directory: URL) throws -> [URL] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: directory.path) else { return [] }
        let flags = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard flags.isDirectory == true, flags.isSymbolicLink != true else { throw RecordFileError.invalid }
        return try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
    }

    static func scan(records: URL, captures: URL?) throws -> Self {
        var result = Self()
        func visit(_ root: URL, capture: Bool, depth: Int = 0, trace: Bool = false) throws {
            guard depth <= 5 else { throw RecordFileError.invalid }
            for url in try children(root) {
                let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .fileSizeKey, .isSymbolicLinkKey])
                if info.isSymbolicLink == true { continue }
                if info.isDirectory == true {
                    let archive = depth == 0 && ["Timelines", "ReportSensors"].contains(url.lastPathComponent)
                    try visit(url, capture: capture, depth: depth + 1, trace: trace || archive)
                } else if info.isRegularFile == true {
                    let bytes = Int64(info.fileSize ?? 0)
                    if capture {
                        switch url.lastPathComponent {
                        case "video.mov": result.videos += bytes
                        case "motion.json", "uploaded-motion.json": result.samples += bytes
                        default: result.otherCaptures += bytes
                        }
                    } else if trace {
                        result.sensors += bytes
                        if url.pathExtension == "json", UUID(uuidString: url.deletingPathExtension().lastPathComponent) != nil {
                            let handle = try FileHandle(forReadingFrom: url)
                            defer { try? handle.close() }
                            if try handle.read(upToCount: SensorStorage.signature.count) != SensorStorage.signature {
                                result.uncompressed.append(url)
                            }
                        }
                    } else { result.records += bytes }
                }
            }
        }
        try visit(records, capture: false)
        if let captures { try visit(captures, capture: true) }
        return result
    }

    // Only called on the serial workout I/O queue, one segment at a time.
    static func compress(_ url: URL) throws -> Int64 {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return 0 }
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true,
              let size = values.fileSize, size <= WorkoutTimeline.maximumFileBytes else { throw RecordFileError.invalid }
        let raw = try Data(contentsOf: url)
        guard !raw.starts(with: SensorStorage.signature) else { return 0 }
        let trace = try JSONDecoder().decode(WorkoutTimeline.self, from: raw)
        guard trace.id == UUID(uuidString: url.deletingPathExtension().lastPathComponent) else { throw RecordFileError.invalid }
        try trace.validate()
        let packed = try SensorStorage.pack(raw)
        guard packed.count < raw.count else { return 0 }
        guard try Data(contentsOf: url) == raw else { throw RecordFileError.unavailable }
        try packed.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return Int64(raw.count - packed.count)
    }
}
