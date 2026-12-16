#if GYMCOUNT_SYNC
import SwiftUI

struct FinishedTrainingSummary: View {
    private var companion = CompanionPreferences()
    let workout: LiveWorkoutState
    let motion: PhoneLiveMotion
    let openRecord: (UUID) -> Void
    let returnToTraining: () -> Void
    @EnvironmentObject private var store: PhoneWorkoutStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var countSize: CGFloat = 78

    var body: some View {
        let record = store.history.first { $0.id == workout.id }
        let report = record?.workoutReport
        let sets = record?.reportMatchesCorrection == true ? report?.sets : nil
        let setCount = sets?.count ?? (record == nil || record?.reportMatchesCorrection == true ? workout.group : nil)
        let counts = record == nil ? workout.completedSetReps ?? [] : sets?.suffix(LiveWorkoutState.recapSetLimit).map(\.totalReps) ?? []
        let exercises = record?.exercises ?? workout.completedExercises?.map(\.exercise) ?? []
        let total = record?.totalReps ?? workout.total
        let duration = record == nil ? workout.completedActiveDuration : record?.displayDuration

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(workout.startedAt, format: .dateTime.month().day().weekday().hour().minute())
                        .font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                        .accessibilityIdentifier("live-finished-date")
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                        : AnyLayout(HStackLayout(alignment: .center, spacing: 18))
                    layout {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(String(localized: "累计次数")).font(Studio.Fonts.section).foregroundStyle(Studio.muted)
                            RecordNumberText(value: String(localized: "\(total) 次"),
                                             numberFont: .system(size: min(countSize, 108), weight: .semibold),
                                             unitFont: Studio.Fonts.section)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("live-training-count")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if setCount != nil || duration != nil {
                            VStack(alignment: .leading, spacing: 10) {
                                if let setCount {
                                    figure(String(localized: "组数"), setCount.formatted(), id: "live-finished-sets")
                                }
                                if let duration {
                                    figure(String(localized: "训练时长"), RecordTrendMetric.clock(duration), id: "live-finished-duration")
                                }
                            }
                            .padding(.leading, 14)
                            .overlay(alignment: .leading) { Rectangle().fill(Studio.accent).frame(width: 2) }
                        }
                    }
                }

                if companion.isShown, let record, record.totalReps > 0 {
                    CompanionRecap(record: record)
                }

                VStack(alignment: .leading, spacing: 4) {
                    sectionTitle(String(localized: "动作"))
                    if exercises.isEmpty {
                        HStack(spacing: 12) {
                            RecordExerciseIcon(exercise: workout.exercise, size: 40)
                            Text(String(localized: "最后动作：\(workout.exercise.recordName)")).font(Studio.Fonts.body)
                        }
                    } else {
                        ForEach(exercises, id: \.self) { exercise in
                            let count: Int? = if let record {
                                record.canAttributeTotalsToExercises ? record.repetitions(for: exercise) : nil
                            } else {
                                workout.completedExercises?.first(where: { $0.exercise == exercise })?.reps
                            }
                            HStack(spacing: 12) {
                                RecordExerciseIcon(exercise: exercise, size: 42)
                                Text(exercise.recordName).font(Studio.Fonts.section)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                if let count {
                                    Text(String(localized: "\(count) 次"))
                                        .font(Studio.Fonts.body).monospacedDigit().foregroundStyle(Studio.muted)
                                }
                            }
                            .padding(.vertical, 2).accessibilityElement(children: .combine)
                        }
                    }
                }

                if !counts.isEmpty, let setCount {
                    VStack(alignment: .leading, spacing: 12) {
                        sectionTitle(counts.count == setCount ? String(localized: "每组次数")
                                     : String(localized: "最近 \(counts.count) 组"))
                        setPreview(counts, groups: setCount)
                    }
                }

                if !motion.frames.isEmpty {
                    PhoneLiveWaveform(motion: motion, streaming: false, isRecap: true)
                }

