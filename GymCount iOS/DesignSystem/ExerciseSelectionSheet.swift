import SwiftUI

struct ExerciseSelectionSheet: View {
    enum Purpose {
        case records, training, capture, manual

        func allows(_ exercise: ExerciseType) -> Bool {
            self != .training || exercise.canStartWorkout
        }

        var applyIdentifier: String {
            switch self {
            case .records: "exercise-filter-apply"
            case .training: "live-training-exercise-apply"
            case .capture: "capture-exercise-apply"
            case .manual: "record-set-exercise-apply"
            }
        }
    }

    let purpose: Purpose
    @State var selected: ExerciseType?
    @State var tags = ExerciseTagFilter()
    let apply: (ExerciseType?, ExerciseTagFilter) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showTags = false
    @State private var search = ""
    @FocusState private var searching: Bool

    private var catalog: [ExerciseType] {
        if purpose == .records { return ExerciseType.allCases }
        if purpose == .training { return ExerciseType.liveOptions }
        if purpose == .manual && selected == .overheadPress { return [.overheadPress] + ExerciseType.trainingOptions }
        return ExerciseType.trainingOptions
    }

    var body: some View {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let matchesName: (String) -> Bool = { term.isEmpty || $0.localizedStandardContains(term) }
        let matches = catalog.filter { tags.matches($0) && matchesName($0.recordName) }
        let nonTraining = String(localized: "非训练动作")
        let showNonTraining = purpose == .capture && tags.isEmpty && matchesName(nonTraining)
        let canApply = selected.map { matches.contains($0) && purpose.allows($0) }
            ?? (purpose == .records ? term.isEmpty : showNonTraining)

        RecordSelectionSheet(title: purpose == .records ? String(localized: "筛选") : String(localized: "选择动作")) {
            VStack(alignment: .leading, spacing: 8) {
                searchField
                tagDisclosure
                if showTags { tagChoices }
                Divider()
                RecordSectionTitle(String(localized: "动作"))
                if matches.isEmpty && !showNonTraining {
                    RecordInlineState(title: String(localized: "没有匹配的动作"), systemImage: "magnifyingglass")
                } else {
                    RecordChoiceGrid(minimumWidth: 144) {
                        if purpose == .records && term.isEmpty {
                            RecordChoiceButton(String(localized: "全部动作"), selected: selected == nil) {
                                select(nil)
                            }
                        }
                        ForEach(matches, id: \.self) { exercise in
                            RecordChoiceButton(exercise.recordName, selected: selected == exercise, exercise: exercise, purpose: purpose) {
                                select(exercise)
                            }
                            .disabled(!purpose.allows(exercise))
                        }
                        if showNonTraining {
                            RecordChoiceButton(nonTraining, selected: selected == nil) { select(nil) }
                        }
                    }
                }
            }
        } actions: {
            Button(String(localized: "清除筛选")) {
                search = ""
                tags = ExerciseTagFilter()
                if purpose == .records { selected = nil }
                searching = false
            }
            .buttonStyle(StudioSecondaryButton())
            .disabled(search.isEmpty && tags.isEmpty && (purpose != .records || selected == nil))
            .accessibilityIdentifier("exercise-filter-clear")
            Spacer(minLength: 0)
            if purpose != .manual {
                Button(String(localized: "应用")) {
                    apply(selected, tags)
                    dismiss()
                }
                .buttonStyle(StudioPrimaryButton())
                .disabled(!canApply)
                .accessibilityIdentifier(purpose.applyIdentifier)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.fraction(0.80), .large])
        .presentationDragIndicator(.visible)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Studio.muted).accessibilityHidden(true)
            TextField(String(localized: "搜索动作"), text: $search)
                .font(Studio.Fonts.body)
                .frame(minHeight: Studio.controlHeight)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .focused($searching)
                .onSubmit { searching = false }
                .accessibilityIdentifier("exercise-search")
            if !search.isEmpty {
                Button { search = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Studio.muted)
                        .frame(minWidth: Studio.controlHeight, minHeight: Studio.controlHeight)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "清除搜索"))
            }
        }
        .padding(.leading, 12)
        .frame(minHeight: Studio.controlHeight)
        .background(Studio.surface, in: RoundedRectangle(cornerRadius: Studio.controlRadius))
    }

    private var tagDisclosure: some View {
        Button {
            searching = false
            showTags.toggle()
        } label: {
            HStack {
                Label(String(localized: "按标签筛选"), systemImage: "line.3.horizontal.decrease")
                    .font(Studio.Fonts.control)
                Spacer(minLength: 6)
                Text(tags.titles.joined(separator: " · ")).font(Studio.Fonts.caption)
                    .foregroundStyle(Studio.muted)
                Image(systemName: showTags ? "chevron.up" : "chevron.down")
                    .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
            }.frame(minHeight: Studio.controlHeight).contentShape(Rectangle())
        }
        .buttonStyle(RecordPressStyle())
        .accessibilityIdentifier("exercise-filter-tags")
    }

    private var tagChoices: some View {
        let equipmentInCatalog = Set(catalog.map(\.equipment))
        return VStack(alignment: .leading, spacing: 12) {
            group(String(localized: "肌群")) {
                let available = Set(catalog.flatMap(\.muscles))
                ForEach(ExerciseMuscle.allCases.filter(available.contains), id: \.self) { muscle in
                    RecordChoiceButton(muscle.title, selected: tags.muscles.contains(muscle)) {
                        var next = tags
                        if !next.muscles.insert(muscle).inserted { next.muscles.remove(muscle) }
                        updateTags(next)
                    }
                }
            }
            group(String(localized: "器械")) {
                RecordChoiceButton(String(localized: "全部器械"), selected: tags.equipment == nil) {
                    selectEquipment(nil)
                }
                ForEach(ExerciseEquipment.allCases.filter(equipmentInCatalog.contains), id: \.self) { equipment in
                    RecordChoiceButton(equipment.title, selected: tags.equipment == equipment) { selectEquipment(equipment) }
                }
            }
        }
    }

    private func select(_ exercise: ExerciseType?) {
        selected = exercise
        searching = false
        if purpose == .manual, exercise != nil {
            apply(exercise, tags)
            dismiss()
        }
    }

    private func selectEquipment(_ value: ExerciseEquipment?) {
        var next = tags
        next.equipment = value
        updateTags(next)
    }

    private func updateTags(_ next: ExerciseTagFilter) {
        tags = next
        if purpose == .records, let selected, !next.matches(selected) { self.selected = nil }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: @escaping () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            RecordSectionTitle(title)
            RecordChoiceGrid(content: content)
        }
    }
}

extension ExerciseSelectionSheet {
    init(filter: Binding<RecordFilter>) {
        let current = filter.wrappedValue
        self.init(purpose: .records, selected: current.exercise, tags: current.tags ?? ExerciseTagFilter()) { exercise, tags in
            var next = filter.wrappedValue
            next.exercise = exercise
            next.updateTags(tags)
            filter.wrappedValue = next
        }
    }
}

struct ExerciseSelectionButton: View {
    let selected: ExerciseType?
    var includesNonTraining = false
    let apply: (ExerciseType?) -> Void
    @State private var presented = false
    @State private var appliedTags = ExerciseTagFilter()

    var body: some View {
        let title = selected?.recordName ?? String(localized: "非训练动作")
        Button { presented = true } label: {
            RecordFilterLabel(title: title, exercise: selected)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(RecordPressStyle())
        .accessibilityLabel(String(localized: "选择动作"))
        .accessibilityValue(title)
        .sheet(isPresented: $presented) {
            ExerciseSelectionSheet(purpose: includesNonTraining ? .capture : .training, selected: selected, tags: appliedTags) { exercise, tags in
                appliedTags = tags
                apply(exercise)
            }
        }
    }
}
