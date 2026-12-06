import SwiftUI
#if GYMCOUNT_SYNC
import Combine
#endif

struct RecordDateRequest: Identifiable {
    let id = UUID()
    let singleDay: Bool
    let start: Date
    let end: Date
}

struct RecordDateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.calendar) private var calendar
    @Environment(\.dynamicTypeSize) private var typeSize
    let singleDay: Bool
    let apply: (Date, Date) -> Void
    @State var start: Date
    @State var end: Date
    @State private var visibleMonth: Date?
    @State private var choosingEnd = false

    private var today: Date { calendar.startOfDay(for: Date()) }
    private var month: DateInterval {
        calendar.dateInterval(of: .month, for: visibleMonth ?? min(start, today))!
    }
    private var dayLabels: [String] {
        let names = calendar.veryShortStandaloneWeekdaySymbols
        let offset = calendar.firstWeekday - 1
        return Array(names[offset...] + names[..<offset])
    }
    private var startDay: Date { min(calendar.startOfDay(for: start), today) }
    private var endDay: Date { singleDay ? startDay : max(startDay, min(calendar.startOfDay(for: end), today)) }
    private var rangeTitle: String {
        let first = startDay.formatted(date: .abbreviated, time: .omitted)
        guard startDay != endDay else { return first }
        return first + " – " + endDay.formatted(date: .abbreviated, time: .omitted)
    }

    var body: some View {
        RecordSelectionSheet(title: singleDay ? String(localized: "选择日期") : String(localized: "日期范围")) {
            VStack(alignment: .leading, spacing: 12) {
                if !singleDay {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(rangeTitle)
                            .font(Studio.Fonts.section).foregroundStyle(Studio.accent)
                            .accessibilityIdentifier("record-date-range-preview")
                        if choosingEnd {
                            Text(String(localized: "选择结束日期"))
                                .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                        }
                    }.fixedSize(horizontal: false, vertical: true)
                }
                calendarGrid
            }
        } actions: {
            Spacer()
            Button(String(localized: "完成")) { apply(startDay, singleDay ? startDay : endDay); dismiss() }
                .buttonStyle(StudioPrimaryButton())
                .accessibilityIdentifier("record-date-apply")
        }
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(460), .large])
        .presentationDragIndicator(.visible)
    }

    private var calendarGrid: some View {
        let gap = (calendar.component(.weekday, from: month.start) - calendar.firstWeekday + 7) % 7
        let days = calendar.range(of: .day, in: .month, for: month.start)?.count ?? 0
        let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 0), count: 7)
        return VStack(spacing: 6) {
            HStack(spacing: 0) {
                Text(month.start, format: .dateTime.month(.wide).year())
                    .font(Studio.Fonts.section).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("record-calendar-month")
                Spacer(minLength: 4)
                monthButton(-1, symbol: "chevron.backward", label: String(localized: "上个月"))
                monthButton(1, symbol: "chevron.forward", label: String(localized: "下个月"))
                    .disabled(month.end > today)
            }
            LazyVGrid(columns: columns, spacing: 1) {
                ForEach(dayLabels.indices, id: \.self) { index in
                    Text(dayLabels[index]).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                        .accessibilityHidden(true)
                }
                ForEach(0..<(gap + days), id: \.self) { index in
                    if index < gap {
                        Color.clear.frame(height: Studio.controlHeight).accessibilityHidden(true)
                    } else if let date = calendar.date(byAdding: .day, value: index - gap, to: month.start) {
                        dayButton(date)
                    }
                }
            }
        }
    }

    private func monthButton(_ offset: Int, symbol: String, label: String) -> some View {
        Button {
            visibleMonth = calendar.date(byAdding: .month, value: offset, to: month.start)
        } label: {
            Image(systemName: symbol)
                .font(Studio.Fonts.control)
                .frame(width: Studio.controlHeight, height: Studio.controlHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(RecordPressStyle())
        .accessibilityLabel(label)
    }

    private func dayButton(_ date: Date) -> some View {
        let selected = date >= startDay && date <= endDay
        let boundary = date == startDay || date == endDay
        return Button { select(date) } label: {
            Text(calendar.component(.day, from: date), format: .number.grouping(.never))
                .font(Studio.Fonts.body.monospacedDigit().weight(boundary ? .semibold : .regular))
                .lineLimit(1).minimumScaleFactor(0.65)
                .foregroundStyle(boundary ? Studio.onAccent : Studio.ink)
                .frame(maxWidth: .infinity, minHeight: Studio.controlHeight)
                .background {
                    if boundary {
                        RoundedRectangle(cornerRadius: Studio.controlRadius).fill(Studio.accent)
                    } else if selected {
                        Rectangle().fill(Studio.accent.opacity(0.16))
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(RecordPressStyle())
        .disabled(date > today)
        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).year().month(.wide).day()))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("record-calendar-day-\(calendar.component(.day, from: date))")
    }

    private func select(_ date: Date) {
        if singleDay || !choosingEnd {
            start = date
            end = date
        } else {
            let first = startDay
            start = min(first, date)
            end = max(first, date)
        }
        choosingEnd = !singleDay && !choosingEnd
    }
}

struct PhoneContentView: View {
    #if GYMCOUNT_SYNC
    let capture: PhoneCaptureStore
    #endif
    var body: some View {
        #if GYMCOUNT_SYNC
        RecordsWorkspace(capture: capture)
        #else
        RecordsWorkspace()
        #endif
    }
}

private struct RecordsWorkspace: View {
    @EnvironmentObject private var store: PhoneWorkoutStore
    #if GYMCOUNT_SYNC
    let capture: PhoneCaptureStore
    @State private var pendingFinishedRecord: UUID?
    @State private var watchSetupState = WatchSetupState.checking
    #endif
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("records.appearance") private var appearance = RecordAppearance.system.rawValue
    @AppStorage("records.palette") private var palette = RecordPalette.platinum.rawValue
    @AppStorage("records.history") private var savedHistory = Data()
    @State private var tab = 4
    @State private var filter = RecordFilter()
    @State private var restoredHistory = false
    @State private var rangeOrigin: RecordFilter?
    @State private var rangeDestination: RecordFilter?
    @State private var selectedRecordID: UUID?
    @State private var newRecordOutsideFilter: UUID?
    @State private var preferredHistoryColumn = NavigationSplitViewColumn.sidebar
    @State private var editor: RecordEditorDraft?
    @State private var selected: Set<UUID> = []
    @State private var editMode = EditMode.inactive
    @State private var deletionIDs: Set<UUID> = []
    @State private var confirmingDelete = false
    @State private var dateRequest: RecordDateRequest?
    #if GYMCOUNT_SYNC
    @State private var showingSync = false
    @AppStorage("records.watch-setup-dismissed") private var watchSetupDismissed = false
    #endif

    private struct HistoryRequest: Equatable {
        let revision: Int
        let filter: RecordFilter
        let refresh: Int
        let locale: Locale
    }
    @Environment(\.locale) private var locale
    @State private var refresh = 0
    private var historyRequest: HistoryRequest {
        HistoryRequest(revision: store.historyRevision, filter: filter, refresh: refresh, locale: locale)
    }
    private struct HistoryPresentation {
        let filter: RecordFilter
        let records: [PhoneTrainingSession]
        let days: [HistoryDay]
        let hasHistory: Bool
        let currentStreak: Int
        let recentReps: Int
        let filteredReps: Int
    }
    @State private var presentation: HistoryPresentation?
    private var filtered: [PhoneTrainingSession] { presentation?.records ?? [] }
    private var currentStreak: Int { presentation?.currentStreak ?? 0 }
    private struct HistoryDay: Identifiable {
        let id: Date
        let records: [PhoneTrainingSession]
    }

    var body: some View {
        TabView(selection: $tab) {
            #if GYMCOUNT_SYNC
            PhoneLiveTrainingView(live: capture.liveTraining, isSelected: tab == 4, subscribe: capture.subscribeToMotionPreview,
                                  refreshConnection: capture.requestLiveWorkout, start: { _ = try await capture.startLiveWorkout($0) },
                                  end: capture.endLiveWorkout, openRecord: openFinishedRecord, logSet: openPlanEntry, showRecords: openPlanRecords)
                .tabItem { Label(String(localized: "训练"), systemImage: "dumbbell") }.tag(4)
            #else
            NavigationStack {
                TrainingPlanHome(start: nil, freeTraining: { openEditor() }, logSet: openPlanEntry, showRecords: openPlanRecords)
            }
                .tabItem { Label(String(localized: "训练"), systemImage: "dumbbell") }.tag(4)
            #endif
            history
                .tabItem { Label(String(localized: "记录"), systemImage: "list.bullet.rectangle") }.tag(1)
            RecordTrendsView(addRecord: { openEditor(source: $0) }) { trendFilter, interval in
                openRange(interval, source: trendFilter)
                selectedRecordID = nil; preferredHistoryColumn = .sidebar; tab = 1
            }
            .tabItem { Label(String(localized: "趋势"), systemImage: "chart.xyaxis.line") }.tag(3)
            RecordSettingsView(records: filtered, filter: presentation?.filter ?? filter)
                .tabItem { Label(String(localized: "设置"), systemImage: "gearshape") }.tag(2)
        }
        .toolbarBackground(Studio.background, for: .tabBar)
        .background(Studio.background)
        .tint(Studio.accent).foregroundStyle(Studio.ink)
        .preferredColorScheme(RecordAppearance(rawValue: appearance)?.scheme)
        .environment(\.recordPalette, RecordPalette(rawValue: palette) ?? .platinum)
        .onAppear {
            guard !restoredHistory else { return }
            let saved = RecordViewPreferences.decode(savedHistory, fallback: .init(filter: RecordFilter()))
            filter = saved.filter
            rangeOrigin = saved.previousFilter
            rangeDestination = saved.previousFilter == nil ? nil : saved.filter
            restoredHistory = true
        }
        .task(id: historyRequest) { [historyRequest] in await refreshHistory(historyRequest) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refresh &+= 1 }
            #if GYMCOUNT_SYNC
            if phase == .active {
                capture.liveTraining.liveActivity.foregrounded()
                capture.requestLiveWorkout()
                capture.requestWorkoutHistory()
            }
            #endif
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refresh &+= 1 }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in refresh &+= 1 }
        .onChange(of: filter) { _, _ in
            newRecordOutsideFilter = nil
            if filter != rangeDestination { rangeOrigin = nil; rangeDestination = nil }
            if restoredHistory { savedHistory = RecordViewPreferences(filter: filter, previousFilter: rangeOrigin).data }
        }
        .sheet(item: $editor) { draft in
            RecordEditorView(initial: draft) {
                guard draft.recordID == nil,
                      let added = store.history.first(where: { $0.id == draft.id }) else { return }
                newRecordOutsideFilter = filter.includes(added) ? nil : added.id
            }
        }
        #if GYMCOUNT_SYNC
        .onOpenURL { url in
            guard url == WorkoutActivityAttributes.trainingURL else { return }
            tab = 4
            capture.requestLiveWorkout()
        }
        .onReceive(capture.$watchSetupState.removeDuplicates()) { watchSetupState = $0 }
        .onReceive(capture.liveTraining.started) { pendingFinishedRecord = nil; tab = 4 }
        .onReceive(capture.liveTraining.finished) { id in
            guard tab == 4 else { return }
            pendingFinishedRecord = id
            openPendingFinishedRecord()
            if pendingFinishedRecord != nil { capture.requestWorkoutHistory() }
        }
        .onChange(of: store.historyRevision) { _, _ in openPendingFinishedRecord() }
        .onChange(of: capture.liveTraining.workout?.id) { _, id in
            if pendingFinishedRecord != id { pendingFinishedRecord = nil }
        }
        .onChange(of: tab) { _, destination in
            if destination != 4 { pendingFinishedRecord = nil }
        }
        .task {
            capture.requestLiveWorkout()
            if let workout = capture.liveTraining.workout, workout.phase != .finished { tab = 4 }
        }
        .recordSyncDialog(isPresented: $showingSync)
        #endif
        .sheet(item: $dateRequest) { request in
            RecordDateSheet(singleDay: request.singleDay, apply: { start, end in
                var next = filter
                next.start = start
                next.end = end
                next.period = .custom
                filter = next
            }, start: request.start, end: request.end)
        }
        .alert(deletionIDs.count == 1 ? String(localized: "删除这条训练记录？") : String(localized: "删除所选记录？"), isPresented: $confirmingDelete) {
            Button(String(localized: "取消"), role: .cancel) {}
            Button(String(localized: "删除"), role: .destructive) {
                if store.deleteRecords(ids: deletionIDs) { selected.subtract(deletionIDs); editMode = .inactive }
            }
        } message: { Text(deletionDescription) }
    }
    #if GYMCOUNT_SYNC
    private func openPendingFinishedRecord() {
        guard tab == 4, let id = pendingFinishedRecord, capture.liveTraining.workout?.id == id else { return }
        if store.wasDeleted(id) { pendingFinishedRecord = nil; return }
        if store.history.contains(where: { $0.id == id }) { openFinishedRecord(id) }
    }

    private func openFinishedRecord(_ id: UUID) {
        pendingFinishedRecord = nil
        selectedRecordID = id
        preferredHistoryColumn = .detail
        tab = 1
        capture.liveTraining.dismissFinishedWorkout()
    }
    #endif

    private func refreshHistory(_ request: HistoryRequest) async {
        let history = store.history
        let work = Task.detached(priority: .userInitiated) { () -> HistoryPresentation? in
            let calendar = Calendar.current, filter = request.filter
            let filtered = history.filter(filter.predicate(calendar: calendar))
            let groups = Dictionary(grouping: filtered) { calendar.startOfDay(for: $0.startTime) }
            let days = groups.map { HistoryDay(id: $0.key, records: $0.value) }.sorted { $0.id > $1.id }
            guard !Task.isCancelled else { return nil }
            let dates = history.compactMap { $0.totalReps > 0 ? $0.startTime : nil }
            let now = Date()
            let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) ?? now
            let recentReps = history.reduce(0) { $0 + ((start...now).contains($1.startTime) ? $1.totalReps : 0) }
            return HistoryPresentation(filter: filter, records: filtered, days: days, hasHistory: !dates.isEmpty,
                                       currentStreak: TrainingStreak(dates: dates, calendar: calendar).current, recentReps: recentReps,
                                       filteredReps: filtered.reduce(0) { $0 + filter.reps($1) })
        }
        let result = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        guard !Task.isCancelled, historyRequest == request, let result else { return }
        presentation = result
        if !selected.isEmpty { selected.formIntersection(result.records.map(\.id)) }
        if let id = selectedRecordID, !history.contains(where: { $0.id == id }) {
            selectedRecordID = nil; preferredHistoryColumn = .sidebar
        }
    }
    private var deletionDescription: String {
        guard !deletionIDs.isEmpty else { return "" }
        let rows = store.history.filter { deletionIDs.contains($0.id) }.sorted { $0.startTime < $1.startTime }
        guard let first = rows.first, let last = rows.last else { return "" }
        if rows.count == 1 { return first.exercises.map(\.recordName).joined(separator: " · ") + " · " + first.startTime.formatted(date: .abbreviated, time: .shortened) }
        return String(localized: "\(rows.count) 条记录") + "\n" + first.startTime.formatted(date: .abbreviated, time: .omitted) + " – " + last.startTime.formatted(date: .abbreviated, time: .omitted)
    }
    private var history: some View {
        NavigationSplitView(preferredCompactColumn: $preferredHistoryColumn) {
            historyContent
                .navigationSplitViewColumnWidth(ideal: 352)
        } detail: {
            NavigationStack {
                if let id = selectedRecordID {
                    RecordDetailView(id: id, edit: { openEditor($0) }, delete: { askDelete([$0.id]) })
                        .id(id)
                        .recordCanvasSpacing(wide: widthClass == .regular)
                } else {
                    ContentUnavailableView(String(localized: "选择训练记录"), systemImage: "list.bullet.rectangle")
                        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Studio.background)
                        .accessibilityIdentifier("record-detail-empty")
                }
            }
            .toolbar(.visible, for: .navigationBar)
        }
        .navigationSplitViewStyle(.balanced)
    }
    private var historyContent: some View {
            VStack(spacing: 0) {
                historyHeader
                if !typeSize.isAccessibilitySize { filters }
                ScrollViewReader { proxy in
                    List(selection: editMode.isEditing ? $selected : nil) {
                        if typeSize.isAccessibilitySize {
                            filters
                                .listRowInsets(EdgeInsets())
                                .listRowSeparator(.hidden).listRowBackground(Color.clear)
                                .id("record-filters")
                        }
                        Group {
                            if let presentation, presentation.filter.hasExerciseSelection || presentation.filter.period != .all {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(String(localized: "\(presentation.records.count) 条记录")).foregroundStyle(Studio.muted)
                                    Text(verbatim: "·").accessibilityHidden(true)
                                    RecordNumberText(value: String(localized: "\(presentation.filteredReps) 次"), numberFont: .title3.weight(.semibold), unitFont: Studio.Fonts.caption)
                                }.font(Studio.Fonts.caption).accessibilityElement(children: .combine)
                            } else {
                                (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))) {
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        Text("近7天").font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                                        RecordNumberText(value: String(localized: "\(presentation?.recentReps ?? 0) 次"), numberFont: .title3.weight(.semibold), unitFont: Studio.Fonts.caption)
                                    }
                                    if !typeSize.isAccessibilitySize { Spacer() }
                                    trainingStreak.font(Studio.Fonts.caption)
                                }
                            }
                        }.padding(.vertical, 5)
                            .listRowSeparator(.hidden).listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 6, leading: Studio.inset, bottom: 2, trailing: Studio.inset))
                            .id("record-overview")
                        if let id = newRecordOutsideFilter, store.history.contains(where: { $0.id == id }) {
                            Button(String(localized: "查看刚补记的记录")) {
                                newRecordOutsideFilter = nil
                                selectedRecordID = id
                                preferredHistoryColumn = .detail
                            }.buttonStyle(RecordPressStyle()).listRowSeparator(.hidden)
                                .listRowBackground(Color.clear).accessibilityIdentifier("record-open-new")
                        }
                        if let error = store.storageError {
                            Text(error).font(Studio.Fonts.caption).foregroundStyle(.red).listRowBackground(Color.clear)
                            if store.requiresRecovery {
                                Button(String(localized: "恢复备份")) { tab = 2 }
                                    .listRowBackground(Color.clear).accessibilityIdentifier("records-recover-storage")
                            }
                        }
                        #if GYMCOUNT_SYNC
                        if presentation?.hasHistory == true, !watchSetupDismissed,
                           watchSetupState == .unpaired || watchSetupState == .notInstalled {
                            HStack(alignment: .top, spacing: 8) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(String(localized: "自动计数需要 Apple Watch")).font(Studio.Fonts.section)
                                    Button(String(localized: "设置手表")) { showingSync = true }
                                        .frame(minHeight: Studio.controlHeight).accessibilityIdentifier("watch-setup-open")
                                }
                                Spacer(minLength: 0)
                                Button { watchSetupDismissed = true } label: {
                                    Image(systemName: "xmark").frame(width: Studio.controlHeight, height: Studio.controlHeight)
                                }.accessibilityLabel(String(localized: "关闭")).accessibilityIdentifier("watch-setup-dismiss")
                            }.listRowBackground(Color.clear).listRowSeparator(.hidden)
                        }
                        #endif
                        if !store.editorDrafts.isEmpty {
                            Section(String(localized: "草稿")) {
                                ForEach(store.editorDrafts) { draft in
                                    Button { editor = draft } label: {
                                        HStack {
                                            Image(systemName: "square.and.pencil")
                                            Text(draft.recordID == nil ? String(localized: "补记训练") : String(localized: "编辑记录"))
                                            Spacer()
                                            Text(draft.date, format: .dateTime.month().day()).foregroundStyle(Studio.muted)
                                        }.frame(minHeight: Studio.controlHeight).contentShape(Rectangle())
                                    }.accessibilityIdentifier("resume-record-draft")
                                }
                            }.listRowBackground(Color.clear)
                        }
                        if let presentation, filtered.isEmpty && !store.requiresRecovery {
                            VStack(spacing: 8) {
                                if !presentation.hasHistory {
                                #if GYMCOUNT_SYNC
                                    if watchSetupState == .ready {
                                        Text(String(localized: "暂无记录，在 Apple Watch 上开始训练"))
                                    } else {
                                        Button(String(localized: "暂无记录，设置 Apple Watch 后开始记录")) { showingSync = true }
                                            .buttonStyle(.plain).frame(minHeight: Studio.controlHeight)
                                            .accessibilityIdentifier("watch-setup-open")
                                    }
                                #else
                                    Text(String(localized: "暂无记录"))
                                #endif
                                } else {
                                    Text(String(localized: "暂无记录"))
                                    Button(String(localized: "清除筛选")) { filter = RecordFilter() }
                                }
                            }.font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                                .multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 120)
                                .listRowBackground(Color.clear).listRowSeparator(.hidden)
                        }
                        ForEach(presentation?.days ?? []) { day in
                            Section {
                                Text(recordDate(day.id)).font(Studio.Fonts.section).foregroundStyle(Studio.muted)
                                    .padding(.top, 14).padding(.bottom, 6).frame(minHeight: 36)
                                    .listRowInsets(EdgeInsets(top: 0, leading: Studio.inset, bottom: 0, trailing: Studio.inset))
                                    .listRowSeparator(.hidden).listRowBackground(Color.clear)
                                ForEach(day.records) { item in
                                    historyRow(item, filter: presentation?.filter ?? filter)
                                }
                            }
                        }
                    }.listStyle(.plain).environment(\.editMode, $editMode)
                        .environment(\.defaultMinListRowHeight, 0)
                        .scrollContentBackground(.hidden).background(Studio.background)
                        .listRowSeparatorTint(Studio.line)
                        .contentMargins(.top, 0, for: .scrollContent)
                        .onChange(of: filter) { _, _ in
                            proxy.scrollTo(typeSize.isAccessibilitySize ? "record-filters" : "record-overview", anchor: .top)
                        }
                        #if GYMCOUNT_SYNC
                        .refreshable { capture.requestWorkoutHistory(force: true) }
                        #endif
                }
            }.recordCanvasSpacing(sidebar: true, wide: widthClass == .regular).background(Studio.background)
            .navigationTitle(String(localized: "记录"))
            .toolbar(.hidden, for: .navigationBar)
    }
    private func historyRow(_ item: PhoneTrainingSession, filter: RecordFilter) -> some View {
        VStack(spacing: 0) {
            if editMode.isEditing {
                RecordRow(item: item, filter: filter)
            } else {
                Button {
                    selectedRecordID = item.id; preferredHistoryColumn = .detail
                } label: {
                    HStack(spacing: 8) {
                        RecordRow(item: item, filter: filter).frame(maxWidth: .infinity)
                        Image(systemName: "chevron.right").font(Studio.Fonts.axis).foregroundStyle(Studio.muted).accessibilityHidden(true)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityIdentifier("history-record")
            }
        }
        .tag(item.id)
        .listRowInsets(EdgeInsets(top: 0, leading: Studio.inset, bottom: 0, trailing: Studio.inset))
        .listRowBackground(widthClass == .regular && selectedRecordID == item.id && !editMode.isEditing ? Studio.accent.opacity(0.10) : Color.clear)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(String(localized: "删除"), role: .destructive) { askDelete([item.id]) }
            Button(String(localized: "编辑")) { openEditor(item) }.tint(Studio.accent)
        }
    }

    private var trainingStreak: some View {
        Label(String(localized: "连续 \(currentStreak) 天"), systemImage: "flame")
            .foregroundStyle(currentStreak > 0 ? Studio.accent : Studio.muted)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "连续 \(currentStreak) 天"))
            .accessibilityIdentifier("records-streak")
    }
    private var historyHeader: some View {
        RecordPageHeader(title: String(localized: "训练记录"), identifier: "records-heading") {
            HStack(spacing: 8) {
                if editMode.isEditing { historyActions }
                if !editMode.isEditing {
                    Menu {
                        historyActions
                        #if GYMCOUNT_SYNC
                        Button { showingSync = true } label: {
                            Label(String(localized: "手表同步"), systemImage: "applewatch")
                        }.accessibilityIdentifier("history-sync-workouts")
                        #endif
                    } label: {
                        Image(systemName: "ellipsis").font(.body.weight(.medium)).foregroundStyle(Studio.muted)
                            .frame(width: Studio.controlHeight, height: Studio.controlHeight)
                    }.accessibilityLabel("更多").accessibilityIdentifier("record-more-menu")
                    .accessibilityValue(String(localized: "\(filtered.count) 条记录"))
                    Button { openEditor() } label: {
                        Label("补记", systemImage: "plus").font(Studio.Fonts.control.weight(.semibold))
                            .frame(minWidth: Studio.controlHeight, minHeight: Studio.controlHeight)
                    }.accessibilityLabel(String(localized: "补记训练")).accessibilityIdentifier("add-record")
                        .disabled(store.requiresRecovery)
                }
            }
        }
    }
    @ViewBuilder private var historyActions: some View {
        if !filtered.isEmpty {
            Button(editMode.isEditing ? String(localized: "完成") : String(localized: "选择")) {
                withAnimation(RecordMotion.animation(reduced: reduceMotion)) {
                    editMode = editMode.isEditing ? .inactive : .active; selected = []
                }
            }.frame(minHeight: Studio.controlHeight).foregroundStyle(editMode.isEditing ? Studio.accent : Studio.muted)
                .accessibilityIdentifier("record-select")
        }

    }
    private var filters: some View {
        VStack(alignment: .leading, spacing: 0) {
            if filter.period == .custom && !editMode.isEditing {
                if rangeOrigin != nil {
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 12))
                    layout {
                        Button {
                            guard let original = rangeOrigin else { return }
                            rangeOrigin = nil; rangeDestination = nil; filter = original
                        } label: {
                            Label(String(localized: "返回原范围"), systemImage: "arrow.uturn.backward")
                                .fixedSize(horizontal: false, vertical: true).frame(minHeight: Studio.controlHeight)
                        }.accessibilityIdentifier("record-return-range")
                        Text(filter.rangeTitle).foregroundStyle(Studio.muted).fixedSize(horizontal: false, vertical: true)
                    }.font(Studio.Fonts.caption).padding(.horizontal, Studio.inset)
                } else {
                    Text(filter.rangeTitle).font(Studio.Fonts.caption).foregroundStyle(Studio.muted).padding(.horizontal, Studio.inset).padding(.top, 6)
                }
            }
            if editMode.isEditing {
                HStack {
                    Button(String(localized: "全选")) { selected = Set(filtered.map(\.id)) }.frame(minHeight: Studio.controlHeight)
                    Spacer()
                    Text(String(localized: "\(selected.count) 条记录")).font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                    Button(role: .destructive) { askDelete(selected) } label: {
                        Image(systemName: "trash").foregroundStyle(.red).frame(width: Studio.controlHeight, height: Studio.controlHeight)
                    }.disabled(selected.isEmpty).accessibilityLabel(String(localized: "删除所选记录"))
                }.padding(.horizontal, Studio.inset)
            } else {
                let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 16))
                layout {
                    RecordExerciseFilterButton(filter: $filter, showRange: true)
                        .accessibilityIdentifier("record-exercise-filter")
                    RecordDateFilterMenu(filter: $filter) {
                        dateRequest = RecordDateRequest(singleDay: false, start: filter.start, end: filter.end)
                    }
                    .accessibilityIdentifier("record-period-filter")
                    if typeSize < .xxLarge { Spacer(minLength: 0) }
                    Button {
                        dateRequest = RecordDateRequest(singleDay: true, start: filter.start, end: filter.end)
                    } label: {
                        Image(systemName: "calendar").font(.body).foregroundStyle(Studio.muted)
                            .frame(width: Studio.controlHeight, height: Studio.controlHeight)
                    }.accessibilityLabel(String(localized: "选择日期"))
                }.padding(.horizontal, Studio.inset)
            }
        }.buttonStyle(RecordPressStyle()).padding(.vertical, 2).background(Studio.background)
            .overlay(alignment: .bottom) { Rectangle().fill(Studio.line).frame(height: Studio.hairline) }
    }
    private func askDelete(_ ids: Set<UUID>) { deletionIDs = ids; confirmingDelete = !ids.isEmpty }
    private func openRange(_ interval: DateInterval, source: RecordFilter) {
        var destination = source
        destination.select(interval)
        guard destination != filter else { return }
        if rangeOrigin == nil { rangeOrigin = filter }
        rangeDestination = destination
        filter = destination
    }
    private func openPlanRecords(_ date: Date) {
        guard let interval = Calendar.current.dateInterval(of: .day, for: date) else { return }
        openRange(interval, source: RecordFilter())
        selectedRecordID = nil
        preferredHistoryColumn = .sidebar
        tab = 1
    }
    private func openPlanEntry(_ exercise: ExerciseType, _ date: Date) {
        openEditor(plannedExercise: exercise, date: Calendar.current.isDateInToday(date) ? .now : date)
    }
    private func openEditor(_ record: PhoneTrainingSession? = nil, source: RecordFilter? = nil,
                            plannedExercise: ExerciseType? = nil, date: Date = .now) {
        if let saved = store.editorDrafts.first(where: { draft in
            guard draft.recordID == record?.id else { return false }
            guard let plannedExercise else { return true }
            return draft.sets.first?.exercise == plannedExercise && Calendar.current.isDate(draft.date, inSameDayAs: date)
        }) { editor = saved; return }
        let exercise = record?.exercise ?? plannedExercise ?? (source ?? filter).exerciseForNewRecord(lastExercise: store.lastExercise)
        var draft = RecordEditorDraft(recordID: record?.id, date: record?.startTime ?? date, sets: record?.sets.map(RecordSetDraft.init) ?? [RecordSetDraft(exercise: exercise, weight: store.suggestedWeight(for: exercise).map { WorkoutWeight.inputText($0) } ?? "")])
        draft.duration = record?.recordedDuration.map { ($0 / 60).formatted(.number.grouping(.never)) } ?? ""
        draft.summaryReps = record.map { String($0.totalReps) } ?? ""
        draft.summaryWeight = record.flatMap { $0.hasKnownWeight ? WorkoutWeight.inputText($0.maxWeight) : nil } ?? ""
        draft.note = record?.note ?? ""; editor = draft
    }
}



