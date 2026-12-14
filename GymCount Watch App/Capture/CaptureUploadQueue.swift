#if DEBUG || GYMCOUNT_CAPTURE
import Foundation

// Keep the original bytes for retries. Only a 201 acknowledges a queued capture.
@MainActor
struct CaptureUploadQueue {
    let folder: URL
    let send: (URLRequest) async throws -> (Data, URLResponse)

    func file(for id: UUID) -> URL {
        folder.appendingPathComponent(id.uuidString + ".json")
    }

    func files() -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }) ?? []
    }

    func save(_ record: CaptureRecord) throws -> Bool {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        var directory = folder; try directory.setResourceValues(values)
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let encoded = try encoder.encode(record)
        guard encoded.count <= 16 * 1024 * 1024 else { return false }
        try encoded.write(to: file(for: record.session_id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return true
    }

    func upload(_ file: URL) async throws -> Int {
        var req = URLRequest(url: URL(string: "https://api.flyingrtx.com/api/v1/gymcount/sessions")!)
        req.httpMethod = "POST"; req.timeoutInterval = 45
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try Data(contentsOf: file)
        let (_, response) = try await send(req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 201 { try FileManager.default.removeItem(at: file) }
        return status
    }
}
#endif
