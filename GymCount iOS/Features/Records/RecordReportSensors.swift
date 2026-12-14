import SwiftUI

// Load only the selected recording block. Each block keeps its own sample clock;
// labels add its offset from the whole workout so pauses and exercise changes
// never collapse onto the same zero on the report's timeline.
struct RecordReportSensors: View {
    let id: UUID
    let startedAt: Date
    let sets: [WorkoutReport.SetRecord]
    @EnvironmentObject private var store: PhoneWorkoutStore
    #if GYMCOUNT_SYNC
    @EnvironmentObject private var capture: PhoneCaptureStore
    #endif
    @State private var segments: [WorkoutReportSensorSummary] = []
    @State private var selectedSegmentID: UUID?
    @State private var timeline: WorkoutTimeline?
    @State private var loadingIndex = true
    @State private var loadingSegment = false
    @State private var indexFailed = false
    @State private var segmentFailed = false
    @State private var reloadID = UUID()
    @State private var requestedSensors = false

    private var selection: WorkoutReportSensorSummary? {
        segments.first { $0.id == selectedSegmentID }
    }

    var body: some View {
        // Keep the loading tasks on one stable view. A Group distributes its
        // modifiers to each conditional branch, which would restart loading
        // whenever clearing/replacing timeline swaps the visible branch.
        VStack(alignment: .leading, spacing: 0) {
            if !indexFailed, let timeline, let selection, timeline.id == selection.id {
                RecordWorkoutTimeline(timeline: timeline, title: String(localized: "传感器"),
                                      timeOffset: (timeline.origin ?? selection.origin).map { $0.timeIntervalSince(startedAt) } ?? 0,
                                      usesSegmentTime: timeline.origin == nil && selection.origin == nil,
                                      segmentPicker: segments.count > 1 ? AnyView(segmentMenu) : nil,
                                      setRegions: regions(for: timeline, selection: selection))
                    .id(selection.id)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "传感器")).font(Studio.Fonts.section)
                    if segments.count > 1 { segmentMenu }
                    if loadingIndex || loadingSegment {
                        ProgressView().frame(minHeight: Studio.controlHeight)
                            .accessibilityLabel(String(localized: "正在读取采样"))
                            .accessibilityIdentifier("report-sensor-loading")
                    } else if indexFailed || segmentFailed {
                        HStack(spacing: 12) {
                            Text(String(localized: "采样无法读取")).foregroundStyle(Studio.muted)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Button(String(localized: "重试")) { reloadID = UUID() }
                                .frame(minHeight: Studio.controlHeight)
                                .accessibilityIdentifier("report-sensor-retry")
                        }.font(Studio.Fonts.body)
                    } else {
                        missingSamples
                    }
                }.padding(.vertical, 8)
            }
        }
        .task(id: "\(id)/\(store.timelineRevision)/\(reloadID)") { await loadIndex() }
        .task(id: "\(selectedSegmentID?.uuidString ?? "none")/\(store.timelineRevision)/\(reloadID)") { await loadSelectedSegment() }
    }

    private func regions(for timeline: WorkoutTimeline, selection: WorkoutReportSensorSummary) -> [RecordSetRegion] {
        // The segment's source date is not the first sample's clock anchor.
        // Without the retained origin, keep the curves on segment time only.
        guard let origin = timeline.origin ?? selection.origin,
              let exercise = ExerciseType(rawValue: timeline.source.exercise) else { return [] }
        return RecordSetRegion.make(sets: sets, origin: origin, exercise: exercise)
    }

    private var segmentMenu: some View {
        Menu {
            ForEach(segments) { segment in
                Button {
                    selectedSegmentID = segment.id
                } label: {
                    if segment.id == selectedSegmentID {
                        Label(segmentTitle(segment), systemImage: "checkmark")
                    } else { Text(segmentTitle(segment)) }
                }.accessibilityIdentifier("report-sensor-segment-\(segment.id)")
            }
        } label: {
            HStack(spacing: 6) {
                if let selection { Text(segmentTitle(selection)) }
                Image(systemName: "chevron.down").font(Studio.Fonts.axis)
            }.font(Studio.Fonts.control).frame(minHeight: Studio.controlHeight)
        }.accessibilityLabel(String(localized: "采样段"))
            .accessibilityValue(selection.map(segmentTitle) ?? "")
            .accessibilityIdentifier("report-sensor-segments")
    }

    private func segmentTitle(_ segment: WorkoutReportSensorSummary) -> String {
        let name = ExerciseType(rawValue: segment.source.exercise)?.displayName ?? String(localized: "训练")
        guard let origin = segment.origin else { return name }
        let elapsed = max(0, origin.timeIntervalSince(startedAt))
        let time = Duration.seconds(elapsed).formatted(.time(pattern: .minuteSecond))
        return name + " · " + time
    }

    private var missingSamples: some View {
        HStack(spacing: 12) {
            #if GYMCOUNT_SYNC
            Text(missingStatus).foregroundStyle(Studio.muted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("report-sensor-missing-status")
            Spacer(minLength: 0)
            Button(String(localized: "同步")) {
                capture.requestWorkoutHistory(force: true, timelineID: id)
            }.frame(minWidth: Studio.controlHeight, minHeight: Studio.controlHeight)
                .accessibilityIdentifier("report-sensor-sync")
            #else
            Text(String(localized: "无传感器采样")).foregroundStyle(Studio.muted)
                .accessibilityIdentifier("report-sensor-missing-status")
            #endif
        }.font(Studio.Fonts.body)
    }

    #if GYMCOUNT_SYNC
    private var missingStatus: String {
        if capture.unavailableTimelineIDs.contains(id) { return String(localized: "无传感器采样") }
        switch capture.workoutSyncState {
        case .idle, .succeeded: return String(localized: "未接收采样")
        case .failed: return capture.workoutSyncMessage
        default: return capture.workoutSyncState.title
        }
    }
    #endif

    @MainActor private func loadIndex() async {
        loadingIndex = true
        do {
            let result = try await store.loadReportSensorIndex(id)
            guard !Task.isCancelled else { return }
            segments = result
            if !result.contains(where: { $0.id == selectedSegmentID }) {
                selectedSegmentID = result.first?.id
                timeline = nil
                segmentFailed = false
            }
            indexFailed = false; loadingIndex = false
            #if GYMCOUNT_SYNC
            if !requestedSensors {
                requestedSensors = true
                capture.requestWorkoutHistory(force: result.isEmpty, timelineID: id)
            }
            #endif
        } catch {
            guard !Task.isCancelled else { return }
            timeline = nil; indexFailed = true; loadingIndex = false
        }
    }

    @MainActor private func loadSelectedSegment() async {
        guard let selectedSegmentID else { loadingSegment = false; return }
        loadingSegment = true
        timeline = nil
        do {
            let result = try await store.loadReportSensor(id, segmentID: selectedSegmentID)
            guard !Task.isCancelled, self.selectedSegmentID == selectedSegmentID else { return }
            timeline = result
            segmentFailed = false; loadingSegment = false
        } catch {
            guard !Task.isCancelled, self.selectedSegmentID == selectedSegmentID else { return }
            segmentFailed = true; loadingSegment = false
        }
    }
}