private struct RecordRowValues {
    let exercises: [ExerciseType]
    let count: String
    let hasNote: Bool
    let metadata: [String]
    let spokenLabel: String

    init(item: PhoneTrainingSession, filter: RecordFilter) {
        exercises = item.exercises.filter(filter.matchesExercise)
        count = String(localized: "\(filter.reps(item)) 次")
        let time = item.startTime.formatted(date: .omitted, time: .shortened)
        let weight = item.hasKnownWeight ? String(localized: "\(filter.weight(item).formatted()) 公斤") : nil
        let duration = filter.activeDuration(item).map(RecordTrendMetric.clock)
        hasNote = !(item.note ?? "").isEmpty
        metadata = [time, weight, duration].compactMap { $0 }
        let spoken = exercises.map(\.recordName) + [count, time, weight,
            duration.map { String(localized: "训练时长") + " " + $0 },
            hasNote ? String(localized: "有备注") : nil].compactMap { $0 }
        spokenLabel = spoken.joined(separator: ", ")
    }
}

private struct RecordRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let item: PhoneTrainingSession
    let filter: RecordFilter

    var body: some View {
        let values = RecordRowValues(item: item, filter: filter)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        layout {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(values.exercises, id: \.self) { exercise in
                    HStack(alignment: .center, spacing: 8) {
                        RecordExerciseIcon(exercise: exercise, size: 44)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(exercise.recordName)
                                .font(Studio.Fonts.body.weight(.medium))
                                .fixedSize(horizontal: false, vertical: true)
                            if exercise == values.exercises.last { metadata(values) }
                        }
                    }
                }
                if values.exercises.isEmpty { metadata(values) }
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            RecordNumberText(value: values.count, numberFont: Studio.Fonts.rowMetric, unitFont: Studio.Fonts.caption)
        }.frame(minHeight: Studio.rowHeight).foregroundStyle(Studio.ink)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(values.spokenLabel)
    }

    private func metadata(_ values: RecordRowValues) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: values.metadata.joined(separator: typeSize.isAccessibilitySize ? "\n" : "   "))
                .monospacedDigit().fixedSize(horizontal: false, vertical: true)
            if values.hasNote { Image(systemName: "text.alignleft") }
        }.font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
    }
}

