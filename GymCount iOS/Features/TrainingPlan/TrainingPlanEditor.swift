import SwiftUI

struct TrainingWeekEditor: View {
    @EnvironmentObject private var plans: TrainingPlanStore
    @Environment(\.dismiss) private var dismiss
    let today: Date
    let activity: TrainingPlanActivity
    @State private var weekOf: Date
    @State private var recommending = false
    private var calendar: Calendar { TrainingPlanCalendar.local }

    init(today: Date, activity: TrainingPlanActivity) {
        self.today = today
        self.activity = activity
        _weekOf = State(initialValue: today)
    }

    var body: some View {
        let dates = TrainingPlanCalendar.week(of: weekOf, in: calendar)
        let trainingDays = dates.compactMap { date -> (Date, PlannedTrainingDay)? in
            guard let day = plans.schedule.day(on: date, in: calendar), !day.isRest else { return nil }
            return (date, day)
        }
        let completed = trainingDays.filter { date, plan in activity.day(on: date, in: calendar).completed(plan) == plan.target }.count
        NavigationStack {
            List {
                Section {
                    HStack {
                        weekButton(-1)
                        Spacer()
                        if let first = dates.first, let last = dates.last {
                            Text(first.formatted(.dateTime.month().day()) + " – " + last.formatted(.dateTime.month().day()))
                                .font(Studio.Fonts.section)
                        }
                        Spacer()
                        weekButton(1)
                    }
                    if !trainingDays.isEmpty {
                        LabeledContent(String(localized: "本周达标训练日"), value: "\(completed)/\(trainingDays.count)")
                            .monospacedDigit()
                    }
                }.recordSectionStyle()
                Section {
                    ForEach(dates, id: \.self) { date in
                        let scheduled = plans.schedule.day(on: date, in: calendar)
                        NavigationLink {
                            dayDestination(date, scheduled)
                        } label: {
                            TrainingWeekRow(date: date, day: scheduled)
                        }.accessibilityIdentifier("week-edit-\(calendar.component(.weekday, from: date))")
                    }
                }.recordSectionStyle()
                Section {
                    Button { recommending = true } label: { Label(String(localized: "用推荐方案"), systemImage: "calendar.badge.plus") }
                        .accessibilityIdentifier("week-recommend")
                }.recordSectionStyle()
            }
            .recordListStyle()
            .navigationTitle(String(localized: "周计划")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(String(localized: "完成")) { dismiss() } } }
            .navigationDestination(isPresented: $recommending) {
                TrainingRecommendationSetup(today: today, recent: activity.recent, adopted: { dismiss() })
            }
        }
    }

    @ViewBuilder private func dayDestination(_ date: Date, _ scheduled: PlannedTrainingDay?) -> some View {
        let inCurrentWeek = TrainingPlanCalendar.week(of: today, in: calendar).contains(date)
        let upcoming = calendar.date(byAdding: .weekOfYear, value: 1, to: date) ?? date
        let editDate = date < calendar.startOfDay(for: today) && scheduled == nil && inCurrentWeek ? upcoming : date
        if editDate >= calendar.startOfDay(for: today) {
            TrainingDayEditor(date: editDate, initial: plans.schedule.day(on: editDate, in: calendar), canSetScope: true) { day, repeating in
                plans.save(day, on: editDate, repeating: repeating)
            }
        } else {
            let past = activity.day(on: date, in: calendar)
            List {
                Section {
                    Text(scheduled?.title ?? String(localized: "尚未设置训练计划")).font(Studio.Fonts.section)
                    ForEach(scheduled?.exercises ?? []) { item in
                        LabeledContent { Text("\(past.completed(item))/\(item.sets) 组") } label: { RecordExerciseLabel(exercise: item.exercise) }
                    }
                }.recordSectionStyle()
                Section {
                    let delta = (calendar.component(.weekday, from: date) - calendar.component(.weekday, from: today) + 7) % 7
                    let next = calendar.date(byAdding: .day, value: delta, to: calendar.startOfDay(for: today))!
                    NavigationLink(String(localized: "编辑下一次安排")) {
                        TrainingDayEditor(date: next, initial: plans.schedule.day(on: next, in: calendar), canSetScope: true) { day, repeating in
                            plans.save(day, on: next, repeating: repeating)
                        }
                    }
                }.recordSectionStyle()
            }.recordListStyle().navigationTitle(date.formatted(.dateTime.month().day().weekday()))
        }
    }

    private func weekButton(_ direction: Int) -> some View {
        Button { weekOf = calendar.date(byAdding: .weekOfYear, value: direction, to: weekOf) ?? weekOf } label: {
            Image(systemName: direction < 0 ? "chevron.backward" : "chevron.forward")
                .frame(width: Studio.controlHeight, height: Studio.controlHeight)
        }.buttonStyle(.borderless)
            .accessibilityLabel(direction < 0 ? String(localized: "上一周") : String(localized: "下一周"))
    }
}

