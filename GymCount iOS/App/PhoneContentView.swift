import SwiftUI
#if GYMCOUNT_SYNC
import Combine
#endif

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
    @EnvironmentObject private var journey: CompanionMemoryStore
    @EnvironmentObject private var reminders: PhoneTrainingReminder
    private var companion = CompanionPreferences()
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

    @Environment(\.locale) private var locale
    @State private var refresh = 0
    private var historyRequest: HistoryRequest {
        HistoryRequest(revision: store.historyRevision, filter: filter, refresh: refresh, locale: locale)
    }
    @State private var presentation: HistoryPresentation?
    @State private var compactJournal = false
    private var filtered: [PhoneTrainingSession] { presentation?.records ?? [] }

    var body: some View {
        TabView(selection: $tab) {
            #if GYMCOUNT_SYNC
            PhoneLiveTrainingView(live: capture.liveTraining, isSelected: tab == 4, subscribe: capture.subscribeToMotionPreview,
                                  refreshConnection: capture.requestLiveWorkout, start: { _ = try await capture.startLiveWorkout($0, willSendStart: $1) },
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
        .onChange(of: companion.isShown) { _, visible in journey.setVisible(visible) }
        .onChange(of: companion.character) { _, _ in Task { await reminders.refresh() } }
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
            HistoryPresentation.build(history, request: request)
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
    @ViewBuilder private var historyNotices: some View {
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
            Group {
                Text(String(localized: "草稿")).font(Studio.Fonts.section).accessibilityAddTraits(.isHeader)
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
            VStack(spacing: 12) {
                Image(systemName: presentation.hasHistory ? "line.3.horizontal.decrease" : "list.bullet.rectangle")
                    .font(.title).foregroundStyle(Studio.muted)
                    .accessibilityHidden(true)
                if !presentation.hasHistory {
                #if GYMCOUNT_SYNC
                    if watchSetupState == .ready {
                        Text(String(localized: "暂无记录，在 Apple Watch 上开始训练"))
                            .font(Studio.Fonts.section).foregroundStyle(Studio.ink)
                    } else {
                        Button(String(localized: "暂无记录，设置 Apple Watch 后开始记录")) { showingSync = true }
                            .buttonStyle(.plain).font(Studio.Fonts.section).foregroundStyle(Studio.ink)
                            .frame(minHeight: Studio.controlHeight)
                            .accessibilityIdentifier("watch-setup-open")
                    }
                #else
                    Text(String(localized: "暂无记录"))
                        .font(Studio.Fonts.section).foregroundStyle(Studio.ink)
                #endif
                    Button(String(localized: "补记训练")) { openEditor() }
                        .buttonStyle(StudioSecondaryButton())
                        .accessibilityIdentifier("records-empty-add")
                } else {
                    Text(String(localized: "暂无记录"))
                        .font(Studio.Fonts.section).foregroundStyle(Studio.ink)
                    Button(String(localized: "清除筛选")) { filter = RecordFilter() }
                        .buttonStyle(StudioSecondaryButton())
                }
            }.font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                .multilineTextAlignment(.center)
                .padding(.vertical, 32)
                .frame(maxWidth: .infinity, minHeight: 160)
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
        }
    }

    @ViewBuilder private var historyOverview: some View {
        if let presentation, !editMode.isEditing {
            if presentation.filter.hasExerciseSelection || presentation.filter.period != .all {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(String(localized: "\(presentation.records.count) 条记录")).foregroundStyle(Studio.muted)
                    Text(verbatim: "·").accessibilityHidden(true)
                    RecordNumberText(value: String(localized: "\(presentation.filteredReps) 次"), numberFont: .title3.weight(.semibold), unitFont: Studio.Fonts.caption)
                }.font(Studio.Fonts.caption).accessibilityElement(children: .combine)
                    .padding(.horizontal, Studio.inset).padding(.vertical, 8)
            } else {
                RecordWeekOverview(week: presentation.week, streak: presentation.currentStreak,
                                   best: presentation.todayBest, compact: compactJournal,
                                   active: tab == 1 && editor == nil && dateRequest == nil) { date in
                    guard let interval = Calendar.current.dateInterval(of: .day, for: date) else { return }
                    openRange(interval, source: filter)
                }
            }
        }
    }

    private var historyContent: some View {
        VStack(spacing: 0) {
            historyHeader
            ScrollViewReader { proxy in
                List(selection: editMode.isEditing ? $selected : nil) {
                    if typeSize.isAccessibilitySize {
                        filters
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden).listRowBackground(Color.clear)
                            .id("record-filters")
                    }
                    historyOverview
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden).listRowBackground(Color.clear)
                        .id("record-overview")
                    Section {
                        historyNotices
                        ForEach(presentation?.days ?? []) { day in
                            RecordDayHeading(day: day)
                                .listRowInsets(EdgeInsets(top: 2, leading: Studio.inset, bottom: 0, trailing: Studio.inset))
                                .listRowSeparator(.hidden).listRowBackground(Studio.background)
                            ForEach(day.records) { item in
                                historyRow(item, day: day, filter: presentation?.filter ?? filter)
                            }
                        }
                    } header: {
                        if !typeSize.isAccessibilitySize {
                            filters.textCase(nil).listRowInsets(EdgeInsets())
                        }
                    }
                }.listStyle(.plain).environment(\.editMode, $editMode)
                    .listSectionSpacing(0)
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
        }
        .onGeometryChange(for: Bool.self) { $0.size.height < 680 || $0.size.width < 390 } action: { compactJournal = $0 }
        .recordCanvasSpacing(sidebar: true, wide: widthClass == .regular).background(Studio.background)
        .navigationTitle(String(localized: "记录"))
        .toolbar(.hidden, for: .navigationBar)
    }
    private func historyRow(_ item: PhoneTrainingSession, day: HistoryDay, filter: RecordFilter) -> some View {
        let first = item.id == day.records.first?.id
        let last = item.id == day.records.last?.id
        let shape = UnevenRoundedRectangle(topLeadingRadius: first ? 18 : 0, bottomLeadingRadius: last ? 18 : 0,
                                           bottomTrailingRadius: last ? 18 : 0, topTrailingRadius: first ? 18 : 0)
        let row = RecordRow(item: item, filter: filter, awards: presentation?.bests[item.id] ?? [:], compact: compactJournal)
        return VStack(spacing: 0) {
            if editMode.isEditing {
                row
            } else {
                Button {
                    selectedRecordID = item.id; preferredHistoryColumn = .detail
                } label: {
                    HStack(spacing: 8) {
                        row.frame(maxWidth: .infinity)
                        Image(systemName: "chevron.right").font(Studio.Fonts.axis).foregroundStyle(Studio.muted).accessibilityHidden(true)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityIdentifier("history-record")
            }
        }
        .overlay(alignment: .bottom) {
            if !last { Studio.line.frame(height: Studio.hairline).padding(.leading, 8) }
        }
        .tag(item.id)
        .listRowInsets(EdgeInsets(top: 0, leading: Studio.inset + 4, bottom: 0, trailing: Studio.inset + 8))
        .listRowSeparator(.hidden)
        .listRowBackground(
            shape.fill(Studio.surface)
                .overlay {
                    if widthClass == .regular && selectedRecordID == item.id && !editMode.isEditing {
                        shape.fill(Studio.accent.opacity(0.10))
                    }
                }
                .padding(.horizontal, 10)
        )
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(String(localized: "删除"), role: .destructive) { askDelete([item.id]) }
            Button(String(localized: "编辑")) { openEditor(item) }.tint(Studio.accent)
        }
    }

    private var historyHeader: some View {
        RecordPageHeader(title: String(localized: "训练记录"), identifier: "records-heading", titleFont: .title.bold()) {
            HStack(spacing: 0) {
                if editMode.isEditing { historyActions }
                if !editMode.isEditing {
                    Button { openEditor() } label: {
                        Image(systemName: "plus").font(.body.weight(.medium)).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .frame(width: Studio.controlHeight, height: Studio.controlHeight)
                    }.accessibilityLabel(String(localized: "补记训练")).accessibilityIdentifier("add-record")
                        .disabled(store.requiresRecovery)
                    Studio.line.frame(width: Studio.hairline, height: 18)
                    Menu {
                        historyActions
                        #if GYMCOUNT_SYNC
                        Button { showingSync = true } label: {
                            Label(String(localized: "手表同步"), systemImage: "applewatch")
                        }.accessibilityIdentifier("history-sync-workouts")
                        #endif
                    } label: {
                        Image(systemName: "ellipsis").font(.body.weight(.medium)).dynamicTypeSize(...DynamicTypeSize.xxxLarge).foregroundStyle(Studio.ink)
                            .frame(width: Studio.controlHeight, height: Studio.controlHeight)
                    }.accessibilityLabel("更多").accessibilityIdentifier("record-more-menu")
                    .accessibilityValue(String(localized: "\(filtered.count) 条记录"))
                }
            }
            .background(editMode.isEditing ? .clear : Studio.surface, in: Capsule())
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
                        Text(Calendar.current.isDate(filter.start, inSameDayAs: filter.end) ? recordDate(filter.start) : filter.rangeTitle)
                            .foregroundStyle(Studio.muted).fixedSize(horizontal: false, vertical: true)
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
                    RecordDateFilterMenu(filter: $filter) {
                        dateRequest = RecordDateRequest(singleDay: false, start: filter.start, end: filter.end)
                    }
                    .accessibilityIdentifier("record-period-filter")
                    if typeSize < .xxLarge { Spacer(minLength: 0) }
                    Button {
                        dateRequest = RecordDateRequest(singleDay: true, start: filter.start, end: filter.end)
                    } label: {
                        Image(systemName: "calendar").font(.body).foregroundStyle(Studio.ink)
                            .frame(width: Studio.controlHeight, height: Studio.controlHeight)
                    }.accessibilityLabel(String(localized: "选择日期"))
                    RecordExerciseFilterButton(filter: $filter)
                        .accessibilityIdentifier("record-exercise-filter")
                }.padding(.horizontal, Studio.inset)
            }
        }.buttonStyle(RecordPressStyle()).background(Studio.background)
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
        if let rows = record?.reportDrafts { draft.sets = rows }
        draft.duration = record?.recordedDuration.map { ($0 / 60).formatted(.number.grouping(.never)) } ?? ""
        draft.summaryReps = record.map { String($0.totalReps) } ?? ""
        draft.summaryWeight = record.flatMap { $0.hasKnownWeight ? WorkoutWeight.inputText($0.maxWeight) : nil } ?? ""
        draft.note = record?.note ?? ""; editor = draft
    }
}
