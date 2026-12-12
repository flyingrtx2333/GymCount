import SwiftUI

struct RecordTrendsView: View {
    @EnvironmentObject private var store: PhoneWorkoutStore
    @EnvironmentObject private var plans: TrainingPlanStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    #if DEBUG || GYMCOUNT_INTERNAL_LEADERBOARD
    @State private var showingLeaderboard = false
    #endif
    var addRecord: (RecordFilter) -> Void
    var openRange: (RecordFilter, DateInterval) -> Void
    @AppStorage("records.trends") private var savedPreferences = Data()
    @AppStorage("records.time-chart") private var legacyTimePreferences = Data()
    @State private var filter = RecordFilter(period: .all)
    private struct DatasetKey: Equatable {
        let historyRevision: Int
        let filter: RecordFilter
        let refresh: Int
    }
    private struct Request: Equatable {
        let dataset: DatasetKey
        let schedule: TrainingPlanSchedule
        let metric: RecordTrendMetric
        let granularity: RecordChartGranularity
    }
    private struct Details {
        let filter: RecordFilter
        let insights: RecordTrainingInsights
        let breakdowns: TrendBreakdowns
        let muscleActivity: RecordMuscleActivity

        init(filter: RecordFilter, insights: RecordTrainingInsights, daily: [RecordTrendPoint],
             metric: RecordTrendMetric, calendar: Calendar, schedule: TrainingPlanSchedule, now: Date = .now) {
            self.filter = filter
            self.insights = insights
            breakdowns = TrendBreakdowns(insights: insights, daily: daily, metric: metric, filter: filter, calendar: calendar)
            muscleActivity = RecordMuscleActivity(records: insights.filteredRecords, filter: filter, metric: metric, schedule: schedule, now: now)
        }
    }
    private struct Focus {
        let date: Date
        let details: Details
    }
    private struct Snapshot {
        let request: Request
        let details: Details
        let grouping: RecordChartGranularity
        let recordsByBucket: [Date: [PhoneTrainingSession]]
        let series: RecordTrendSeries
        let hasHistory: Bool
    }
    @State private var snapshot: Snapshot?
    @State private var focus: Focus?
    @State private var refresh = 0
    private var request: Request {
        Request(dataset: DatasetKey(historyRevision: store.historyRevision, filter: filter, refresh: refresh), schedule: plans.schedule,
                metric: metric, granularity: granularity)
    }
    @State private var metric = RecordTrendMetric.active
    @State private var granularity = RecordChartGranularity.automatic
    @State private var restoredPreferences = false
    @State private var showExercises = false
    @State private var showDates = false
    @State private var showBreakdown = false
    @State private var supportingSpacing = SupportingSpacing()
    private struct SupportingSpacing: Equatable {
        var leadingWidth: CGFloat?
        var gap: CGFloat = Studio.wideInset
    }
    private var supportingColumns: [GridItem] {
        guard widthClass == .regular && typeSize < .xxLarge else { return [GridItem(.flexible())] }
        return [GridItem(supportingSpacing.leadingWidth.map { .fixed($0) } ?? .flexible(), spacing: supportingSpacing.gap, alignment: .top),
                GridItem(.flexible(), alignment: .top)]
    }