struct RecordDetailView: View {
    #if DEBUG || GYMCOUNT_INTERNAL_LEADERBOARD
    @EnvironmentObject private var leaderboard: WeeklyLeaderboard
    @State private var showingLeaderboard = false
    #endif
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var store: PhoneWorkoutStore
    #if GYMCOUNT_SYNC
    @EnvironmentObject private var capture: PhoneCaptureStore
    #endif
    @State private var timeline: WorkoutTimeline?
    @State private var showSensors = false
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
                            if let report = item.workoutReport {
                                RecordWholeWorkoutReport(report: report, totalReps: item.totalReps,
                                                         maximumWeight: item.hasKnownWeight ? item.maxWeight : nil,
                                                         sourceMatches: item.reportMatchesCorrection, history: store.history,
                                                         groupingEdited: item.reportGrouping != nil,
                                                         saveGrouping: { store.updateReportGrouping(id: item.id, groups: $0) })
                            } else {
                                (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(spacing: 24))) {
                                    RecordMetric(title: String(localized: "总次数"), value: String(localized: "\(item.totalReps) 次"))
                                        .accessibilityElement(children: .ignore).accessibilityLabel(String(localized: "总次数"))
                                        .accessibilityValue(String(localized: "\(item.totalReps) 次")).accessibilityIdentifier("record-total-reps")
                                    if groupedDetail, let volume = item.volume {
                                        RecordMetric(title: String(localized: "总训练量"), value: String(localized: "\(volume.formatted()) 公斤"))
                                    }
                                    if item.hasKnownWeight {
                                        RecordMetric(title: String(localized: "最大重量"), value: String(localized: "\(item.maxWeight.formatted()) 公斤"))
                                    }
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
                            DisclosureGroup(isExpanded: $showSensors) {
                                RecordReportSensors(id: item.id, startedAt: item.startTime, sets: report.sets)
                            } label: {
                                Label(String(localized: "传感器数据"), systemImage: "waveform.path")
                                    .font(Studio.Fonts.section).frame(minHeight: Studio.controlHeight)
                            }.accessibilityIdentifier("record-sensors-disclosure")
                        }.listRowInsets(EdgeInsets(top: 4, leading: Studio.inset, bottom: 12, trailing: Studio.inset))
                            .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    } else if let timeline, timeline.id == item.id {
                        Section {
                            if item.reportMatchesCorrection, !timeline.isPartial,
                               let bins = SessionHeatBins(duration: timeline.duration, completions: timeline.detectedEvents) {
                                RecordSessionHeatmap(bins: bins)
                            }
                            DisclosureGroup(isExpanded: $showSensors) {
                                RecordWorkoutTimeline(timeline: timeline)
                            } label: {
                                Label(String(localized: "传感器数据"), systemImage: "waveform.path")
                                    .font(Studio.Fonts.section).frame(minHeight: Studio.controlHeight)
                            }.accessibilityIdentifier("record-sensors-disclosure")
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
                                        Text("\(set.weight.formatted()) 公斤 × \(set.reps) 次").monospacedDigit()
                                    }.frame(minHeight: 28)
                                        .accessibilityElement(children: .ignore)
                                        .accessibilityLabel(String(localized: "第 \(index + 1) 组"))
                                        .accessibilityValue(String(localized: "\(set.weight.formatted()) 公斤 · \(set.reps) 次"))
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