private struct TrainingWeekRow: View {
    let date: Date
    let day: PlannedTrainingDay?
    var body: some View {
        HStack(spacing: Studio.spacing) {
            Text(date, format: .dateTime.weekday(.abbreviated)).font(Studio.Fonts.section)
            VStack(alignment: .leading, spacing: 3) {
                Text(day?.title ?? String(localized: "待安排")).font(Studio.Fonts.body)
                if let day, !day.isRest {
                    Text(day.exercises.map { $0.exercise.recordName }.joined(separator: " · "))
                        .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                }
            }
            Spacer(minLength: 0)
        }.frame(minHeight: Studio.controlHeight).accessibilityElement(children: .combine)
    }
}

struct TrainingDayEditor: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var plans: TrainingPlanStore
    let date: Date
    let canSetScope: Bool
    let available: [ExerciseType]
    let save: (PlannedTrainingDay, Bool) -> Bool
    @State private var draft: PlannedTrainingDay
    @State private var resting: Bool
    @State private var repeating = true
    @State private var adding = false
    @State private var changing: PlannedExercise?
    @State private var failed = false

    init(date: Date, initial: PlannedTrainingDay?, canSetScope: Bool, available: [ExerciseType] = ExerciseType.trainingOptions,
         repeatsByDefault: Bool = true, save: @escaping (PlannedTrainingDay, Bool) -> Bool) {
        self.date = date
        self.canSetScope = canSetScope
        self.available = available
        _repeating = State(initialValue: repeatsByDefault)
        self.save = save
        _draft = State(initialValue: initial ?? PlannedTrainingDay())
        _resting = State(initialValue: initial?.isRest ?? false)
    }

    var body: some View {
        List {
            Section {
                Picker(String(localized: "日程类型"), selection: $resting) {
                    Text("训练日").tag(false)
                    Text("休息日").tag(true)
                }.pickerStyle(.segmented)
                if !resting {
                    TextField(draft.theme?.title ?? String(localized: "训练日名称"), text: $draft.name)
                        .accessibilityLabel(String(localized: "训练日名称")).accessibilityIdentifier("plan-day-name")
                }
            }.recordSectionStyle()
            if !resting {
                Section {
                    if !draft.exercises.isEmpty {
                        Picker(String(localized: "训练量"), selection: Binding<TrainingVolume?>(
                            get: { TrainingVolume.allCases.first { level in
                                draft.exercises.allSatisfy { $0.sets == level.sets(for: $0.exercise) }
                            } },
                            set: { level in
                                guard let level else { return }
                                for i in draft.exercises.indices {
                                    draft.exercises[i].sets = level.sets(for: draft.exercises[i].exercise)
                                }
                            })) {
                            Text("自定义").tag(nil as TrainingVolume?).disabled(true)
                            ForEach(TrainingVolume.allCases, id: \.self) { level in
                                let total = draft.exercises.reduce(0) { $0 + level.sets(for: $1.exercise) }
                                Text("\(level.title) · \(total) 组").tag(Optional(level))
                            }
                        }.accessibilityIdentifier("plan-day-volume")
                    }
                    ForEach(draft.exercises) { item in
                        HStack(spacing: 8) {
                            Button { changing = item } label: {
                                HStack {
                                    RecordExerciseLabel(exercise: item.exercise, size: 32)
                                    Spacer()
                                    Text("\(item.sets)组 × \(item.reps)次").font(Studio.Fonts.caption).monospacedDigit()
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityIdentifier("plan-edit-\(item.exercise.rawValue)")
                            Menu {
                                Button(String(localized: "上移")) { move(item, by: -1) }.disabled(item.id == draft.exercises.first?.id)
                                Button(String(localized: "下移")) { move(item, by: 1) }.disabled(item.id == draft.exercises.last?.id)
                                Button(String(localized: "移除"), role: .destructive) { draft.exercises.removeAll { $0.id == item.id } }
                            } label: { Image(systemName: "ellipsis").frame(width: Studio.controlHeight, height: Studio.controlHeight) }
                            .accessibilityLabel(item.exercise.recordName + " " + String(localized: "更多"))
                        }
                    }
                    Button { adding = true } label: { Label(String(localized: "添加动作"), systemImage: "plus") }
                        .disabled(draft.exercises.count >= available.count)
                        .accessibilityIdentifier("plan-add-exercise")
                } header: { RecordSectionTitle(String(localized: "动作")) }.recordSectionStyle()
            }
            if canSetScope {
                Section {
                    Picker(String(localized: "适用范围"), selection: $repeating) {
                        Text("只改这一天").tag(false)
                        Text("从这天起每周重复").tag(true)
                    }.accessibilityIdentifier("plan-repeat")
                }.recordSectionStyle()
            }
        }
        .recordListStyle()
        .navigationTitle(date.formatted(.dateTime.month().day().weekday(.wide))).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "保存")) {
                    var day = resting ? PlannedTrainingDay() : draft
                    day.name = day.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    if save(day, repeating) { dismiss() } else { failed = true }
                }.disabled(!resting && draft.exercises.isEmpty).accessibilityIdentifier("plan-day-save")
            }
        }
        .sheet(isPresented: $adding) { movementForm(initial: nil) }
        .sheet(item: $changing) { item in movementForm(initial: item) }
        .alert(plans.error ?? String(localized: "训练计划保存失败，请重试"), isPresented: $failed) {
            Button(String(localized: "好"), role: .cancel) {}
        }
    }

    private func movementForm(initial: PlannedExercise?) -> some View {
        let options = available.filter { exercise in
            initial?.exercise == exercise || !draft.exercises.contains { $0.exercise == exercise }
        }
        return TrainingMovementEditor(initial: initial, options: options) { updated, _ in
            if let initial, let index = draft.exercises.firstIndex(where: { $0.id == initial.id }) {
                draft.exercises[index] = updated
            } else { draft.exercises.append(updated) }
            return true
        }
    }
    private func move(_ item: PlannedExercise, by offset: Int) {
        guard let index = draft.exercises.firstIndex(where: { $0.id == item.id }),
              draft.exercises.indices.contains(index + offset) else { return }
        draft.exercises.swapAt(index, index + offset)
    }
}

