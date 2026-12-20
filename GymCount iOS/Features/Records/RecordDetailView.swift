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
    private let exerciseIconSize: CGFloat = 72
    let id: UUID
    var edit: (PhoneTrainingSession) -> Void
    var delete: (PhoneTrainingSession) -> Void
    var body: some View {
        Group {
            if let item = store.history.first(where: { $0.id == id }) {
                let groupedDetail = !item.isSummary && item.exercises.count > 1
                List {
                    if let error = store.storageError { Text(error).foregroundStyle(.red) }
                    Section {
                        VStack(alignment: .leading, spacing: Studio.spacing) {
                            VStack(alignment: .leading, spacing: 6) {
                                if !groupedDetail {
                                    ForEach(item.exercises, id: \.self) { exercise in
                                        HStack(alignment: .center, spacing: 12) {
                                            RecordExerciseIcon(exercise: exercise, size: exerciseIconSize)
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(exercise.recordName).font(Studio.Fonts.title)
                                                Text((exercise.muscles.map(\.title) + [exercise.equipment.title]).joined(separator: " · "))
                                                    .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                                                    .fixedSize(horizontal: false, vertical: true)
                                                    .accessibilityIdentifier("exercise-tags-\(exercise.rawValue)")
                                            }
                                        }
                                    }
                                }
                                Text(item.startTime.formatted(date: .abbreviated, time: .shortened))
                                    .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                                    .padding(.leading, groupedDetail || item.exercises.isEmpty || typeSize.isAccessibilitySize ? 0 : exerciseIconSize + 12)
                            }
                            if companion.isShown,
                               let entry = journey.insights.journal.first(where: { $0.id == item.id }),
                               let cue = journey.dialogue.highlight(entry) {
                                let actor = CompanionPersonality(character: companion.character, bond: .init(days: entry.sharedDay))
                                Text(actor.line(cue, turn: entry.day % 5))
                                    .font(Studio.Fonts.body).foregroundStyle(Studio.accent)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityIdentifier("companion-highlight")
                            }
                            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(spacing: 24))) {
                                RecordMetric(title: String(localized: "总次数"), value: String(localized: "\(item.totalReps) 次"))
                                    .accessibilityElement(children: .ignore).accessibilityLabel(String(localized: "总次数"))
                                    .accessibilityValue(String(localized: "\(item.totalReps) 次")).accessibilityIdentifier("record-total-reps")
                                if groupedDetail, !item.isBodyweightOnly, let volume = item.volume {
                                    RecordMetric(title: String(localized: "总训练量"), value: String(localized: "\(volume.formatted()) 公斤"))
                                }
                                if item.hasKnownWeight && !item.isBodyweightOnly {
                                    RecordMetric(title: String(localized: "最大重量"), value: String(localized: "\(item.maxWeight.formatted()) 公斤"))
                                }
                            }
                        }
                    }.listRowInsets(EdgeInsets(top: 12, leading: Studio.inset, bottom: 12, trailing: Studio.inset))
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
                        Section {
                            if item.reportMatchesCorrection,
                               let set = report.sets.first(where: { $0.id == selectedSet }) ?? report.sets.first {
                                let tempo = RepTempo(set: set, pauses: report.pauses)
                                if tempo != nil || report.sets.count > 1 {
                                    RecordTempoTimeline(tempo: tempo, sets: report.sets, selection: $selectedSet)
                                }
                            }
                            DisclosureGroup(isExpanded: $showSensors) {
                                if item.reportMatchesCorrection, let bins = SessionHeatBins(report: report) {
                                    RecordSessionHeatmap(bins: bins)
                                }
                                RecordReportSensors(id: item.id, startedAt: item.startTime, sets: report.sets)
                            } label: {
                                Label(String(localized: "传感器数据"), systemImage: "waveform.path")
                                    .font(Studio.Fonts.section).frame(minHeight: Studio.controlHeight)
                                    .accessibilityIdentifier("record-sensors-disclosure")
                            }
                            .overlay(alignment: .top) { Studio.line.frame(height: Studio.hairline) }
                            .overlay(alignment: .bottom) { Studio.line.frame(height: Studio.hairline) }
                        }.listRowInsets(EdgeInsets(top: 4, leading: Studio.inset, bottom: 12, trailing: Studio.inset))
                            .listRowBackground(Color.clear).listRowSeparator(.hidden)
                        Section {
                            RecordWholeWorkoutReport(report: report, selectedSet: $selectedSet,
                                                     sourceMatches: item.reportMatchesCorrection, history: store.history,
                                                     groupingEdited: item.reportGrouping != nil, hasSetEdits: item.setCorrections != nil,
                                                     restoreValues: { store.restoreReportValues(id: item.id) },
                                                     saveGrouping: { store.updateReportGrouping(id: item.id, groups: $0) })
                        }.listRowInsets(EdgeInsets(top: 0, leading: Studio.inset, bottom: 12, trailing: Studio.inset))
                            .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    } else if let timeline, timeline.id == item.id {
                        Section {
                            if item.reportMatchesCorrection, let tempo = RepTempo(timeline: timeline) {
                                RecordTempoTimeline(tempo: tempo)
                            }
                            DisclosureGroup(isExpanded: $showSensors) {
                                if item.reportMatchesCorrection, !timeline.isPartial,
                                   let bins = SessionHeatBins(duration: timeline.duration, completions: timeline.detectedEvents) {
                                    RecordSessionHeatmap(bins: bins)
                                }
                                RecordWorkoutTimeline(timeline: timeline)
                            } label: {
                                Label(String(localized: "传感器数据"), systemImage: "waveform.path")
                                    .font(Studio.Fonts.section).frame(minHeight: Studio.controlHeight)
                                    .accessibilityIdentifier("record-sensors-disclosure")
                            }
                            .overlay(alignment: .top) { Studio.line.frame(height: Studio.hairline) }
                            .overlay(alignment: .bottom) { Studio.line.frame(height: Studio.hairline) }
                        }.listRowInsets(EdgeInsets(top: 4, leading: Studio.inset, bottom: 12, trailing: Studio.inset))
                            .listRowBackground(Color.clear).listRowSeparator(.hidden)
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
                    if item.workoutReport == nil && (item.displayDuration != nil || (!groupedDetail && item.volume != nil)) {
                        Section {
                            if let duration = item.displayDuration {
                                LabeledContent(String(localized: "训练时长"), value: RecordTrendMetric.clock(duration))
                                    .accessibilityIdentifier("record-training-duration")
                            }
                            if !groupedDetail, let volume = item.volume { LabeledContent(String(localized: "总训练量"), value: String(localized: "\(volume.formatted()) 公斤")) }
                        }.font(Studio.Fonts.body)
                            .listRowInsets(EdgeInsets(top: 12, leading: Studio.inset, bottom: 12, trailing: Studio.inset))
                            .listRowBackground(Color.clear)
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
