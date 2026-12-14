import Foundation

// A single time coordinate is shared by the curves, event rail and repetition list.
// Channel names describe the measurements actually recorded by Core Motion.
enum WorkoutSensorChannel: String, CaseIterable, Identifiable {
    case acceleration, userAcceleration, rotation, attitude, gravity, magneticField
    var id: String { rawValue }
    var title: String { switch self {
        case .acceleration: String(localized: "加速度")
        case .userAcceleration: String(localized: "去重力加速度")
        case .rotation: String(localized: "旋转速率")
        case .attitude: String(localized: "姿态角")
        case .gravity: String(localized: "重力")
        case .magneticField: String(localized: "融合磁场")
    } }
    var unit: String { switch self {
        case .acceleration, .userAcceleration, .gravity: "g"
        case .rotation: "rad/s"
        case .attitude: "°"
        case .magneticField: "µT"
    } }
    var axes: [String] { self == .attitude ? ["Roll", "Pitch", "Yaw"] : ["X", "Y", "Z"] }
    static func available(in timeline: WorkoutTimeline) -> [Self] {
        var result: [Self] = timeline.acceleration.isEmpty ? [] : [.acceleration]
        if !timeline.motion.isEmpty { result += [.userAcceleration, .rotation, .attitude, .gravity] }
        if timeline.motion.contains(where: { $0.magneticField != nil }) { result.append(.magneticField) }
        return result
    }
    func vectors(in timeline: WorkoutTimeline) -> [WorkoutSensorVector] {
        switch self {
        case .acceleration: return timeline.acceleration.map { .init(t: $0.t, x: $0.x, y: $0.y, z: $0.z) }
        case .userAcceleration: return timeline.motion.map { .init(t: $0.t, x: $0.userAcceleration.x, y: $0.userAcceleration.y, z: $0.userAcceleration.z) }
        case .rotation: return timeline.motion.map { .init(t: $0.t, x: $0.rotationRate.x, y: $0.rotationRate.y, z: $0.rotationRate.z) }
        case .attitude: return timeline.motion.map { .init(t: $0.t, x: $0.attitude.x * 180 / .pi, y: $0.attitude.y * 180 / .pi, z: $0.attitude.z * 180 / .pi) }
        case .gravity: return timeline.motion.map { .init(t: $0.t, x: $0.gravity.x, y: $0.gravity.y, z: $0.gravity.z) }
        case .magneticField: return timeline.motion.compactMap { sample in sample.magneticField.map { .init(t: sample.t, x: $0.x, y: $0.y, z: $0.z) } }
        }
    }
}

struct WorkoutSensorVector {
    let t: Double
    let x: Double
    let y: Double
    let z: Double
    subscript(axis: Int) -> Double { axis == 0 ? x : axis == 1 ? y : z }
}

enum WorkoutEventSource: String, CaseIterable, Identifiable {
    case detected, reference, feedback
    var id: String { rawValue }
    var title: String { switch self {
        case .detected: String(localized: "识别打点")
        case .reference: String(localized: "人工标注")
        case .feedback: String(localized: "震动请求")
    } }
    var symbol: String { switch self {
        case .detected: "circle.fill"
        case .reference: "diamond.fill"
        case .feedback: "waveform.path"
    } }
    func times(in timeline: WorkoutTimeline) -> [Double] { switch self {
        case .detected: timeline.detectedEvents
        case .reference: timeline.referenceEvents ?? []
        case .feedback: timeline.feedbackEvents ?? []
    } }
    static func available(in timeline: WorkoutTimeline) -> [Self] {
        allCases.filter { !$0.times(in: timeline).isEmpty }
    }
}

struct WorkoutCurvePoint: Identifiable {
    let index: Int
    let axis: Int
    let time: Double
    let value: Double
    let segment: Int
    var id: Int { index * 3 + axis }
    var series: String { "\(axis)-\(segment)" }
}
