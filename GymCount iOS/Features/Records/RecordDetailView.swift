import SwiftUI

struct RecordDetailView: View {
    #if DEBUG || GYMCOUNT_INTERNAL_LEADERBOARD
    @EnvironmentObject private var leaderboard: WeeklyLeaderboard
    @State private var showingLeaderboard = false
    #endif
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var store: PhoneWorkoutStore
    @EnvironmentObject private var journey: CompanionMemoryStore
    private var companion = CompanionPreferences()
    #if GYMCOUNT_SYNC
    @EnvironmentObject private var capture: PhoneCaptureStore
    #endif
    @State private var timeline: WorkoutTimeline?
    @State private var showSensors = false
    @State private var selectedSet: UUID?
    @State private var timelineFailed = false
    @State private var timelineLoading = true
    @State private var timelineLoadID = UUID()
    @State private var requestedTimeline = false
    let id: UUID
    var edit: (PhoneTrainingSession) -> Void
    var delete: (PhoneTrainingSession) -> Void

    private func tempoSection<Sensors: View>(_ tempo: RepTempo?, sets: [WorkoutReport.SetRecord] = [],
                                             @ViewBuilder sensors: @escaping () -> Sensors) -> some View {
        Section {
            if tempo != nil || sets.count > 1 {
                RecordTempoTimeline(tempo: tempo, sets: sets, selection: $selectedSet)
                    .listRowInsets(EdgeInsets(top: 4, leading: Studio.inset, bottom: 2, trailing: Studio.inset))
            }
            DisclosureGroup(isExpanded: $showSensors, content: sensors) {
                Label(String(localized: "传感器数据"), systemImage: "waveform.path")
                    .font(.body.weight(.semibold)).frame(minHeight: 52)
                    .accessibilityIdentifier("record-sensors-disclosure")
            }
            .padding(.horizontal, 4)
            .overlay(alignment: .bottom) { Studio.line.frame(height: Studio.hairline) }
        }
        .listRowInsets(EdgeInsets(top: 4, leading: Studio.inset, bottom: 12, trailing: Studio.inset))
        .listRowBackground(Color.clear).listRowSeparator(.hidden)
    }