    private func breakdownTitle(_ grouping: RecordChartGranularity) -> String {
        switch grouping {
        case .automatic, .day: String(localized: "每日汇总")
        case .week: String(localized: "每周汇总")
        case .month: String(localized: "每月汇总")
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: Studio.spacing) {
                            if snapshot == nil {
                                ProgressView().frame(maxWidth: .infinity)
                            } else if let snapshot, snapshot.details.insights.filteredRecords.isEmpty {
                                if snapshot.hasHistory {
                                    trendChart(snapshot)
                                    RecordInlineState(title: String(localized: "当前筛选无记录"), systemImage: "line.3.horizontal.decrease")
                                        .accessibilityIdentifier("trend-empty")
                                    RecordMuscleHeatmap(activity: snapshot.details.muscleActivity, metric: snapshot.request.metric)
                                    sectionDivider
                                    trainingCalendar(snapshot)
                                }
                            } else if let snapshot {
                                let details = focus?.details ?? snapshot.details
                                let insights = details.insights
                                VStack(alignment: .leading, spacing: 6) {
                                    trendChart(snapshot)
                                    sectionDivider
                                    LazyVGrid(columns: supportingColumns, alignment: .leading,
                                              spacing: widthClass == .regular ? Studio.wideInset : Studio.spacing) {
                                        VStack(alignment: .leading, spacing: Studio.spacing) {
                                            RecordExerciseDistribution(rows: details.breakdowns.exercises,
                                                                       metric: snapshot.request.metric, filter: details.filter)
                                            sectionDivider
                                            RecordMuscleHeatmap(activity: details.muscleActivity, metric: snapshot.request.metric)
                                            sectionDivider
                                        }
                                        VStack(alignment: .leading, spacing: Studio.spacing) {
                                            trainingCalendar(snapshot)
                                            sectionDivider
                                            RecordWeightDistribution(rows: details.breakdowns.weights, metric: snapshot.request.metric)
                                            sectionDivider
                                        }
                                    }
                                    .onGeometryChange(for: SupportingSpacing.self) { geometry in
                                        var spacing = SupportingSpacing()
                                        if #available(iOS 27.1, *), let fold = geometry.reservedRegions(kind: .division).first(where: { $0.frame.height > $0.frame.width }) {
                                            spacing.gap = max(Studio.wideInset, fold.frame.width + fold.margins.leading + fold.margins.trailing)
                                            let leading = fold.frame.midX - spacing.gap / 2
                                            if leading >= 240 && geometry.size.width - leading - spacing.gap >= 240 {
                                                spacing.leadingWidth = leading
                                            } else { spacing = SupportingSpacing() }
                                        }
                                        return spacing
                                    } action: { supportingSpacing = $0 }
                                }
                                VStack(alignment: .leading, spacing: 0) {
                                    Button {
                                        withAnimation(RecordMotion.animation(reduced: reduceMotion)) { showBreakdown.toggle() }
                                    } label: {
                                        HStack {
                                            Text(breakdownTitle(snapshot.grouping)).font(Studio.Fonts.section)
                                            Spacer(minLength: 8)
                                            Image(systemName: showBreakdown ? "chevron.up" : "chevron.down").font(Studio.Fonts.caption.weight(.semibold))
                                        }.foregroundStyle(Studio.muted).frame(minHeight: Studio.controlHeight).contentShape(Rectangle())
                                    }.buttonStyle(RecordPressStyle()).accessibilityIdentifier("trend-breakdown-disclosure")
                                    if showBreakdown {
                                        ViewThatFits(in: .horizontal) {
                                            HStack(spacing: 12) { streaks(insights) }
                                            VStack(alignment: .leading, spacing: 4) { streaks(insights) }
                                        }.font(Studio.Fonts.caption).foregroundStyle(Studio.muted).padding(.vertical, 8)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, Studio.inset).padding(.top, 8)
                        if showBreakdown, let snapshot {
                            Group {
                                if let focus {
                                    let range = snapshot.grouping.interval(containing: focus.date)
                                    breakdown(snapshot.series.point(in: range, metric: snapshot.request.metric), snapshot: snapshot)
                                } else {
                                    ForEach(snapshot.series.points.reversed()) { point in
                                        breakdown(point, snapshot: snapshot)
                                    }
                                }
                            }
                            .padding(.horizontal, Studio.inset)
                        }
                    }
                }
                .contentMargins(.bottom, 20, for: .scrollContent)
                .accessibilityIdentifier("trends-scroll")
                .overlay {
                    if let snapshot, !snapshot.hasHistory {
                        VStack(spacing: 12) {
                            Image(systemName: "chart.xyaxis.line").font(.title).foregroundStyle(Studio.muted)
                                .accessibilityHidden(true)
                            Text(String(localized: "暂无训练记录"))
                                .font(Studio.Fonts.section).accessibilityIdentifier("trend-empty")
                            Button(String(localized: "补记训练")) { addRecord(filter) }
                                .buttonStyle(StudioSecondaryButton()).accessibilityIdentifier("trend-add-record")
                        }
                    }
                }
            }.recordCanvasSpacing().background(Studio.background)
                .toolbar(.hidden, for: .navigationBar)
                .onAppear { restorePreferences() }
                .task(id: request) { [request] in await refreshSnapshot(request) }
                .onChange(of: scenePhase) { _, phase in if phase == .active { refresh &+= 1 } }
                .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refresh &+= 1 }
                .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in refresh &+= 1 }
                .onChange(of: filter) { _, _ in persistPreferences() }
                .onChange(of: metric) { _, _ in persistPreferences() }
                .onChange(of: granularity) { _, _ in persistPreferences() }
                .sheet(isPresented: $showExercises) {
                    ExerciseSelectionSheet(filter: $filter)
                }
                .sheet(isPresented: $showDates) {
                    RecordDateSheet(singleDay: false, apply: { start, end in
                        var next = filter
                        next.start = start
                        next.end = end
                        next.period = .custom
                        filter = next
                    }, start: filter.start, end: filter.end)
                }
        }
    }

    private var sectionDivider: some View { Rectangle().fill(Studio.line).frame(height: Studio.hairline) }
    private func trainingCalendar(_ snapshot: Snapshot) -> some View {
        let details = snapshot.details
        return RecordTrainingHeatmap(insights: details.insights, filter: details.filter, breakdowns: details.breakdowns,
                              metric: snapshot.request.metric) { open($0, filter: details.filter) }
    }

    private func trendChart(_ snapshot: Snapshot) -> some View {
        let selection = Binding<Date?>(get: { focus?.date }, set: { select($0, in: snapshot) })
        return RecordTrendChartSection(series: snapshot.series, grouping: snapshot.grouping,
            metric: snapshot.request.metric,
            open: { open($0, filter: snapshot.details.filter) },
            selectedDate: selection)
    }

    private func select(_ date: Date?, in snapshot: Snapshot) {
        guard let date else { focus = nil; return }
        guard focus?.date != date, snapshot.request == request else { return }
        let calendar = Calendar.current
        let bucket = snapshot.grouping.interval(containing: date, calendar: calendar)
        var filter = snapshot.details.filter
        guard let range = filter.intersection(with: bucket, calendar: calendar) else { return }
        filter.select(range)
        let insights = RecordTrainingInsights(records: snapshot.recordsByBucket[date] ?? [], filter: filter,
                                             calendar: calendar)
        let metric = snapshot.request.metric
        let daily = RecordTrendPoint.summarize(insights.filteredRecords, metric: metric, granularity: .day,
                                               filter: filter, calendar: calendar)
        focus = Focus(date: date, details: Details(filter: filter, insights: insights, daily: daily,
                                                  metric: metric, calendar: calendar, schedule: snapshot.request.schedule))
    }
    @ViewBuilder private func streaks(_ insights: RecordTrainingInsights) -> some View {
        Text(String(localized: "最长连续 \(insights.longestStreak) 天"))
        Text(String(localized: "当前连续 \(insights.currentStreak) 天"))
    }
    private func refreshSnapshot(_ request: Request) async {
        let previous = snapshot
        let history = store.history
        let now = Date()
        let calendar = Calendar.current
        let work = Task.detached(priority: .userInitiated) { () -> Snapshot? in
            guard !Task.isCancelled else { return nil }
            let insights: RecordTrainingInsights
            if let previous, previous.request.dataset == request.dataset {
                insights = previous.details.insights
            } else {
                insights = RecordTrainingInsights(records: history, filter: request.dataset.filter, now: now, calendar: calendar)
            }
            guard !Task.isCancelled else { return nil }
            let records = insights.filteredRecords
            let grouping: RecordChartGranularity = request.granularity == .automatic && request.metric != .weight
                ? .day : request.granularity.resolved(for: records.map(\.startTime), calendar: calendar)
            let points = RecordTrendPoint.summarize(records, metric: request.metric, granularity: grouping,
                                                    filter: request.dataset.filter, calendar: calendar)
            let daily = grouping == .day ? points : RecordTrendPoint.summarize(records, metric: request.metric,
                granularity: .day, filter: request.dataset.filter, calendar: calendar)
            let buckets = Dictionary(grouping: records) { grouping.interval(containing: $0.startTime, calendar: calendar).start }
            return Snapshot(request: request, details: Details(filter: request.dataset.filter, insights: insights,
                daily: daily, metric: request.metric, calendar: calendar, schedule: request.schedule, now: now), grouping: grouping, recordsByBucket: buckets,
                series: RecordTrendSeries(points: points, metric: request.metric, grouping: grouping,
                                          filter: request.dataset.filter, now: now, calendar: calendar),
                hasHistory: history.contains { $0.totalReps > 0 })
        }
        let result = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        guard !Task.isCancelled, self.request == request, let result else { return }
        focus = nil
        snapshot = result
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            RecordPageHeader(title: String(localized: "趋势"), identifier: "trend-heading") { filters }
            if filter.hasExerciseSelection {
                Button {
                    clearExerciseFilter()
                } label: {
                    HStack(spacing: 6) {
                        Text(filter.exerciseSelectionTitle)
                        Image(systemName: "xmark.circle.fill").accessibilityHidden(true)
                    }
                    .font(Studio.Fonts.control).frame(minHeight: Studio.controlHeight)
                }
                .padding(.horizontal, Studio.inset)
                .accessibilityLabel(String(localized: "清除动作筛选"))
                .accessibilityValue(filter.exerciseSelectionTitle)
                .accessibilityIdentifier("trend-clear-exercise")
            }
            if filter.period == .custom {
                Text(filter.rangeTitle).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .trailing).padding(.horizontal, Studio.inset).padding(.bottom, 8)
                    .accessibilityIdentifier("trend-custom-range")
            }
        }.background(Studio.background)
            .overlay(alignment: .bottom) { Rectangle().fill(Studio.line).frame(height: Studio.hairline) }
            // Menu selection changes label width and can insert an exercise
            // icon. Keep the header anchored while updating the filtered data.
            .transaction { $0.animation = nil; $0.disablesAnimations = true }
    }

    private var filters: some View {
        HStack(spacing: 14) {
            #if DEBUG || GYMCOUNT_INTERNAL_LEADERBOARD
            Button { showingLeaderboard = true } label: { Image(systemName: "trophy") }
                .accessibilityLabel("每周训练榜")
                .sheet(isPresented: $showingLeaderboard) { WeeklyLeaderboardView() }
            #endif
            metricMenu
            periodMenu
        }
        .font(Studio.Fonts.control)
    }

    private var metricMenu: some View {
        Menu {
            Section(String(localized: "统计指标")) {
                ForEach(RecordTrendMetric.allCases, id: \.self) { value in
                    Button { metric = value } label: {
                        if metric == value { Label(value.title, systemImage: "checkmark") } else { Text(value.title) }
                    }.accessibilityIdentifier("trend-metric-\(value.rawValue)")
                }
            }
            Button { showExercises = true } label: {
                Label(filter.exerciseSelectionTitle, systemImage: "figure.strengthtraining.traditional")
            }.accessibilityIdentifier("trend-exercise-filter")
            Menu {
                ForEach(RecordChartGranularity.allCases, id: \.self) { value in
                    Button { granularity = value } label: {
                        if granularity == value { Label(value.title, systemImage: "checkmark") } else { Text(value.title) }
                    }.accessibilityIdentifier("trend-granularity-\(value.rawValue)")
                }
            } label: { Label(String(localized: "汇总方式"), systemImage: "chart.bar") }
                .accessibilityIdentifier("trend-grouping")
            if filter.hasExerciseSelection || filter.period != .all {
                Button(String(localized: "清除全部筛选")) { filter = RecordFilter(period: .all) }
                    .accessibilityIdentifier("trend-clear-filters")
            }
        } label: {
            HStack(spacing: 5) {
                Text(metric.title)
                Image(systemName: "line.3.horizontal.decrease")
            }.font(Studio.Fonts.control)
                .foregroundStyle(filter.hasExerciseSelection ? Studio.accent : Studio.ink)
                .frame(minHeight: Studio.controlHeight)
        }.accessibilityLabel(String(localized: "统计指标"))
            .accessibilityValue([metric.title, filter.exerciseSelectionTitle, granularity.title].joined(separator: " · "))
            .accessibilityIdentifier("trend-metric")
    }

    private func clearExerciseFilter() {
        filter.exercise = nil
        filter.tags = nil
    }

    private var periodMenu: some View {
        Menu {
            ForEach([RecordFilter.Period.week, .month, .quarter, .all], id: \.self) { value in
                Button { filter.period = value } label: {
                    if filter.period == value { Label(value.title, systemImage: "checkmark") } else { Text(value.title) }
                }
            }
            Button(String(localized: "近一年")) {
                let calendar = Calendar.current
                if let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: .now)),
                   let start = calendar.date(byAdding: .year, value: -1, to: tomorrow) {
                    filter.select(DateInterval(start: start, end: tomorrow))
                }
            }
            Button(String(localized: "自定义日期")) { showDates = true }
        } label: {
            HStack(spacing: 5) {
                Text(filter.period.title)
                Image(systemName: "chevron.down").font(Studio.Fonts.caption)
            }
            .foregroundStyle(filter.period == .all ? Studio.ink : Studio.accent)
            .frame(minHeight: Studio.controlHeight)
        }
        .accessibilityValue(filter.rangeTitle)
        .accessibilityIdentifier("trend-period-filter")
    }

    private func breakdown(_ point: RecordTrendPoint, snapshot: Snapshot) -> some View {
        let title = snapshot.series.labels[point.id] ?? recordChartRangeTitle(point.range, granularity: snapshot.grouping)
        let value = snapshot.series.values[point.id] ?? snapshot.request.metric.formatted(point.value)
        return Button { open(point.range, filter: snapshot.request.dataset.filter) } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    Text(title)
                    Spacer(minLength: 8)
                    Text(value).monospacedDigit().foregroundStyle(Studio.muted)
                    Image(systemName: "chevron.right").font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                    Text(value).monospacedDigit().foregroundStyle(Studio.muted)
                }
            }.font(Studio.Fonts.body).frame(minHeight: 52).padding(.vertical, 4).contentShape(Rectangle()).foregroundStyle(Studio.ink)
        }.buttonStyle(RecordPressStyle()).accessibilityIdentifier("trend-breakdown-\(point.id.timeIntervalSince1970)")
            .overlay(alignment: .bottom) { Rectangle().fill(Studio.line).frame(height: Studio.hairline) }
    }

    private func open(_ range: DateInterval, filter: RecordFilter) {
        guard let intersection = filter.intersection(with: range) else { return }
        openRange(filter, intersection)
    }
    private var preferences: RecordViewPreferences {
        RecordViewPreferences(filter: filter, metric: metric.rawValue, granularity: granularity.rawValue)
    }
    private func restorePreferences() {
        guard !restoredPreferences else { return }
        // A fresh trends visit starts with the complete training picture. Keep
        // chart presentation preferences, while exercise/date selection stays
        // within this visit instead of reopening a forgotten narrow filter.
        var fallback = preferences
        if savedPreferences.isEmpty, !legacyTimePreferences.isEmpty {
            let legacy = RecordViewPreferences.decode(legacyTimePreferences, fallback: fallback)
            fallback.metric = RecordTimeMetric(rawValue: legacy.metric)?.rawValue ?? fallback.metric
            fallback.granularity = legacy.granularity
        }
        let saved = RecordViewPreferences.decode(savedPreferences, fallback: fallback)
        filter = RecordFilter(period: .all)
        metric = RecordTrendMetric(rawValue: saved.metric) ?? .active
        granularity = RecordChartGranularity(rawValue: saved.granularity) ?? .automatic
        restoredPreferences = true
        persistPreferences()
    }
    private func persistPreferences() {
        guard restoredPreferences else { return }
        savedPreferences = preferences.data
    }
}