struct TrainingMovementEditor: View {
    @Environment(\.dismiss) private var dismiss
    let options: [ExerciseType]
    @EnvironmentObject private var plans: TrainingPlanStore
    let offersScope: Bool
    let save: (PlannedExercise, Bool) -> Bool
    @State private var repeating = false
    @State private var failed = false
    @State private var item: PlannedExercise
    init(initial: PlannedExercise?, options: [ExerciseType], offersScope: Bool = false, save: @escaping (PlannedExercise, Bool) -> Bool) {
        self.offersScope = offersScope
        self.options = options
        self.save = save
        _item = State(initialValue: initial ?? PlannedExercise(exercise: options.first ?? .benchPress, sets: 3, reps: 8))
    }
    var body: some View {
        NavigationStack {
            Form {
                Picker(String(localized: "动作"), selection: $item.exercise) {
                    ForEach(options, id: \.self) { Text($0.recordName).tag($0) }
                }.accessibilityIdentifier("plan-movement-picker")
                if item.exercise.usesManualCounting {
                    Label(String(localized: "手动计数"), systemImage: "hand.tap").foregroundStyle(Studio.muted)
                } else if !item.exercise.canStartWorkout {
                    Label(String(localized: "手动补记"), systemImage: "square.and.pencil").foregroundStyle(Studio.muted)
                }
                Stepper(value: $item.sets, in: 1...99) { LabeledContent(String(localized: "目标组数"), value: "\(item.sets)") }
                    .accessibilityIdentifier("plan-movement-sets")
                Stepper(value: $item.reps, in: 1...999) { LabeledContent(String(localized: "每组次数"), value: "\(item.reps)") }
                    .accessibilityIdentifier("plan-movement-reps")
                if offersScope {
                    Picker(String(localized: "适用范围"), selection: $repeating) {
                        Text("只改这一天").tag(false)
                        Text("从这天起每周重复").tag(true)
                    }
                }
            }.recordListStyle()
            .navigationTitle(String(localized: "计划动作")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "取消")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) {
                        if save(item, repeating) { dismiss() } else { failed = true }
                    }
                        .disabled(!options.contains(item.exercise)).accessibilityIdentifier("plan-movement-save")
                }
            }
        }.presentationDetents([.medium, .large])
        .alert(plans.error ?? String(localized: "训练计划保存失败，请重试"), isPresented: $failed) {
            Button(String(localized: "好"), role: .cancel) {}
        }
    }
}

struct TrainingRecommendationSetup: View {
    let today: Date
    let recent: [ExerciseType: Int]
    let adopted: () -> Void
    @State private var weekdays: Set<Int> = [2, 4, 6]
    @State private var equipment: Set<ExerciseEquipment> = [.barbell, .dumbbell]
    @State private var volume = TrainingVolume.standard
    @State private var previewing = false
    private var dates: [Date] {
        let calendar = TrainingPlanCalendar.local
        return TrainingPlanCalendar.week(of: today, in: calendar).map { date in
            date < calendar.startOfDay(for: today) ? calendar.date(byAdding: .weekOfYear, value: 1, to: date) ?? date : date
        }
    }

