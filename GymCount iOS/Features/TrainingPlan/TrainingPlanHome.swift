import SwiftUI

struct TrainingPlanHome: View {
    @EnvironmentObject private var store: PhoneWorkoutStore
    @EnvironmentObject private var journey: CompanionMemoryStore
    private var companion = CompanionPreferences()
    @EnvironmentObject private var plans: TrainingPlanStore
    @EnvironmentObject private var reminder: PhoneTrainingReminder
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let start: ((ExerciseType) async throws -> Void)?
    var connectionDetail: String?
    let freeTraining: () -> Void
    let logSet: (ExerciseType, Date) -> Void
    let showRecords: (Date) -> Void

    private enum Sheet: String, Identifiable {
        case week, recommendation, editDay
        var id: Self { self }
    }
    private struct MovementEdit: Identifiable {
        let id = UUID()
        let date: Date
        let item: PlannedExercise
    }
    @State private var movementEdit: MovementEdit?
    private struct ActivityRequest: Equatable {
        var revision: Int
        var asOf: Date
        var countFrom: Int
        var zone: String
    }
    @State private var sheet: Sheet?
    @State private var now = Date()
    @State private var selected: Date?
    @State private var activity = TrainingPlanActivity()
    @State private var loaded: ActivityRequest?
    @State private var starting = false
    @State private var startError: String?
    @State private var failedRow: ExerciseType?
    @State private var rowError = ""
    private var calendar: Calendar { TrainingPlanCalendar.local }
    private var date: Date { selected ?? now }
    private var isToday: Bool { calendar.isDate(date, inSameDayAs: now) }
    private var inPast: Bool { date < calendar.startOfDay(for: now) }
    private var request: ActivityRequest {
        .init(revision: store.historyRevision, asOf: now, countFrom: plans.schedule.startsOn ?? TrainingPlanCalendar.key(now, in: calendar),
              zone: calendar.timeZone.identifier)
    }

