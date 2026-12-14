import Foundation

struct CaptureSample: Encodable {
    let t: Double
    let received_t: Double
    let x: Double
    let y: Double
    let z: Double
}

struct CaptureVector: Encodable {
    let x: Double
    let y: Double
    let z: Double
}

struct CaptureQuaternion: Encodable {
    let x: Double
    let y: Double
    let z: Double
    let w: Double
}

struct CaptureMotion: Encodable {
    let t: Double
    let received_t: Double
    let gravity: CaptureVector
    let user_acceleration: CaptureVector
    let rotation_rate: CaptureVector
    let attitude: CaptureVector // roll, pitch, yaw in radians
    let quaternion: CaptureQuaternion
    let magnetic_field: CaptureVector
    let magnetic_field_accuracy: Int
    let heading: Double
}

struct CaptureAvailability: Encodable {
    let gyroscope: Bool
    let device_motion: Bool
    let magnetometer: Bool
}

struct CaptureRecord: Encodable {
    let schema_version = 2
    let session_id: UUID
    let started_at: Date
    let exercise: String
    var actual_count: Int
    let detected_count: Int
    let duration_seconds: Double
    let sample_rate_hz = 40.0
    let acceleration_unit = "g"
    let rotation_unit = "rad/s"
    let attitude_unit = "rad"
    let magnetic_field_unit = "uT"
    let attitude_reference_frame = "xArbitraryZVertical"
    let wrist: String
    let watch_crown: String
    let pace: String
    let watch_model: String
    let os_version: String
    let app_version: String
    let algorithm_version: String
    let participant_id: UUID
    var notes: String
    let samples: [CaptureSample]
    let gyroscope_samples: [CaptureSample]
    let motion_samples: [CaptureMotion]
    let magnetometer_samples: [CaptureSample]
    let sensor_availability: CaptureAvailability
    let detected_events: [Double]
    var feedback_events: [Double]? = nil
    var feedback_algorithm_version: String? = nil
    let reference_events_truncated: Bool
}
