import Foundation

extension CaptureCloudUpload {
    // Retries reuse the exact sample bytes accepted before video transfer.
    static func submitSamples(id: UUID, localSensor: URL, confirmedSensor: URL,
                              hasCloudRecord: Bool) async throws -> (SensorReply, Int?, Bool) {
        let (sensorData, uploadedCount, hasConfirmedSamples) = try await WorkoutFileIO.shared.perform { () -> (Data, Int?, Bool) in
            let hasConfirmedSamples = FileManager.default.fileExists(atPath: confirmedSensor.path)
            let bytes = try Data(contentsOf: hasConfirmedSamples ? confirmedSensor : localSensor)
            let count = ((try JSONSerialization.jsonObject(with: bytes)) as? [String: Any])?["actual_count"] as? Int
            return (bytes, count, hasConfirmedSamples)
        }
        let checkExistingVideo = hasCloudRecord || hasConfirmedSamples
        let data = try await CaptureCloudUpload.post("sessions", body: sensorData)
        let reply = try JSONDecoder().decode(CaptureCloudUpload.SensorReply.self, from: data)
        guard reply.session_id == id else { throw CaptureError.text(String(localized: "采样关联失败，请重试")) }
        try await WorkoutFileIO.shared.perform { try sensorData.write(to: confirmedSensor, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        return (reply, uploadedCount, checkExistingVideo)
    }
}