    var body: some View {
        GeometryReader { bounds in
            content(spacious: bounds.size.height > 660 && bounds.size.width >= 390)
        }
        .recordCanvasSpacing().background(Studio.background)
        .toolbar(.hidden, for: .navigationBar)
        .task(id: request) {
            guard loaded != request else { return }
            let revision = request, records = store.history, moment = Date(), zone = calendar
            let task = Task.detached(priority: .userInitiated) {
                TrainingPlanActivity(records: records, now: moment, calendar: zone, countingFrom: revision.countFrom)
            }
            let result = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
            guard !Task.isCancelled, revision == request else { return }
            activity = result
            loaded = revision
        }
        .onChange(of: store.historyRevision) { _, _ in refreshDate() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { refreshDate() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in refreshDate() }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refreshDate() }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in selected = nil; refreshDate() }
        .alert(rowError, isPresented: Binding(get: { failedRow != nil }, set: { if !$0 { failedRow = nil } }), presenting: failedRow) { exercise in
            Button(String(localized: "手动补记")) { logSet(exercise, date) }
            Button(String(localized: "取消"), role: .cancel) {}
        }
        .sheet(item: $movementEdit) { edit in
            let day = plans.schedule.day(on: edit.date, in: calendar)
            let options = ExerciseType.trainingOptions.filter { exercise in
                exercise == edit.item.exercise || day?.exercises.contains(where: { $0.exercise == exercise }) != true
            }
            TrainingMovementEditor(initial: edit.item, options: options, offersScope: true) { updated, repeating in
                guard var current = plans.schedule.day(on: edit.date, in: calendar),
                      let index = current.exercises.firstIndex(of: edit.item) else { return false }
                current.exercises[index] = updated
                return plans.save(current, on: edit.date, repeating: repeating)
            }
        }
        .sheet(item: $sheet) { destination in
            switch destination {
            case .week: TrainingWeekEditor(today: now, activity: activity)
            case .recommendation:
                NavigationStack {
                    TrainingRecommendationSetup(today: now, recent: activity.recent) { sheet = nil; selected = nil }
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button(String(localized: "取消")) { sheet = nil } } }
                }
            case .editDay:
                NavigationStack {
                    TrainingDayEditor(date: date, initial: plans.schedule.day(on: date, in: calendar), canSetScope: true, repeatsByDefault: false) { edited, repeating in
                        plans.save(edited, on: date, repeating: repeating)
                    }.toolbar { ToolbarItem(placement: .cancellationAction) { Button(String(localized: "取消")) { sheet = nil } } }
                }
            }
        }
    }

    private var currentTrainingPlan: PlannedTrainingDay? {
        guard plans.error == nil, loaded == request,
              let plan = plans.schedule.day(on: date, in: calendar), !plan.isRest else { return nil }
        return plan
    }

    private var pinsBottomActions: Bool {
        !typeSize.isAccessibilitySize && currentTrainingPlan != nil
    }

    private var greetingActive: Bool { sheet == nil && movementEdit == nil && !starting }

    private func content(spacious: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            RecordPageHeader(title: isToday ? String(localized: "今日训练") : date.formatted(.dateTime.month().day().weekday()),
                             identifier: "plan-heading") {
                HStack(spacing: 8) {
                    if !isToday {
                        Button { select(now) } label: {
                            Text(String(localized: "今天"))
                                .foregroundStyle(Studio.accent)
                                .padding(.horizontal, 8)
                                .frame(minHeight: Studio.controlHeight)
                        }.accessibilityIdentifier("plan-today")
                    }
                    Button { sheet = .week } label: {
                        HStack(spacing: 4) { Text(String(localized: "周计划")); Image(systemName: "chevron.forward") }
                            .foregroundStyle(Studio.accent).frame(minHeight: Studio.controlHeight)
                    }.accessibilityIdentifier("plan-week")
                }
            }
            weekStrip.padding(.horizontal, Studio.inset)
            if !isToday { Rectangle().fill(Studio.line).frame(height: Studio.hairline) }
            ScrollView {
                VStack(alignment: .leading, spacing: Studio.spacing) {
                    if let error = plans.error {
                        Text(error)
                        Button(String(localized: "重试")) { plans.reload() }.buttonStyle(StudioSecondaryButton())
                    } else if let plan = plans.schedule.day(on: date, in: calendar) {
                        if loaded != request { ProgressView().frame(maxWidth: .infinity, minHeight: Studio.rowHeight) }
                        else if plan.isRest { restDay }
                        else { trainingDay(plan, spacious: spacious) }
                    } else { unplanned }
                }
                .padding(.horizontal, Studio.inset)
                .padding(.top, isToday && plans.error == nil ? 0 : Studio.inset)
                .padding(.bottom, Studio.inset)
                .frame(maxWidth: 640, alignment: .leading).frame(maxWidth: .infinity)
            }
            .background(isToday ? Studio.surface : Studio.background)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if pinsBottomActions, let plan = currentTrainingPlan {
                    trainingActions(plan)
                        .padding(.horizontal, Studio.inset)
                        .padding(.vertical, 8)
                        .frame(maxWidth: 640, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        .background(isToday ? Studio.surface : Studio.background)
                }
            }
        }
    }

    @ViewBuilder private var weekStrip: some View {
        let dates = TrainingPlanCalendar.week(of: now, in: calendar)
        if typeSize.isAccessibilitySize {
            Menu {
                ForEach(dates, id: \.self) { day in
                    Button(day.formatted(.dateTime.month().day().weekday(.wide))) { select(day) }
                }
            } label: {
                Label(date.formatted(.dateTime.weekday(.wide)), systemImage: "calendar")
                    .font(Studio.Fonts.body).frame(minHeight: Studio.controlHeight)
            }.accessibilityIdentifier("plan-week-menu")
        } else {
            HStack(spacing: 1) {
                ForEach(dates, id: \.self) { day in
                    let current = calendar.isDate(day, inSameDayAs: date)
                    let dayIsToday = calendar.isDate(day, inSameDayAs: now)
                    let plan = plans.schedule.day(on: day, in: calendar)
                    let weekday = calendar.component(.weekday, from: day)
                    Button { select(day) } label: {
                        VStack(spacing: 3) {
                            Text(day, format: .dateTime.weekday(.narrow))
                                .font(Studio.Fonts.body.weight(current || dayIsToday ? .semibold : .regular))
                                .frame(minWidth: 32, minHeight: 26)
                                .background(current ? Studio.accent : (dayIsToday ? Studio.accent.opacity(0.12) : .clear),
                                            in: RoundedRectangle(cornerRadius: Studio.controlRadius))
                                .overlay {
                                    if dayIsToday && !current {
                                        RoundedRectangle(cornerRadius: Studio.controlRadius).strokeBorder(Studio.accent.opacity(0.45), lineWidth: 1)
                                    }
                                }
                                .foregroundStyle(current ? Studio.onAccent : (dayIsToday ? Studio.accent : Studio.ink))
                            Capsule().fill(plan?.isRest == false ? Studio.accent : .clear).frame(width: 8, height: 2)
                        }.frame(maxWidth: .infinity, minHeight: Studio.controlHeight).contentShape(Rectangle())
                    }.buttonStyle(RecordPressStyle()).accessibilityAddTraits(current ? .isSelected : [])
                        .accessibilityLabel(day.formatted(.dateTime.month().day().weekday(.wide)))
                        .accessibilityValue(plan?.title ?? String(localized: "待安排"))
                        .accessibilityIdentifier("plan-weekday-\(weekday)")
                }
            }
        }
    }

    private func select(_ day: Date) {
        withAnimation(RecordMotion.press(reduced: reduceMotion)) { selected = day }
        startError = nil
    }

    private func trainingDay(_ plan: PlannedTrainingDay, spacious: Bool) -> some View {
        let day = activity.day(on: date, in: calendar)
        let done = day.completed(plan), finished = done == plan.target
        let minutes = day.duration.map { ($0 / 60).rounded(.down).formatted(.number.grouping(.never)) } ?? (day.hasRecords ? "—" : "0")
        let progress = VStack(alignment: .leading, spacing: spacious ? 6 : 2) {
            if isToday {
                Button { sheet = .editDay } label: {
                    HStack(spacing: 6) {
                        Text(finished ? String(localized: "今日已达标") : plan.title)
                            .font(Studio.Fonts.title.bold()).multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Image(systemName: "pencil").font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                    }.frame(minHeight: Studio.controlHeight)
                }.buttonStyle(StudioRowPressStyle()).accessibilityLabel(String(localized: "编辑这天"))
            } else {
                Text(plan.title).font(Studio.Fonts.modalTitle)
            }
            setCount(done, target: plan.target, prominent: isToday)
                .accessibilityIdentifier("plan-progress")
            StudioProgressBar(value: Double(done), total: Double(plan.target),
                              tint: setProgressColor(done, target: plan.target), height: 6)
                .background(Studio.ink.opacity(0.12), in: Capsule())
                .padding(.vertical, spacious ? 4 : 1)
                .animation(RecordMotion.press(reduced: reduceMotion), value: done)
            metricLayout {
                Text(String(localized: "动作时长"))
                Text("\(minutes)/\(reminder.goalMinutes) 分钟").monospacedDigit()
            }
            .font(Studio.Fonts.caption)
            .foregroundStyle(Studio.ink.opacity(0.8))
            .fixedSize(horizontal: false, vertical: true)
        }
        return VStack(alignment: .leading, spacing: isToday ? 0 : Studio.spacing) {
            if isToday {
                TrainingPlanGreeting(moment: finished ? .complete : done > 0 ? .resume : .ready,
                                     active: greetingActive,
                                     exercise: plan.exercises.first { day.completed($0) < $0.sets }?.exercise) { progress }
            } else {
                progress.padding(Studio.inset)
                    .background(Studio.surface, in: RoundedRectangle(cornerRadius: Studio.mediaRadius))
            }

            VStack(spacing: 0) {
                ForEach(plan.exercises) { item in
                    exerciseRow(item, completed: day.completed(item), spacious: spacious)
                    Rectangle().fill(Studio.line).frame(height: Studio.hairline)
                }
            }

            if !pinsBottomActions {
                trainingActions(plan)
            }
        }
    }

    @ViewBuilder
    private func trainingActions(_ plan: PlannedTrainingDay) -> some View {
        let day = activity.day(on: date, in: calendar)
        let done = day.completed(plan)
        VStack(alignment: .leading, spacing: 10) {
            if isToday {
                let next = plan.exercises.first { day.completed($0) < $0.sets }
                let actions = typeSize >= .xxLarge
                    ? AnyLayout(VStackLayout(spacing: 10))
                    : AnyLayout(HStackLayout(spacing: 10))
                actions {
                    if let next {
                        if let start, next.exercise.canStartWorkout {
                            primary(done == 0 ? String(localized: "开始训练") : String(localized: "继续训练"),
                                    symbol: "play.fill") {
                                begin(next.exercise, using: start)
                            }.disabled(starting)
                        } else {
                            primary(String(localized: "手动补记")) { logSet(next.exercise, date) }
                        }
                    } else {
                        primary(String(localized: "查看今日记录")) { showRecords(date) }
                    }
                    freeButton
                }
                if let next, next.exercise.canStartWorkout {
                    if let message = startError ?? connectionDetail {
                        Text(message).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                            .accessibilityIdentifier("plan-connection")
                    }
                    if startError != nil, start != nil {
                        Button(String(localized: "手动补记")) { logSet(next.exercise, date) }
                            .frame(maxWidth: .infinity)
                            .buttonStyle(StudioSecondaryButton())
                    }
                }
            } else if inPast {
                primary(String(localized: "查看记录")) { showRecords(date) }
            } else {
                primary(String(localized: "编辑这天")) { sheet = .editDay }
            }
        }
    }

    private var metricLayout: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) :
            AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 4))
    }

    private func setProgressColor(_ completed: Int, target: Int) -> Color {
        if completed >= target { return Studio.success }
        if completed > 0 { return Studio.warning }
        return Studio.muted
    }

    private func setCount(_ completed: Int, target: Int, prominent: Bool = false) -> some View {
        let finished = completed >= target
        let state = finished ? String(localized: "已完成") : completed > 0 ? String(localized: "进行中") : String(localized: "未开始")
        var text = AttributedString(localized: "\(completed)/\(target) 组")
        text.font = prominent ? Studio.Fonts.section : Studio.Fonts.body
        if prominent, let slash = text.characters.firstIndex(of: "/") {
            text[text.startIndex..<slash].font = .largeTitle.bold()
            text[text.startIndex..<slash].kern = 2
            text[text.startIndex..<slash].foregroundColor = Studio.ink
        }
        return HStack(alignment: .firstTextBaseline, spacing: 4) {
            if finished { Image(systemName: "checkmark.circle.fill").font(Studio.Fonts.caption) }
            Text(text).monospacedDigit()
        }
        .foregroundStyle(completed == 0 && prominent ? Studio.ink.opacity(0.8) : setProgressColor(completed, target: target))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(completed)/\(target) 组"))
        .accessibilityValue(Text(state))
        .accessibilityAddTraits(.isStaticText)
    }

    private func exerciseRow(_ item: PlannedExercise, completed: Int, spacious: Bool) -> some View {
        let canLog = isToday || inPast
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) :
            AnyLayout(HStackLayout(spacing: 8))
        let row = HStack(spacing: 12) {
            RecordExerciseIcon(exercise: item.exercise, size: typeSize.isAccessibilitySize ? 42 : (spacious ? 72 : 60))
            layout {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.exercise.recordName).font(Studio.Fonts.section)
                    HStack(spacing: 6) {
                        Text("\(item.reps) 次/组").font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                        if isToday && completed < item.sets {
                            Image(systemName: (start != nil && item.exercise.canStartWorkout) ? "play.fill" : "plus.circle")
                                .font(Studio.Fonts.axis)
                                .foregroundStyle(Studio.accent)
                                .accessibilityHidden(true)
                        }
                    }
                    if item.exercise.usesManualCounting {
                        Text(String(localized: "手动计数")).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    } else if !item.exercise.canStartWorkout {
                        if inPast {
                            Button(String(localized: "手动补记")) { logSet(item.exercise, date) }
                                .font(Studio.Fonts.control).foregroundStyle(Studio.accent)
                                .frame(minHeight: Studio.controlHeight).accessibilityIdentifier("plan-log-\(item.exercise.rawValue)")
                        } else { Text(String(localized: "手动补记")).font(Studio.Fonts.caption).foregroundStyle(Studio.muted) }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                setCount(completed, target: item.sets)
                    .fixedSize(horizontal: true, vertical: false).accessibilityIdentifier("plan-count-\(item.exercise.rawValue)")
            }
        }
        .padding(.vertical, 4).frame(minHeight: Studio.rowHeight).contentShape(Rectangle())
        return HStack(spacing: 4) {
            Group {
                if isToday {
                    Button {
                        if let start, item.exercise.canStartWorkout {
                            begin(item.exercise, using: start, fromRow: true)
                        } else { logSet(item.exercise, date) }
                    } label: { row }
                    .buttonStyle(StudioRowPressStyle()).disabled(starting)
                    .accessibilityIdentifier("plan-train-\(item.exercise.rawValue)")
                } else { row }
            }
            .contextMenu {
                if canLog { Button(String(localized: "手动补记")) { logSet(item.exercise, date) } }
            }
            if !inPast {
                Button {
                    movementEdit = MovementEdit(date: date, item: item)
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .frame(width: Studio.controlHeight, height: Studio.controlHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioRowPressStyle()).foregroundStyle(Studio.muted)
                .disabled(starting)
                .accessibilityLabel(item.exercise.recordName + " · " + String(localized: "编辑"))
                .accessibilityIdentifier("plan-adjust-\(item.exercise.rawValue)")
            }
        }
    }

    @ViewBuilder private var restDay: some View {
        if isToday {
            TrainingPlanGreeting(moment: .rest, active: greetingActive) {
                Text("今天休息").font(Studio.Fonts.title)
            }
        } else {
            Text("休息日").font(Studio.Fonts.title)
        }
        if let (next, plan) = plans.schedule.nextTraining(after: date, in: calendar) {
            VStack(alignment: .leading, spacing: 4) {
                Text("下次训练").font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                Text(next.formatted(.dateTime.month().day().weekday(.wide)) + " · " + plan.title).font(Studio.Fonts.section)
            }
        }
        if isToday { freeButton }
        if !inPast { Button(String(localized: "编辑这天")) { sheet = .editDay }.buttonStyle(StudioSecondaryButton()) }
        else { Button(String(localized: "查看记录")) { showRecords(date) }.buttonStyle(StudioSecondaryButton()) }
    }

    @ViewBuilder private var unplanned: some View {
        if plans.schedule.startsOn != nil {
            Text("当日没有计划").font(Studio.Fonts.section)
            Button(String(localized: "查看记录")) { showRecords(date) }.buttonStyle(StudioSecondaryButton())
        } else {
            let today = activity.day(on: date, in: calendar)
            let returning = isToday && companion.isShown && store.history.contains {
                $0.totalReps > 0 && $0.startTime <= .now
            }
            if isToday {
                TrainingPlanGreeting(moment: .unplanned, active: greetingActive) {
                    UnplannedTrainingTitle(today: today, returning: returning, days: journey.insights.days)
                }
            } else {
                Image(systemName: "calendar.badge.plus").font(.largeTitle).foregroundStyle(Studio.accent).accessibilityHidden(true)
                Text("安排每周训练").font(Studio.Fonts.title)
            }
            if returning {
                primary(String(localized: "自由训练"), symbol: "dumbbell.fill", id: "plan-free", action: freeTraining)
            } else {
                primary(String(localized: "用推荐方案")) { sheet = .recommendation }
                Button { sheet = .week } label: { Text("自己安排").frame(maxWidth: .infinity) }
                    .buttonStyle(StudioSecondaryButton()).accessibilityIdentifier("plan-create")
                freeButton
            }
        }
    }
    private func primary(_ title: String, symbol: String? = nil, id: String = "plan-primary", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if starting { ProgressView().tint(Studio.onAccent) }
                else if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
                Text(title).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, minHeight: Studio.controlHeight)
        }.buttonStyle(StudioPrimaryButton()).accessibilityIdentifier(id)
    }
    private var freeButton: some View {
        Button(action: freeTraining) {
            HStack(spacing: 8) {
                Image(systemName: "dumbbell.fill").accessibilityHidden(true)
                Text(String(localized: "自由训练"))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }.buttonStyle(StudioSecondaryButton())
            .overlay(Studio.accent.opacity(0.08).clipShape(RoundedRectangle(cornerRadius: Studio.controlRadius)).allowsHitTesting(false))
            .accessibilityIdentifier("plan-free")
    }
    private func begin(_ exercise: ExerciseType, using start: @escaping (ExerciseType) async throws -> Void, fromRow: Bool = false) {
        guard !starting else { return }
        starting = true
        startError = nil
        Task { @MainActor in
            defer { starting = false }
            do { try await start(exercise) } catch {
                if fromRow {
                    rowError = error.localizedDescription
                    failedRow = exercise
                } else { startError = error.localizedDescription }
            }
        }
    }
    private func refreshDate() {
        let moment = Date()
        if !calendar.isDate(moment, inSameDayAs: now) { selected = nil; startError = nil }
        now = moment
    }
}