    var body: some View {
        Group {
            if let item = store.history.first(where: { $0.id == id }) {
                List {
                    if let error = store.storageError { Text(error).foregroundStyle(.red) }
                    Section {
                        VStack(alignment: .leading, spacing: 14) {
                            RecordDetailHeader(item: item)
                            if companion.isShown,
                               let entry = journey.insights.journal.first(where: { $0.id == item.id }),
                               let cue = journey.dialogue.highlight(entry) {
                                let actor = CompanionPersonality(character: companion.character, bond: .init(days: entry.sharedDay))
                                Text(actor.line(cue, turn: entry.day % 5))
                                    .font(Studio.Fonts.body).foregroundStyle(Studio.accent)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityIdentifier("companion-highlight")
                            }
                        }
                    }.listRowInsets(EdgeInsets(top: 0, leading: Studio.inset, bottom: 10, trailing: Studio.inset))
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    #if DEBUG || GYMCOUNT_INTERNAL_LEADERBOARD
                    if leaderboard.enabled, let rank = leaderboard.rank, let week = leaderboard.week,
                       week.contains(item.startTime), item.watchSummary != nil {
                        Button { showingLeaderboard = true } label: {
                            HStack {
                                Label("每周训练榜", systemImage: "trophy")
                                Spacer()
                                Text(verbatim: "#"+String(rank))
                                if leaderboard.gain > 0, leaderboard.improvedWorkoutID == item.id { Text(verbatim: "↑"+String(leaderboard.gain)) }
                            }
                        }.sheet(isPresented: $showingLeaderboard) { WeeklyLeaderboardView() }
                    }
                    #endif
                    if let report = item.workoutReport {
                        let sets = item.reportMatchesCorrection ? report.sets : []
                        let current = sets.first { $0.id == selectedSet } ?? sets.first
                        tempoSection(current.flatMap { RepTempo(set: $0, pauses: report.pauses) }, sets: sets) {
                            if item.reportMatchesCorrection, let bins = SessionHeatBins(report: report) {
                                RecordSessionHeatmap(bins: bins)
                            }
                            RecordReportSensors(id: item.id, startedAt: item.startTime, sets: report.sets)
                        }
                        Section {
                            RecordWholeWorkoutReport(report: report, selectedSet: $selectedSet,
                                                     sourceMatches: item.reportMatchesCorrection, history: store.history,
                                                     groupingEdited: item.reportGrouping != nil, hasSetEdits: item.setCorrections != nil,
                                                     restoreValues: { store.restoreReportValues(id: item.id) },
                                                     saveGrouping: { store.updateReportGrouping(id: item.id, groups: $0) })
                        }.listRowInsets(EdgeInsets(top: 0, leading: Studio.inset, bottom: 12, trailing: Studio.inset))
                            .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    } else if let timeline, timeline.id == item.id {
                        tempoSection(item.reportMatchesCorrection ? RepTempo(timeline: timeline) : nil) {
                            if item.reportMatchesCorrection, !timeline.isPartial,
                               let bins = SessionHeatBins(duration: timeline.duration, completions: timeline.detectedEvents) {
                                RecordSessionHeatmap(bins: bins)
                            }
                            RecordWorkoutTimeline(timeline: timeline)
                        }
                    } else if timelineLoading && item.isSummary && item.workoutReport == nil {
                        Section { ProgressView(String(localized: "时间轴")).accessibilityIdentifier("timeline-loading") }
                            .listRowBackground(Color.clear)
                    } else if timelineFailed {
                        Section {
                            HStack {
                                Text(String(localized: "时间轴无法读取")).foregroundStyle(Studio.muted)
                                Spacer()
                                Button(String(localized: "重试")) { timelineLoadID = UUID() }
                                    .frame(minHeight: Studio.controlHeight).accessibilityIdentifier("timeline-retry")
                            }
                        }.listRowBackground(Color.clear)
                    } else if item.workoutReport == nil && (item.watchSummary != nil || item.legacySummary != nil) {
                        Section {
                            missingTimeline
                        }.listRowInsets(EdgeInsets(top: 8, leading: Studio.inset, bottom: 8, trailing: Studio.inset))
                            .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    }
                    if !item.isSummary {
                        ForEach(item.exercises, id: \.self) { exercise in
                            Section {
                                ForEach(Array(item.sets.filter { $0.exercise == exercise }.enumerated()), id: \.element.id) { index, set in
                                    HStack {
                                        Text("\(index + 1)").foregroundStyle(Studio.muted)
                                        Spacer()
                                        if exercise.equipment == .bodyweight {
                                            Text("\(set.reps) 次").monospacedDigit()
                                        } else {
                                            Text("\(set.weight.formatted()) 公斤 × \(set.reps) 次").monospacedDigit()
                                        }
                                    }.frame(minHeight: 28)
                                        .accessibilityElement(children: .ignore)
                                        .accessibilityLabel(String(localized: "第 \(index + 1) 组"))
                                        .accessibilityValue(exercise.equipment == .bodyweight ? String(localized: "\(set.reps) 次") :
                                            String(localized: "\(set.weight.formatted()) 公斤 · \(set.reps) 次"))
                                        .accessibilityIdentifier("record-set-\(index + 1)")
                                }
                            } header: { RecordExerciseLabel(exercise: exercise, size: 48) }
                                .listRowInsets(EdgeInsets(top: 12, leading: Studio.inset, bottom: 12, trailing: Studio.inset))
                                .listRowBackground(Color.clear)
                        }
                    }
                    if let note = item.note, !note.isEmpty {
                        Section(String(localized: "备注")) { Text(note).textSelection(.enabled) }
                            .listRowInsets(EdgeInsets(top: 12, leading: Studio.inset, bottom: 12, trailing: Studio.inset))
                            .listRowBackground(Color.clear)
                    }
                }.listStyle(.plain)
                    .listSectionSpacing(8)
                    .contentMargins(.top, 0, for: .scrollContent)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(String(localized: "编辑")) { edit(item) }.accessibilityIdentifier("edit-record")
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Menu {
                                Button(String(localized: "删除记录"), role: .destructive) { delete(item) }
                                    .accessibilityIdentifier("delete-record")
                            } label: { Image(systemName: "ellipsis").frame(width: Studio.controlHeight, height: Studio.controlHeight) }
                                .accessibilityLabel(String(localized: "更多操作")).accessibilityIdentifier("record-more-actions")
                        }
                    }
            } else { ContentUnavailableView(String(localized: "记录不存在"), systemImage: "clock") }
        }.recordListStyle().navigationTitle(typeSize.isAccessibilitySize ? String(localized: "详情") : String(localized: "训练详情")).navigationBarTitleDisplayMode(.inline)
            .task(id: "\(id)/\(store.timelineRevision)/\(timelineLoadID)") {
                guard store.history.first(where: { $0.id == id })?.workoutReport == nil else { return }
                await loadTimeline()
                #if GYMCOUNT_SYNC
                if !Task.isCancelled, !requestedTimeline, timeline == nil,
                   let item = store.history.first(where: { $0.id == id }), item.workoutReport == nil,
                   item.watchSummary != nil || item.legacySummary != nil {
                    requestedTimeline = true
                    capture.requestWorkoutHistory(force: true, timelineID: id)
                }
                #endif
            }
    }
    private var missingTimeline: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "时间轴")).font(Studio.Fonts.section)
            HStack(spacing: 12) {
                #if GYMCOUNT_SYNC
                Text(missingTimelineStatus).font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("timeline-missing-status")
                Spacer(minLength: 0)
                Button { capture.requestWorkoutHistory(force: true, timelineID: id) } label: {
                    Text(String(localized: "同步")).font(Studio.Fonts.body.weight(.medium))
                        .frame(minWidth: Studio.controlHeight, minHeight: Studio.controlHeight).contentShape(Rectangle())
                }.buttonStyle(RecordPressStyle())
                    .accessibilityIdentifier("timeline-sync")
                #else
                Text(String(localized: "无传感器采样")).font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                #endif
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("timeline-missing")
    }
    #if GYMCOUNT_SYNC
    private var missingTimelineStatus: String {
        if capture.unavailableTimelineIDs.contains(id) { return String(localized: "无传感器采样") }
        switch capture.workoutSyncState {
        case .idle, .succeeded: return String(localized: "未接收采样")
        case .failed: return capture.workoutSyncMessage
        default: return capture.workoutSyncState.title
        }
    }
    #endif
    @MainActor
    private func loadTimeline() async {
        timelineLoading = true
        do {
            let result = try await store.loadTimeline(id)
            guard !Task.isCancelled else { return }
            timeline = result
            timelineFailed = false; timelineLoading = false
        } catch {
            guard !Task.isCancelled else { return }
            timeline = nil; timelineFailed = true; timelineLoading = false
        }
    }
}

