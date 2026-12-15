#if GYMCOUNT_SYNC && (DEBUG || GYMCOUNT_INTERNAL_CAPTURE)
import Foundation

struct UploadedCaptureCleanup {
    struct Stamp: Equatable {
        let size: Int
        let modified: Date
        let inode: UInt64
        init(_ file: URL) throws {
            let a = try FileManager.default.attributesOfItem(atPath: file.path)
            guard a[.type] as? FileAttributeType == .typeRegular,
                  let size = a[.size] as? NSNumber, size.intValue > 0,
                  let date = a[.modificationDate] as? Date,
                  let inode = a[.systemFileNumber] as? NSNumber else { throw RecordFileError.invalid }
            self.size = size.intValue
            modified = date
            self.inode = inode.uint64Value
        }
    }
    let id: UUID
    let files: [String: Stamp]
    var bytes: Int64 { files.reduce(0) { $0 + ($1.key == "manifest.json" ? 0 : Int64($1.value.size)) } }

    private static func stamps(_ folder: URL) throws -> [String: Stamp] {
        let expected: Set<String> = ["manifest.json", "video.mov", "motion.json", "uploaded-motion.json"]
        let urls = try TrainingStorage.children(folder)
        guard Set(urls.map(\.lastPathComponent)) == expected else { throw RecordFileError.invalid }
        var result = [String: Stamp]()
        for url in urls { result[url.lastPathComponent] = try Stamp(url) }
        return result
    }

    // Never infer a successful video upload from the existence of the samples receipt.
    static func inspect(_ folder: URL) throws -> Self? {
        let files = try stamps(folder)
        let item = try JSONDecoder().decode(VideoCaptureManifest.self, from: Data(contentsOf: folder.appendingPathComponent("manifest.json")))
        guard item.id.uuidString == folder.lastPathComponent, item.cloudUploadComplete,
              item.videoComplete, item.sensorComplete, item.actualCount != nil, (item.cloudRecordID ?? 0) > 0,
              item.error == nil, let uploaded = item.cloudVideoUploadedAt,
              files.allSatisfy({ $0.value.modified <= uploaded.addingTimeInterval($0.key == "manifest.json" ? 1 : 0) }),
              let local = files["motion.json"], local.size <= 64 * 1024 * 1024,
              files["uploaded-motion.json"]?.size == local.size else { return nil }
        let bytes = try Data(contentsOf: folder.appendingPathComponent("motion.json"))
        guard try bytes == Data(contentsOf: folder.appendingPathComponent("uploaded-motion.json")),
              let json = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              (json["session_id"] as? String)?.uppercased() == item.id.uuidString,
              json["actual_count"] as? Int == item.actualCount else { return nil }
        return Self(id: item.id, files: files)
    }

    static func eligible(in root: URL, ids: Set<UUID>) throws -> [Self] {
        try TrainingStorage.children(root).compactMap { folder in
            guard let id = UUID(uuidString: folder.lastPathComponent), ids.contains(id) else { return nil }
            return autoreleasepool { try? inspect(folder) }
        }
    }

    // The caller rechecks live state on MainActor. Only unlink the three confirmed payloads.
    func clean(in root: URL) throws {
        let folder = root.appendingPathComponent(id.uuidString)
        guard try Self.stamps(folder) == files else { throw RecordFileError.unavailable }
        let manager = FileManager.default
        let manifest = folder.appendingPathComponent("manifest.json")
        let receipt = folder.appendingPathComponent("receipt.json")
        try manager.moveItem(at: manifest, to: receipt)
        do {
            for name in ["video.mov", "motion.json", "uploaded-motion.json"] {
                try manager.removeItem(at: folder.appendingPathComponent(name))
            }
        } catch {
            try? manager.moveItem(at: receipt, to: manifest)
            throw error
        }
    }
}
#endif
