#if GYMCOUNT_SYNC
import Foundation
import Combine

@MainActor
final class PhoneLiveMotion: ObservableObject {
    struct Marker {
        let id: UUID
        let time: Double
    }

    nonisolated static let window: Double = 20
    private static let frameLimit = 320
    @Published private(set) var frames: [LiveMotionPacket.Frame] = []
    @Published private(set) var markers: [Marker] = []
    private var workoutID: UUID?

    func selectWorkout(_ id: UUID?) {
        guard id != workoutID else { return }
        workoutID = id
        frames = []
        markers = []
    }

    func accept(_ packet: LiveMotionPacket) {
        guard packet.workoutID == workoutID else { return }
        let lastTime = frames.last?.time ?? 0
        guard let latest = packet.frames.last?.time, latest > lastTime else { return }
        let cutoff = latest - Self.window
        // Packets arrive in timestamp order; a retransmission can overlap the window.
        let incoming = packet.frames.drop { $0.time <= lastTime || $0.time < cutoff }.suffix(Self.frameLimit)
        let retained = frames.drop { $0.time < cutoff }.suffix(Self.frameLimit - incoming.count)
        var next: [LiveMotionPacket.Frame] = []
        next.reserveCapacity(retained.count + incoming.count)
        next.append(contentsOf: retained)
        next.append(contentsOf: incoming)
        frames = next
    }

    func mark(id: UUID, at time: Double) {
        guard !markers.contains(where: { $0.id == id }) else { return }
        markers = Array((markers + [Marker(id: id, time: time)]).suffix(64))
    }
}
#endif