private struct RecordDetailHeader: View {
    let item: PhoneTrainingSession
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var compact = false

    var body: some View {
        let exercises = item.exercises
        VStack(alignment: .leading, spacing: 12) {
            if exercises.count == 1, let exercise = exercises.first {
                HStack(spacing: 2) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(exercise.recordName)
                            .font(.largeTitle.bold())
                            .minimumScaleFactor(0.8)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text((exercise.muscles.map(\.title) + [exercise.equipment.title]).joined(separator: " · "))
                            .font(.subheadline).foregroundStyle(Studio.muted)
                            .accessibilityIdentifier("exercise-tags-\(exercise.rawValue)")
                        date
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if !typeSize.isAccessibilitySize {
                        artwork(exercise)
                    }
                }
            } else {
                if item.isSummary {
                    ForEach(exercises, id: \.self) { exercise in
                        RecordExerciseLabel(exercise: exercise, size: 48)
                    }
                }
                date
            }
            let values = metrics
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(values) { value in metric(value) }
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    row(values)
                    LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading),
                                        GridItem(.flexible(), alignment: .leading)], spacing: 14) {
                        ForEach(values) { value in metric(value) }
                    }
                }
            }
        }
        .foregroundStyle(Studio.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: Bool.self) { $0.size.width < 360 } action: { compact = $0 }
    }

    private func artwork(_ exercise: ExerciseType) -> some View {
        let width: CGFloat = typeSize >= .xxLarge ? 106 : (compact ? 132 : 156)
        let height: CGFloat = compact ? 124 : 168
        // The upright curls have transparent side margins. Crop below the waist.
        let curl = exercise == .bicepCurl || exercise == .hammerCurl
        let side = curl ? width * 1.28 : min(width, height)
        return Image(exercise.icon).renderingMode(.original).resizable().scaledToFit()
            .frame(width: side, height: side)
            .frame(width: width, height: min(side, height), alignment: .top)
            .clipped()
            .mask(LinearGradient(colors: [.black, .clear], startPoint: UnitPoint(x: 0.5, y: 0.78), endPoint: .bottom))
            .accessibilityHidden(true)
    }

    private var date: some View {
        Text(item.startTime.formatted(date: .abbreviated, time: .shortened))
            .font(.subheadline).foregroundStyle(Studio.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private struct Metric: Identifiable {
        let id: String
        let title: String
        let value: String
    }

    private var metrics: [Metric] {
        let weighted = !item.isBodyweightOnly && item.hasKnownWeight
        var result = [Metric(id: "record-total-reps", title: String(localized: "总次数"),
                             value: String(localized: "\(item.totalReps) 次"))]
        if weighted {
            result.append(Metric(id: "record-max-weight", title: String(localized: "最大重量"),
                                 value: String(localized: "\(item.maxWeight.formatted()) 公斤")))
        }
        let volume: Double?
        if let report = item.workoutReport {
            let measured = item.reportMatchesCorrection ? report.measuredDuration : nil
            let partial = measured != nil && report.activeDuration == nil
            result.append(Metric(id: "report-training-duration",
                                 title: partial ? String(localized: "已测时长") : String(localized: "训练时长"),
                                 value: measured.map(reportTime) ?? "—"))
            volume = item.reportMatchesCorrection && report.hasKnownWeights ? report.totalWeight : nil
        } else {
            if let duration = item.displayDuration {
                result.append(Metric(id: "record-training-duration", title: String(localized: "训练时长"),
                                     value: RecordTrendMetric.clock(duration)))
            }
            volume = item.volume
        }
        if weighted, let volume {
            result.append(Metric(id: "record-volume", title: String(localized: "总训练量"),
                                 value: String(localized: "\(volume.formatted()) 公斤")))
        }
        return result
    }

    private func row(_ values: [Metric]) -> some View {
        HStack(spacing: 0) {
            ForEach(values) { value in
                if value.id != values.first?.id {
                    Spacer(minLength: 8)
                    Rectangle().fill(Studio.line).frame(width: Studio.hairline, height: 34)
                    Spacer(minLength: 8)
                }
                metric(value).fixedSize()
                    .frame(maxWidth: values.count <= 2 ? .infinity : nil, alignment: .leading)
            }
        }
    }

    private func metric(_ value: Metric) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value.title).font(.footnote).foregroundStyle(Studio.muted)
            RecordNumberText(value: value.value, numberFont: .title.bold(), unitFont: .subheadline.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(value.title).accessibilityValue(value.value)
        .accessibilityIdentifier(value.id)
    }
}