                let actions = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
                actions {
                    if let record {
                        Button { openRecord(record.id) } label: {
                            Label(report == nil ? String(localized: "查看训练记录") : String(localized: "查看训练报告"),
                                  systemImage: "list.bullet.rectangle")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(StudioPrimaryButton()).accessibilityIdentifier("live-finished-open")
                    } else {
                        let deleted = store.wasDeleted(workout.id)
                        Label(deleted ? String(localized: "记录已删除") : String(localized: "等待手表同步记录"),
                              systemImage: deleted ? "trash" : "clock.arrow.circlepath")
                            .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("live-finished-status")
                    }
                    Button(action: returnToTraining) {
                        Text(String(localized: "返回训练"))
                    }
                    .buttonStyle(StudioSecondaryButton()).accessibilityIdentifier("live-finished-return")
                }
            }
            .foregroundStyle(Studio.ink)
            .frame(maxWidth: 540, alignment: .leading)
            .padding(Studio.inset)
            .frame(maxWidth: .infinity)
        }
        .contentMargins(.bottom, Studio.spacing, for: .scrollContent)
    }

    private func sectionTitle(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider().overlay(Studio.line)
            Text(title).font(Studio.Fonts.section).accessibilityAddTraits(.isHeader)
        }
    }

    private func figure(_ title: String, _ value: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
            Text(value).font(Studio.Fonts.rowMetric).monospacedDigit()
        }
        .accessibilityElement(children: .combine).accessibilityIdentifier(id)
    }

    private func setPreview(_ counts: [Int], groups: Int) -> some View {
        let peak = max(1, counts.max() ?? 0)
        return Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
            ForEach(counts.indices, id: \.self) { index in
                GridRow {
                    Text(String(localized: "第 \(groups - counts.count + index + 1) 组"))
                        .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    if !typeSize.isAccessibilitySize {
                        GeometryReader { proxy in
                            Capsule().fill(Studio.line)
                            Capsule().fill(Studio.accent)
                                .frame(width: proxy.size.width * CGFloat(counts[index]) / CGFloat(peak))
                        }
                        .frame(height: 5).accessibilityHidden(true)
                    }
                    Text(String(localized: "\(counts[index]) 次")).monospacedDigit().font(Studio.Fonts.body)
                        .gridColumnAlignment(.trailing)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct TrainingReadyArtwork: View {
    let connected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var appearance
    @State private var settled = false

    private var canAnimate: Bool {
        scenePhase == .active && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    var body: some View {
        GeometryReader { geometry in
            let height = min(geometry.size.height, geometry.size.width / 0.78)
            let entering = canAnimate && !settled
            artwork(height: height, angle: entering ? 29.4 : 32, lift: entering ? 3.2 : 0)
        }
        .animation(RecordMotion.press(reduced: !canAnimate), value: connected)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(RecordMotion.animation(reduced: !canAnimate)) { settled = true }
        }
        .onDisappear { settled = false }
    }

    private func artwork(height: CGFloat, angle: Double, lift: CGFloat) -> some View {
        ZStack {
            orbit(height: height)
            orbit(height: height).rotationEffect(.degrees(180))
        }
        .rotationEffect(.degrees(angle))
        .opacity(connected ? 1 : 0.5)
        .overlay {
            Image("TrainingReadyWatch")
                .resizable()
                .scaledToFit()
                .frame(height: max(0, height - 4))
                .mask {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.12),
                        .init(color: .black, location: 0.87),
                        .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
                .brightness(appearance == .dark ? 0.028 : 0)
                .saturation(connected ? 1 : 0.55)
                .overlay {
                    Image("TrainingWatchAppIcon")
                        .resizable()
                        .scaledToFit()
                        .frame(width: height * 0.22)
                        .clipShape(Circle())
                        .offset(x: -height * 0.01)
                }
                .offset(x: 2, y: lift)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func orbit(height: CGFloat) -> some View {
        let strength = appearance == .dark ? 0.52 : 0.36
        return Ellipse()
            .trim(from: 0.33, to: 0.64)
            .stroke(LinearGradient(colors: [Studio.accent.opacity(0.04), Studio.accent.opacity(strength),
                                            Studio.accent.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    style: StrokeStyle(lineWidth: Studio.hairline, lineCap: .round))
            .frame(width: height * 1.08, height: height * 0.72)
    }
}
#endif
