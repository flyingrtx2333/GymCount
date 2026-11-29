import SwiftUI

struct RecordEditorView: View {
    @EnvironmentObject private var store: PhoneWorkoutStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let initial: RecordEditorDraft
    let onSave: () -> Void
    @State private var draft: RecordEditorDraft
    @State private var showOptionalFields: Bool
    @State private var confirmingExit = false
    @State private var exitAfterDraftFailure = false
    @State private var error: String?
    @State private var saving = false
    @State private var attempted = false
    @State private var saveAttempt = 0
    @State private var finishing = false
    @State private var choosingSet: RecordSetDraft?
    @FocusState private var focus: String?
    @Namespace private var fieldSpace
    @ScaledMetric(relativeTo: .subheadline) private var weightWidth: CGFloat = 66
    @ScaledMetric(relativeTo: .subheadline) private var repsWidth: CGFloat = 50
    private var expandedRows: Bool { typeSize >= .xxLarge }
    init(initial: RecordEditorDraft, onSave: @escaping () -> Void) {
        self.initial = initial
        self.onSave = onSave
        _draft = State(initialValue: initial)
        _showOptionalFields = State(initialValue: !initial.duration.isEmpty || !initial.note.isEmpty)
    }
    private var record: PhoneTrainingSession? { store.history.first { $0.id == draft.recordID } }
    private var summary: Bool { record?.isSummary == true }
    private var editsDuration: Bool { !summary && (record == nil || record?.manualEntry == true) }
    private var changed: Bool { draft != initial }
    private var duration: Double? { Double(draft.duration.replacingOccurrences(of: ",", with: ".")).map { $0 * 60 } }
    private var validDuration: Bool { draft.duration.isEmpty || (duration.map { $0.isFinite && (0...86400).contains($0) } ?? false) }
    private var validSummary: Bool {
        validReps(draft.summaryReps, range: 0...1_000_000) && validWeight(draft.summaryWeight)
    }
    private var firstInvalidField: String? {
        if summary {
            if !validReps(draft.summaryReps, range: 0...1_000_000) { return "summary-reps" }
            if !validWeight(draft.summaryWeight) { return "summary-weight" }
        } else {
            if draft.sets.isEmpty { return "training-sets" }
            for set in draft.sets {
                if !validWeight(set.weight) { return set.id.uuidString + ":weight" }
                if !validReps(set.reps, range: 1...999) { return set.id.uuidString + ":reps" }
            }
            if editsDuration && !validDuration { return "duration" }
        }
        return draft.note.count > 2000 ? "note" : nil
    }
    private func validWeight(_ text: String) -> Bool {
        guard let value = Double(text.replacingOccurrences(of: ",", with: ".")) else { return false }
        return value.isFinite && (0...500).contains(value)
    }
    private func validReps(_ text: String, range: ClosedRange<Int>) -> Bool {
        Int(text).map(range.contains) ?? false
    }
    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: Studio.spacing) {
                        if let error { validation(error).accessibilityIdentifier("entry-save-error") }
                        if draft.recordID != nil && record == nil {
                            validation(String(localized: "记录不存在"))
                        } else if summary {
                            RecordExerciseLabel(exercise: record!.exercise, size: 28).font(Studio.Fonts.section)
                            VStack(spacing: 0) {
                                labeledField(String(localized: "总次数"), text: $draft.summaryReps, key: "summary-reps", decimal: false)
                                    .padding(.vertical, 6)
                                Divider().overlay(Studio.line)
                                labeledField(String(localized: "最大重量（公斤）"), text: $draft.summaryWeight, key: "summary-weight", decimal: true)
                                    .padding(.vertical, 6)
                                if !validSummary { validation(String(localized: "请输入有效次数和重量")) }
                            }
                        } else {
                            if typeSize.isAccessibilitySize {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(String(localized: "日期")).font(Studio.Fonts.body)
                                        .fixedSize(horizontal: false, vertical: true)
                                    DatePicker(String(localized: "日期"), selection: $draft.date, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                                        .datePickerStyle(.compact).labelsHidden()
                                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                                        .frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: .leading)
                                }
                            } else {
                                DatePicker(String(localized: "日期"), selection: $draft.date, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                                    .datePickerStyle(.compact).font(Studio.Fonts.body)
                                    .frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: .leading)
                            }
                            VStack(alignment: .leading, spacing: 12) {
                                Text(String(localized: "训练组")).font(Studio.Fonts.section)
                                VStack(spacing: 0) {
                                    if !expandedRows { setColumnLabels }
                                    ForEach($draft.sets) { $set in
                                        setRow($set).id(set.id.uuidString)
                                            .transition(RecordMotion.row(reduced: reduceMotion))
                                            .overlay(alignment: .bottom) { Rectangle().fill(Studio.line).frame(height: Studio.hairline) }
                                    }
                                    if attempted && draft.sets.isEmpty { validation(String(localized: "请输入有效次数和重量")) }
                                    setActions.frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }.id("training-sets")
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            Button {
                                if showOptionalFields && (focus == "duration" || focus == "note") { focus = nil }
                                withAnimation(RecordMotion.animation(reduced: reduceMotion)) { showOptionalFields.toggle() }
                            } label: {
                                HStack {
                                    Text(String(localized: "更多")).font(Studio.Fonts.section)
                                    Spacer(minLength: 0)
                                    Image(systemName: showOptionalFields ? "chevron.up" : "chevron.down")
                                        .font(Studio.Fonts.control).foregroundStyle(Studio.muted)
                                        .accessibilityHidden(true)
                                }
                                .frame(minHeight: Studio.controlHeight)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(RecordPressStyle())
                            .accessibilityIdentifier("record-optional-fields")
                            if showOptionalFields {
                                VStack(alignment: .leading, spacing: 10) { optionalFields }
                            }
                        }
                    }.padding(.horizontal, Studio.inset).padding(.vertical, 12)
                        .frame(maxWidth: 720, alignment: .leading).frame(maxWidth: .infinity).id("entry-top")
                }.scrollDismissesKeyboard(.interactively).background(Studio.background)
                    .accessibilityIdentifier("record-editor-scroll")
                    .background {
                        GeometryReader { geometry in
                            Color.clear.onChange(of: geometry.size) { _, _ in
                                guard let focus else { return }
                                withAnimation(RecordMotion.animation(reduced: reduceMotion)) { proxy.scrollTo(focus, anchor: .center) }
                            }
                        }
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) { commandBar }
                    .navigationTitle(draft.recordID == nil ? String(localized: "补记训练") : String(localized: "编辑记录"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbarBackground(Studio.background, for: .navigationBar)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(String(localized: "取消")) {
                                focus = nil
                                if changed || store.editorDrafts.contains(where: { $0.id == draft.id }) { confirmingExit = true }
                                else { dismiss() }
                            }
                        }
                    }
                    .sheet(item: $choosingSet) { set in
                        NavigationStack {
                            List(exerciseOptions(for: set.exercise), id: \.self) { choice in
                                Button {
                                    if let index = draft.sets.firstIndex(where: { $0.id == set.id }) {
                                        draft.sets[index].exercise = choice
                                    }
                                    choosingSet = nil
                                } label: {
                                    HStack {
                                        RecordExerciseLabel(exercise: choice)
                                        Spacer()
                                        if choice == set.exercise { Image(systemName: "checkmark") }
                                    }.frame(minHeight: Studio.controlHeight)
                                }.accessibilityLabel(choice.recordName)
                            }
                            .navigationTitle(String(localized: "选择动作")).navigationBarTitleDisplayMode(.inline)
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button(String(localized: "取消")) { choosingSet = nil }
                                }
                            }
                        }.tint(Studio.accent)
                    }
                    .confirmationDialog(String(localized: "保留这次编辑？"), isPresented: $confirmingExit, titleVisibility: .visible) {
                        Button(String(localized: "保留草稿")) {
                            if store.saveDraft(draft) { finishing = true; dismiss() } else { error = store.storageError }
                        }
                        Button(String(localized: "放弃修改"), role: .destructive) {
                            if store.discardEditorDraft(draft.id) { finishing = true; dismiss() }
                            else { error = store.storageError; exitAfterDraftFailure = true }
                        }
                        Button(String(localized: "继续编辑"), role: .cancel) {}
                    }
                    .onChange(of: focus) { _, value in
                        guard let value else { return }
                        withAnimation(RecordMotion.animation(reduced: reduceMotion)) { proxy.scrollTo(value, anchor: .center) }
                    }
                    .onChange(of: error) { _, value in
                        guard value != nil else { return }
                        withAnimation(RecordMotion.animation(reduced: reduceMotion)) { proxy.scrollTo("entry-top", anchor: .top) }
                    }
                    .task(id: saveAttempt) {
                        guard saveAttempt > 0 else { return }
                        await Task.yield()
                        guard !Task.isCancelled else { return }
                        let target = error == nil ? firstInvalidField : "entry-top"
                        guard let target else { return }
                        withAnimation(RecordMotion.animation(reduced: reduceMotion)) {
                            proxy.scrollTo(target, anchor: target == "entry-top" ? .top : .center)
                        }
                    }
            }
        }.tint(Studio.accent).foregroundStyle(Studio.ink)
            .animation(RecordMotion.animation(reduced: reduceMotion), value: draft.sets.count)
            .animation(RecordMotion.animation(reduced: reduceMotion), value: attempted)
            .interactiveDismissDisabled(changed || store.editorDrafts.contains { $0.id == draft.id })
            .alert(String(localized: "草稿未能删除"), isPresented: $exitAfterDraftFailure) {
                Button(String(localized: "退出并保留已有草稿")) { finishing = true; dismiss() }
                Button(String(localized: "继续编辑"), role: .cancel) {}
            }
            .task(id: draft) {
                guard changed, !finishing else { return }
                do { try await Task.sleep(for: .milliseconds(500)); try Task.checkCancellation() }
                catch { return }
                guard !finishing else { return }
                if !store.saveDraft(draft) { error = store.storageError }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active, changed, !finishing { if !store.saveDraft(draft) { error = store.storageError } }
            }
    }
    private var commandBar: some View {
        VStack(spacing: 0) {
            // Keep keyboard actions in our measured safe-area layout. The system
            // .keyboard ToolbarItemGroup produced a negative frame during focus.
            if focus != nil {
                HStack {
                    Button(String(localized: "下一项")) { nextField() }.frame(minHeight: Studio.controlHeight)
                    Spacer(minLength: 8)
                    Button(String(localized: "完成")) { focus = nil }.frame(minHeight: Studio.controlHeight)
                }.padding(.horizontal, Studio.inset)
                    .overlay(alignment: .bottom) { Rectangle().fill(Studio.line).frame(height: Studio.hairline) }
            }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button(action: save) {
                    Group { if saving { ProgressView().tint(Studio.onAccent) } else { Text(String(localized: "保存")) } }
                        .frame(minWidth: Studio.controlHeight)
                }.buttonStyle(StudioPrimaryButton())
                    .disabled(saving || (draft.recordID != nil && record == nil)).accessibilityIdentifier("save-record")
            }.padding(.horizontal, Studio.inset).padding(.vertical, 9)
        }.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .buttonStyle(RecordPressStyle()).background(Studio.background)
            .overlay(alignment: .top) { Rectangle().fill(Studio.line).frame(height: Studio.hairline) }
    }

    private var setActions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { setActionButtons }
            VStack(alignment: .leading, spacing: 0) { setActionButtons }
        }
        .buttonStyle(RecordPressStyle())
        .font(Studio.Fonts.control)
    }

    @ViewBuilder private var setActionButtons: some View {
        if draft.recordID == nil || record != nil {
            Button { appendSet() } label: {
                Label(String(localized: "添加一组"), systemImage: "plus")
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: Studio.controlHeight)
                    .contentShape(Rectangle())
            }.disabled(draft.sets.count >= 500)
                .accessibilityIdentifier("add-record-set")
            if draft.recordID == nil {
                Button { reuseLast() } label: {
                    Label(String(localized: "参考上次"), systemImage: "doc")
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: Studio.controlHeight)
                        .contentShape(Rectangle())
                }.disabled(store.lastSets(for: draft.sets.last?.exercise ?? store.lastExercise.preferredForNewWorkout).isEmpty)
            }
        }
    }

    @ViewBuilder private var optionalFields: some View {
        if editsDuration {
            labeledField(String(localized: "时长（分钟，可选）"), text: $draft.duration, key: "duration", decimal: true)
                .font(Studio.Fonts.body)
            if !validDuration { validation(String(localized: "时长应在 0–1440 分钟之间")) }
            Divider().overlay(Studio.line)
        }
        Text(String(localized: "备注（可选）")).font(Studio.Fonts.body).foregroundStyle(Studio.muted)
        TextField("", text: $draft.note, axis: .vertical)
            .lineLimit(1...5).focused($focus, equals: "note").id("note")
            .padding(.vertical, 8).frame(minHeight: Studio.controlHeight)
            .modifier(RecordFocusOutline(focused: focus == "note", space: fieldSpace))
            .accessibilityLabel(String(localized: "备注"))
            .accessibilityIdentifier("record-note-field")
            .overlay(alignment: .bottom) { Rectangle().fill(Studio.line).frame(height: Studio.hairline) }
        if draft.note.count > 2000 { validation(String(localized: "备注最多 2000 字")) }
    }
    private var setColumnLabels: some View {
        HStack(spacing: 6) {
            Color.clear.frame(width: 18, height: 1)
            Text(String(localized: "动作")).frame(maxWidth: .infinity, alignment: .leading)
            Text(String(localized: "公斤")).frame(width: weightWidth)
            Text(String(localized: "次数")).frame(width: repsWidth)
            Color.clear.frame(width: Studio.controlHeight, height: 1)
        }.font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
            .accessibilityHidden(true)
            .padding(.bottom, 8)
    }
    private func setRow(_ set: Binding<RecordSetDraft>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if expandedRows {
                HStack(spacing: 8) {
                    setNumber(set.wrappedValue)
                    exercisePicker(set)
                    removeButton(set.wrappedValue)
                }
                (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))) {
                    entry(String(localized: "公斤"), text: set.weight, key: set.wrappedValue.id.uuidString + ":weight", decimal: true, label: String(localized: "重量（公斤）"))
                    entry(String(localized: "次数"), text: set.reps, key: set.wrappedValue.id.uuidString + ":reps", decimal: false, label: String(localized: "次数"))
                }
            } else {
                HStack(spacing: 6) {
                    setNumber(set.wrappedValue)
                    exercisePicker(set)
                    compactEntry(set.weight, key: set.wrappedValue.id.uuidString + ":weight", decimal: true, label: String(localized: "重量（公斤）"))
                        .frame(width: weightWidth)
                    compactEntry(set.reps, key: set.wrappedValue.id.uuidString + ":reps", decimal: false, label: String(localized: "次数"))
                        .frame(width: repsWidth)
                    removeButton(set.wrappedValue)
                }
            }
            if attempted && set.wrappedValue.parsed == nil { validation(String(localized: "重量 0–500 公斤，次数 1–999")) }
        }.frame(minHeight: 64).padding(.vertical, expandedRows ? 8 : 0)
    }
    private func setNumber(_ set: RecordSetDraft) -> some View {
        Text("\((draft.sets.firstIndex { $0.id == set.id } ?? 0) + 1)")
            .font(Studio.Fonts.caption.monospacedDigit()).foregroundStyle(Studio.muted).fixedSize(horizontal: true, vertical: false).frame(minWidth: 18)
    }
    private func exerciseOptions(for selected: ExerciseType) -> [ExerciseType] {
        selected == .overheadPress ? [.overheadPress] + ExerciseType.trainingOptions : ExerciseType.trainingOptions
    }

    private func exercisePicker(_ set: Binding<RecordSetDraft>) -> some View {
        let selected = set.wrappedValue.exercise
        let tint = selected.hasCalibratedCounting ? Studio.accent : Studio.muted
        let label = HStack(spacing: 4) {
            RecordExerciseIcon(exercise: selected, size: 22, color: tint)
            Text(selected.recordName).font(Studio.Fonts.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).foregroundStyle(Studio.muted)
        }.frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: .leading).contentShape(Rectangle())
        return Group {
            if typeSize.isAccessibilitySize {
                Button {
                    focus = nil
                    choosingSet = set.wrappedValue
                } label: { label }
            } else {
                Menu {
                    Picker(String(localized: "动作"), selection: set.exercise) {
                        ForEach(exerciseOptions(for: selected), id: \.self) {
                            Label($0.recordName, image: $0.icon).tag($0)
                        }
                    }
                } label: { label }
            }
        }.buttonStyle(RecordPressStyle()).fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(selected.hasCalibratedCounting ? Studio.ink : Studio.muted)
            .accessibilityLabel(String(localized: "动作")).accessibilityValue(set.wrappedValue.exercise.recordName)
            .accessibilityIdentifier("record-set-exercise-\(draft.sets.firstIndex { $0.id == set.wrappedValue.id } ?? 0)")
    }
    private func removeButton(_ set: RecordSetDraft) -> some View {
        Button(role: .destructive) {
            if let key = focus, key.hasPrefix(set.id.uuidString) { focus = nil }
            withAnimation(RecordMotion.animation(reduced: reduceMotion)) { draft.sets.removeAll { $0.id == set.id } }
        } label: {
            Image(systemName: "minus.circle").font(.system(size: 18)).foregroundStyle(Studio.muted)
                .frame(width: Studio.controlHeight, height: Studio.controlHeight).contentShape(Rectangle())
        }.buttonStyle(.borderless).disabled(draft.sets.count <= 1)
            .opacity(draft.sets.count <= 1 ? 0.3 : 1).accessibilityLabel(String(localized: "移除此组"))
    }
    private func compactEntry(_ text: Binding<String>, key: String, decimal: Bool, label: String) -> some View {
        TextField("—", text: text).keyboardType(decimal ? .decimalPad : .numberPad)
            .focused($focus, equals: key).accessibilityLabel(label)
            .accessibilityIdentifier(fieldIdentifier(key))
            .font(Studio.Fonts.body.weight(.medium)).monospacedDigit().multilineTextAlignment(.center)
            .frame(minHeight: Studio.controlHeight).background(Studio.surface, in: RoundedRectangle(cornerRadius: Studio.controlRadius))
            .modifier(RecordFocusOutline(focused: focus == key, space: fieldSpace))
            .id(key)
    }
    private func entry(_ title: String, text: Binding<String>, key: String, decimal: Bool, label: String) -> some View {
        HStack(spacing: 8) {
            TextField("—", text: text).keyboardType(decimal ? .decimalPad : .numberPad)
                .focused($focus, equals: key).accessibilityLabel(label).monospacedDigit()
                .accessibilityIdentifier(fieldIdentifier(key))
            Text(title).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
        }.padding(.horizontal, 12).frame(minHeight: Studio.controlHeight).background(Studio.surface, in: RoundedRectangle(cornerRadius: Studio.controlRadius))
            .modifier(RecordFocusOutline(focused: focus == key, space: fieldSpace))
            .id(key)
    }
    private func labeledField(_ title: String, text: Binding<String>, key: String, decimal: Bool) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Text(title).fixedSize(horizontal: false, vertical: true).layoutPriority(1)
            TextField("—", text: text).multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                .keyboardType(decimal ? .decimalPad : .numberPad).focused($focus, equals: key).accessibilityLabel(title)
                .accessibilityIdentifier("record-\(key)-field")
                .frame(minHeight: Studio.controlHeight).modifier(RecordFocusOutline(focused: focus == key, space: fieldSpace))
        }.id(key)
    }
    private func validation(_ text: String) -> some View { Text(text).font(Studio.Fonts.caption).foregroundStyle(.red).accessibilityIdentifier("entry-error") }
    private func fieldIdentifier(_ key: String) -> String {
        guard let index = draft.sets.firstIndex(where: { key.hasPrefix($0.id.uuidString + ":") }) else { return "record-\(key)-field" }
        return "record-set-\(index + 1)-\(key.hasSuffix(":weight") ? "weight" : "reps")-field"
    }
    private func appendSet() {
        let last = draft.sets.last
        let next = RecordSetDraft(exercise: last?.exercise ?? store.lastExercise.preferredForNewWorkout, weight: last?.weight ?? "")
        withAnimation(RecordMotion.animation(reduced: reduceMotion)) { draft.sets.append(next) }; focus = next.id.uuidString + ":reps"
    }
    private func reuseLast() {
        let exercise = draft.sets.last?.exercise ?? store.lastExercise.preferredForNewWorkout
        let prior = store.lastSets(for: exercise)
        guard !prior.isEmpty else { return }
        // Only use the template when no repetitions have been entered.
        if draft.sets.contains(where: { !$0.reps.isEmpty }) {
            error = String(localized: "请先清空次数，再参考上次")
            return
        }
        draft.sets = prior.map { RecordSetDraft(exercise: $0.exercise, weight: $0.weight.formatted(.number.grouping(.never))) }
        focus = draft.sets.first.map { $0.id.uuidString + ":reps" }
    }
    private func nextField() {
        let keys = summary ? ["summary-reps", "summary-weight", "note"] : draft.sets.flatMap { [$0.id.uuidString + ":weight", $0.id.uuidString + ":reps"] } + (editsDuration ? ["duration"] : []) + ["note"]
        let visibleKeys = showOptionalFields ? keys : keys.filter { $0 != "duration" && $0 != "note" }
        if let current = focus, let index = visibleKeys.firstIndex(of: current), index + 1 < visibleKeys.count { focus = visibleKeys[index + 1] }
        else { focus = visibleKeys.first }
    }
    private func save() {
        attempted = true; error = nil
        if let invalid = firstInvalidField {
            if invalid == "duration" || invalid == "note" { showOptionalFields = true }
            focus = invalid == "training-sets" ? nil : invalid
            saveAttempt += 1
            return
        }
        saving = true; focus = nil
        let sets = draft.sets.compactMap(\.parsed)
        let savedDuration = editsDuration ? duration : nil
        let saved: Bool
        if let id = draft.recordID {
            saved = store.updateRecord(id: id, date: draft.date, sets: sets, duration: savedDuration,
                summaryReps: Int(draft.summaryReps), summaryWeight: Double(draft.summaryWeight.replacingOccurrences(of: ",", with: ".")), note: draft.note, draftID: draft.id)
        } else { saved = store.addRecord(date: draft.date, sets: sets, duration: savedDuration, note: draft.note, draftID: draft.id) }
        saving = false
        if saved { finishing = true; onSave(); dismiss() }
        else { error = store.storageError ?? String(localized: "保存失败，请检查输入后重试。"); saveAttempt += 1 }
    }
}