    var body: some View {
        List {
            Section {
                RecordChoiceGrid(minimumWidth: 66) {
                    ForEach(dates, id: \.self) { date in
                        let weekday = TrainingPlanCalendar.local.component(.weekday, from: date)
                        choice(date.formatted(.dateTime.weekday(.abbreviated)), value: weekday, in: $weekdays)
                            .accessibilityLabel(date.formatted(.dateTime.weekday(.wide)))
                            .accessibilityIdentifier("plan-choose-weekday-\(weekday)")
                    }
                }
            } header: { RecordSectionTitle(String(localized: "可训练的日子")) }.recordSectionStyle()
            Section {
                RecordChoiceGrid(minimumWidth: 105) {
                    ForEach(ExerciseEquipment.allCases.filter { gear in
                        ExerciseType.trainingOptions.contains { $0.equipment == gear && $0.canStartWorkout }
                    }, id: \.self) { gear in
                        choice(gear.title, value: gear, in: $equipment).accessibilityIdentifier("plan-gear-\(gear.rawValue)")
                    }
                }
            } header: { RecordSectionTitle(String(localized: "可用器械")) }.recordSectionStyle()
            Section {
                Picker(String(localized: "训练量"), selection: $volume) {
                    ForEach(TrainingVolume.allCases, id: \.self) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).accessibilityIdentifier("plan-recommended-volume")
            } header: { RecordSectionTitle(String(localized: "训练量")) }.recordSectionStyle()
        }
        .recordListStyle().navigationTitle(String(localized: "推荐方案")).navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button { previewing = true } label: { Text("预览计划").frame(maxWidth: .infinity) }
                .buttonStyle(StudioPrimaryButton()).disabled(weekdays.isEmpty || equipment.isEmpty)
                .padding(Studio.inset).background(Studio.background).accessibilityIdentifier("plan-preview")
        }
        .navigationDestination(isPresented: $previewing) {
            TrainingRecommendationPreview(dates: dates, available: ExerciseType.trainingOptions.filter {
                $0.canStartWorkout && equipment.contains($0.equipment)
            }, week: TrainingPlanRecommendations.week(
                weekdays: weekdays, equipment: equipment, recent: recent, volume: volume), adopted: adopted)
        }
    }
    private func choice<T: Hashable>(_ title: String, value: T, in selection: Binding<Set<T>>) -> some View {
        let selected = selection.wrappedValue.contains(value)
        return RecordChoiceButton(title, selected: selected) {
            if selected { selection.wrappedValue.remove(value) } else { selection.wrappedValue.insert(value) }
        }
    }
}

private struct TrainingRecommendationPreview: View {
    @EnvironmentObject private var plans: TrainingPlanStore
    let dates: [Date]
    let available: [ExerciseType]
    let adopted: () -> Void
    @State private var week: [Int: PlannedTrainingDay]
    @State private var confirming = false
    @State private var failed = false

    init(dates: [Date], available: [ExerciseType], week: [Int: PlannedTrainingDay], adopted: @escaping () -> Void) {
        self.dates = dates
        self.available = available
        self.adopted = adopted
        _week = State(initialValue: week)
    }
    var body: some View {
        List {
            ForEach(dates, id: \.self) { date in
                let weekday = TrainingPlanCalendar.local.component(.weekday, from: date)
                let day = week[weekday] ?? PlannedTrainingDay()
                NavigationLink {
                    TrainingDayEditor(date: date, initial: day, canSetScope: false, available: available) { updated, _ in
                        week[weekday] = updated
                        return true
                    }
                } label: { TrainingWeekRow(date: date, day: day) }
                .accessibilityIdentifier("plan-preview-weekday-\(weekday)").recordSectionStyle()
            }
        }
        .recordListStyle().navigationTitle(String(localized: "预览计划")).navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button {
                if plans.schedule.startsOn != nil { confirming = true } else { adopt() }
            } label: { Text("采用计划").frame(maxWidth: .infinity) }
            .buttonStyle(StudioPrimaryButton()).disabled(!week.values.contains(where: { !$0.isRest }))
            .padding(Studio.inset).background(Studio.background).accessibilityIdentifier("plan-adopt")
        }
        .confirmationDialog(String(localized: "替换今天起的训练安排？"), isPresented: $confirming, titleVisibility: .visible) {
            Button(String(localized: "采用计划")) { adopt() }
            Button(String(localized: "取消"), role: .cancel) {}
        }
        .alert(plans.error ?? String(localized: "训练计划保存失败，请重试"), isPresented: $failed) {
            Button(String(localized: "好"), role: .cancel) {}
        }
    }
    private func adopt() {
        if plans.adopt(week) { adopted() } else { failed = true }
    }
}
