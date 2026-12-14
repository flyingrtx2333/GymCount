import SwiftUI
import UIKit

// Shipping iOS visual contract. See docs/ios-design-system.md.
enum Studio {
    static let inset: CGFloat = 16
    static let spacing: CGFloat = 16
    static let wideInset: CGFloat = 28
    static let wideSidebarInset: CGFloat = 24
    static let wideTopInset: CGFloat = 8
    static let controlHeight: CGFloat = 44
    static let rowHeight: CGFloat = 68
    static let controlRadius: CGFloat = 8
    static let mediaRadius: CGFloat = 12
    static let hairline: CGFloat = 0.5
    enum Fonts {
        static let title = Font.title2.weight(.semibold)
        static let modalTitle = Font.title3.weight(.semibold)
        static let section = Font.subheadline.weight(.semibold)
        static let body = Font.subheadline
        static let control = Font.caption.weight(.medium)
        static let primaryAction = Font.subheadline.weight(.semibold)
        static let metric = Font.title2.weight(.medium)
        static let rowMetric = Font.title3.weight(.medium)
        static let caption = Font.caption
        static let axis = Font.caption2
    }
    static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { trait in
            let hex = trait.userInterfaceStyle == .dark ? dark : light
            return uiColor(hex)
        })
    }
    static func uiColor(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    private static func themed(_ role: RecordPalette.Role) -> Color {
        Color(uiColor: UIColor { traits in
            uiColor(traits[RecordPaletteTrait.self].colors(dark: traits.userInterfaceStyle == .dark).value(role))
        })
    }
    static let background = themed(.background)
    static let surface = themed(.surface)
    static let ink = themed(.ink)
    static let muted = themed(.muted)
    static let accent = themed(.accent)
    static let line = themed(.line)
    static let onAccent = themed(.onAccent)
    static let success = adaptive(0x19643B, 0x80DDA1)
    static let warning = adaptive(0x855000, 0xF5C16E)
    static let heartRate = adaptive(0xD9383A, 0xFF6B6B)
}

// All three root pages share the same title metrics and action alignment.
// Only constrained widths and accessibility text sizes add a second row.
struct RecordPageHeader<Actions: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let identifier: String
    private let actions: Actions

    init(title: String, identifier: String, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.identifier = identifier
        self.actions = actions()
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                stacked
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        heading.fixedSize()
                        Spacer(minLength: 8)
                        actions.fixedSize()
                    }
                    stacked
                }
            }
        }.frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Studio.inset).background(Studio.background)
            .font(Studio.Fonts.control).foregroundStyle(Studio.ink).buttonStyle(RecordPressStyle())
            .transaction { $0.animation = nil; $0.disablesAnimations = true }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
            actions.frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var heading: some View {
        Text(title).font(Studio.Fonts.title)
            .fixedSize(horizontal: false, vertical: true).frame(minHeight: Studio.controlHeight, alignment: .leading)
            .accessibilityAddTraits(.isHeader).accessibilityIdentifier(identifier)
    }
}

enum RecordAppearance: String, CaseIterable {
    case system, light, dark
    var title: String { switch self {
        case .system: String(localized: "跟随系统")
        case .light: String(localized: "浅色")
        case .dark: String(localized: "深色")
    } }
    var scheme: ColorScheme? { self == .system ? nil : self == .light ? .light : .dark }
}

// Stored in the app's selected defaults suite, independently of workout data.
struct RecordViewPreferences: Codable {
    var filter: RecordFilter
    var metric: String = ""
    var granularity: String = "automatic"
    var previousFilter: RecordFilter?

    static func decode(_ data: Data, fallback: Self) -> Self {
        guard var value = try? JSONDecoder().decode(Self.self, from: data),
              value.filter.start.timeIntervalSinceReferenceDate.isFinite,
              value.filter.end.timeIntervalSinceReferenceDate.isFinite,
              value.filter.start <= value.filter.end else { return fallback }
        if let previous = value.previousFilter,
           !previous.start.timeIntervalSinceReferenceDate.isFinite || !previous.end.timeIntervalSinceReferenceDate.isFinite || previous.start > previous.end {
            value.previousFilter = nil
        }
        return value
    }
    var data: Data { (try? JSONEncoder().encode(self)) ?? Data() }
}

extension ExerciseType {
    var recordName: String { switch self {
        case .benchPress: String(localized: "卧推")
        case .squat: String(localized: "深蹲")
        case .deadlift: String(localized: "硬拉")
        case .overheadPress: String(localized: "杠铃推举")
        case .frontRaise: String(localized: "哑铃前平举")
        case .bulgarianSplitSquat: String(localized: "哑铃保加利亚深蹲")
        case .barbellRow: String(localized: "杠铃划船")
        case .bicepCurl: String(localized: "哑铃弯举")
        case .dumbbellShoulderPress: String(localized: "哑铃推举")
        case .lateralRaise: String(localized: "哑铃侧平举")
        case .hammerCurl: String(localized: "哑铃锤式弯举")
        case .crunch, .russianTwist: displayName
    } }
}

extension View {
    func recordCanvasSpacing(sidebar: Bool = false, wide: Bool? = nil) -> some View {
        modifier(RecordCanvasSpacing(sidebar: sidebar, wide: wide))
    }
    func recordListStyle() -> some View {
        self.scrollContentBackground(.hidden).background(Studio.background).listSectionSpacing(Studio.spacing)
            .listRowSeparatorTint(Studio.line).tint(Studio.accent)
    }
    func recordSectionStyle() -> some View {
        self.listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: Studio.inset, bottom: 8, trailing: Studio.inset))
    }
}

private struct RecordCanvasSpacing: ViewModifier {
    @Environment(\.horizontalSizeClass) private var widthClass
    var sidebar: Bool
    var wide: Bool?
    func body(content: Content) -> some View {
        let expanded = wide ?? (widthClass == .regular)
        content
            .padding(.horizontal, expanded ? (sidebar ? Studio.wideSidebarInset : Studio.wideInset) - Studio.inset : 0)
            .padding(.top, expanded ? Studio.wideTopInset : 0)
            .background(Studio.background)
    }
}

struct RecordSectionTitle: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title).font(Studio.Fonts.section).foregroundStyle(Studio.ink)
            .textCase(nil).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

// A missing local measurement should not dominate a populated page.
struct RecordInlineState: View {
    let title: String
    let systemImage: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage).font(Studio.Fonts.body).accessibilityHidden(true)
            Text(title).font(Studio.Fonts.body).fixedSize(horizontal: false, vertical: true)
        }.foregroundStyle(Studio.muted)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .accessibilityElement(children: .combine)
    }
}

struct RecordMetric: View {
    let title: String
    let value: String
    var labelFont: Font = Studio.Fonts.caption
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(labelFont).foregroundStyle(Studio.muted)
            RecordNumberText(value: value).foregroundStyle(Studio.ink)
        }.frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
    }
}

// Keep localized values intact while giving numerals and units different emphasis.
struct RecordNumberText: View {
    let value: String
    var numberFont: Font = Studio.Fonts.metric
    var unitFont: Font = Studio.Fonts.caption

    private var attributed: AttributedString {
        var text = AttributedString(value)
        text.font = unitFont
        for index in text.characters.indices {
            let character = text.characters[index]
            if character.isNumber || ".,:٫٬".contains(character) {
                let next = text.characters.index(after: index)
                text[index..<next].font = numberFont
            }
        }
        return text
    }
    var body: some View { Text(attributed).monospacedDigit() }
}

struct RecordExerciseIcon: View {
    let exercise: ExerciseType
    var size: CGFloat = 24
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    private var dimension: CGFloat { max(26, size) * min(1.3, max(1, textScale)) }
    var body: some View {
        ExerciseMotionImage(exercise: exercise, dimension: dimension)
            .frame(width: dimension, height: dimension)
            .accessibilityHidden(true)
    }
}

struct RecordExerciseLabel: View {
    let exercise: ExerciseType
    var size: CGFloat = 24
    var body: some View {
        HStack(spacing: 8) {
            RecordExerciseIcon(exercise: exercise, size: size)
            Text(exercise.recordName).fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .combine)
    }
}

struct RecordFilterLabel: View {
    let title: String
    var exercise: ExerciseType? = nil
    var font: Font = Studio.Fonts.control
    var body: some View {
        HStack(spacing: 4) {
            if let exercise {
                RecordExerciseIcon(exercise: exercise, size: 20)
            }
            Text(title).font(font).fixedSize(horizontal: false, vertical: true)
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).foregroundStyle(Studio.muted)
        }.foregroundStyle(Studio.ink).frame(minWidth: Studio.controlHeight, minHeight: Studio.controlHeight).contentShape(Rectangle())
    }
}

extension RecordFilter {
    var exerciseSelectionTitle: String {
        let titles = [exercise?.recordName].compactMap { $0 } + (tags?.titles ?? [])
        return titles.isEmpty ? String(localized: "全部动作") : titles.joined(separator: " · ")
    }
}

struct RecordExerciseFilterButton: View {
    @Binding var filter: RecordFilter
    var expand = false
    var showRange = false
    @State private var presented = false

    private var title: String {
        let tags = filter.tags?.titles ?? []
        let titles = [filter.exercise?.recordName].compactMap { $0 } + tags
        guard !titles.isEmpty else { return String(localized: "筛选") }
        let summary = titles.prefix(2).joined(separator: " · ")
        return titles.count > 2 ? summary + " +\((titles.count - 2).formatted())" : summary
    }

    var body: some View {
        Button { presented = true } label: {
            Group {
                if showRange { RecordFilterLabel(title: filter.exerciseSelectionTitle, font: .subheadline.weight(.medium)) }
                else { Label(title, systemImage: "line.3.horizontal.decrease") }
            }
                .font(Studio.Fonts.control)
                .foregroundStyle(filter.hasExerciseSelection ? Studio.accent : Studio.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: Studio.controlHeight)
                .frame(maxWidth: expand ? .infinity : nil, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(RecordPressStyle())
        .accessibilityLabel(String(localized: "筛选") + (filter.hasExerciseSelection ? " · " + title : ""))
        .accessibilityValue(filter.exerciseSelectionTitle)
        .sheet(isPresented: $presented) {
            ExerciseSelectionSheet(filter: $filter)
        }
    }
}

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

struct RecordChoiceGrid<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var minimumWidth: CGFloat = 104
    @ViewBuilder var content: () -> Content

    var body: some View {
        let size: GridItem.Size = typeSize.isAccessibilitySize ? .flexible() : .adaptive(minimum: minimumWidth)
        LazyVGrid(columns: [GridItem(size, spacing: 6)],
                  alignment: .leading, spacing: 6, content: content)
    }
}

struct RecordChoiceButton: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let selected: Bool
    let exercise: ExerciseType?
    let purpose: ExerciseSelectionSheet.Purpose?
    let action: () -> Void

    init(_ title: String, selected: Bool, exercise: ExerciseType? = nil, purpose: ExerciseSelectionSheet.Purpose? = nil, action: @escaping () -> Void) {
        self.title = title
        self.selected = selected
        self.exercise = exercise
        self.purpose = purpose
        self.action = action
    }

    var body: some View {
        let selectable = exercise.map { purpose?.allows($0) ?? true } ?? true
        let manual = purpose == .training && exercise?.usesManualCounting == true
        let tint = selectable ? Studio.accent : Studio.muted
        Button(action: action) {
            HStack(spacing: 5) {
                if let exercise {
                    RecordExerciseIcon(exercise: exercise, size: 44)
                        .saturation(selectable ? 1 : 0)
                        .opacity(selectable ? 1 : 0.6)
                }
                VStack(spacing: 2) {
                    Text(title).fixedSize(horizontal: false, vertical: true)
                    if manual {
                        Text(String(localized: "手动计数")).font(.caption).foregroundStyle(Studio.muted)
                    }
                }
            }
            .font(Studio.Fonts.control)
            .foregroundStyle(selected ? tint : selectable ? Studio.ink : Studio.muted)
            .padding(.horizontal, typeSize.isAccessibilitySize ? 12 : 5)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: typeSize.isAccessibilitySize ? .leading : .center)
            .background(selected ? tint.opacity(0.13) : Studio.surface,
                        in: RoundedRectangle(cornerRadius: Studio.controlRadius))
            .overlay {
                RoundedRectangle(cornerRadius: Studio.controlRadius)
                    .strokeBorder(selected ? tint : Studio.line, lineWidth: selected ? 1 : Studio.hairline)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RecordPressStyle())
        .accessibilityLabel(title)
        .accessibilityHint(manual ? String(localized: "手动计数") : selectable ? "" : String(localized: "手表计数仍在校准"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct RecordDateFilterMenu: View {
    @Binding var filter: RecordFilter
    var expand = false
    let openCustom: () -> Void

    var body: some View {
        Menu {
            Picker(String(localized: "日期范围"), selection: $filter.period) {
                ForEach([RecordFilter.Period.week, .month, .quarter, .all], id: \.self) { period in
                    Text(period.title).tag(period)
                }
                if filter.period == .custom { Text(filter.rangeTitle).tag(RecordFilter.Period.custom) }
            }
            Button(String(localized: "自定义日期"), action: openCustom)
        } label: {
            RecordFilterLabel(title: filter.period.title, font: .subheadline.weight(.medium))
                .frame(maxWidth: expand ? .infinity : nil, alignment: .leading)
        }
    }
}

struct RecordSelectionSheet<Content: View, Actions: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @ViewBuilder var content: () -> Content
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        NavigationStack {
            ScrollView {
                content()
                    .frame(maxWidth: 440, alignment: .leading)
                    .padding(Studio.inset)
                    .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("record-selection-content")
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack(spacing: 12, content: actions)
                    .padding(.horizontal, Studio.inset)
                    .padding(.vertical, 8)
                    .frame(maxWidth: 440)
                    .frame(maxWidth: .infinity)
                    .background(Studio.background)
                    .overlay(alignment: .top) { Rectangle().fill(Studio.line).frame(height: Studio.hairline) }
            }
            .foregroundStyle(Studio.ink)
            .background(Studio.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消")) { dismiss() }
                }
            }
        }
        .tint(Studio.accent)
    }
}

struct RecordCompactDialog<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var symbol: String? = nil
    var identifier: String
    var closeIdentifier = "record-dialog-close"
    var busy = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.48)
                .ignoresSafeArea()
                .onTapGesture { if !busy { dismiss() } }
                .accessibilityHidden(true)
            ViewThatFits(in: .vertical) {
                panel.fixedSize(horizontal: false, vertical: true)
                ScrollView { panel.frame(maxWidth: .infinity) }
            }
            .padding(Studio.inset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .presentationBackground(.clear)
        .interactiveDismissDisabled(busy)
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(Studio.Fonts.modalTitle)
                        .foregroundStyle(Studio.accent)
                        .accessibilityHidden(true)
                }
                Text(title).font(Studio.Fonts.modalTitle)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(Studio.Fonts.control)
                        .foregroundStyle(Studio.muted)
                        .frame(width: Studio.controlHeight, height: Studio.controlHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RecordPressStyle())
                .disabled(busy)
                .accessibilityLabel(String(localized: "关闭"))
                .accessibilityIdentifier(closeIdentifier)
                .keyboardShortcut(.cancelAction)
            }
            content()
        }
        .foregroundStyle(Studio.ink)
        .tint(Studio.accent)
        .padding(Studio.inset)
        .frame(maxWidth: 344)
        .background(Studio.surface, in: RoundedRectangle(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(Studio.line, lineWidth: Studio.hairline) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
        .accessibilityAction(.escape) { if !busy { dismiss() } }
    }
}

struct StudioPrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(Studio.Fonts.primaryAction).foregroundStyle(Studio.onAccent)
            .padding(.horizontal, Studio.inset).frame(minHeight: Studio.controlHeight)
            .background(Studio.accent, in: RoundedRectangle(cornerRadius: Studio.controlRadius))
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.76 : 1)
            .scaleEffect(reduceMotion || !configuration.isPressed ? 1 : 0.99)
            .animation(RecordMotion.press(reduced: reduceMotion), value: configuration.isPressed)
    }
}
struct StudioSecondaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(Studio.Fonts.primaryAction).foregroundStyle(Studio.accent)
            .padding(.horizontal, Studio.inset).frame(minHeight: Studio.controlHeight)
            .background(Studio.surface, in: RoundedRectangle(cornerRadius: Studio.controlRadius))
            .overlay(RoundedRectangle(cornerRadius: Studio.controlRadius).stroke(Studio.line, lineWidth: Studio.hairline))
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.76 : 1)
            .scaleEffect(reduceMotion || !configuration.isPressed ? 1 : 0.99)
            .animation(RecordMotion.press(reduced: reduceMotion), value: configuration.isPressed)
    }
}

func recordDate(_ date: Date) -> String {
    date.formatted(Calendar.current.component(.year, from: date) == Calendar.current.component(.year, from: Date())
        ? .dateTime.month().day().weekday() : .dateTime.year().month().day())
}

func recordChartDateFormat(first: Date?, last: Date?) -> Date.FormatStyle {
    guard let first, let last else { return .dateTime.month(.twoDigits).day(.twoDigits) }
    let calendar = Calendar.current
    let firstYear = calendar.component(.year, from: first)
    let showYear = firstYear != calendar.component(.year, from: last) || firstYear != calendar.component(.year, from: Date())
    guard showYear else { return .dateTime.month(.twoDigits).day(.twoDigits) }
    if last.timeIntervalSince(first) > 180 * 86400 { return .dateTime.year(.twoDigits).month(.twoDigits) }
    return .dateTime.year(.twoDigits).month(.twoDigits).day(.twoDigits)
}

// M2: one interruptible, non-bouncy motion policy for the records workspace.
enum RecordMotion {
    static func animation(reduced: Bool) -> Animation? { reduced ? nil : .spring(duration: 0.32, bounce: 0) }
    static func row(reduced: Bool) -> AnyTransition { reduced ? .identity : .move(edge: .top).combined(with: .opacity) }
    static func press(reduced: Bool) -> Animation? { reduced ? nil : .easeOut(duration: 0.16) }
}

struct RecordPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Studio.accent)
            .font(Studio.Fonts.control)
            .frame(minWidth: Studio.controlHeight, minHeight: Studio.controlHeight)
            .contentShape(Rectangle())
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.76 : 1)
            .scaleEffect(reduced || !configuration.isPressed ? 1 : 0.99)
            .animation(RecordMotion.press(reduced: reduced), value: configuration.isPressed)
    }
}

struct StudioRowPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.76 : 1)
            .scaleEffect(reduced || !configuration.isPressed ? 1 : 0.99)
            .animation(RecordMotion.press(reduced: reduced), value: configuration.isPressed)
    }
}

struct StudioProgressBar: View {
    let value: Double
    let total: Double
    let tint: Color
    var height: CGFloat = 6

    private var ratio: CGFloat {
        guard total > 0 else { return 0 }
        return min(1, max(0, CGFloat(value / total)))
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Studio.line.opacity(0.6))
                Capsule().fill(tint).frame(width: geometry.size.width * ratio)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

struct RecordFocusOutline: ViewModifier {
    let focused: Bool
    let space: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduced
    func body(content: Content) -> some View {
        content.overlay {
            if focused {
                RoundedRectangle(cornerRadius: Studio.controlRadius).stroke(Studio.accent, lineWidth: 1)
                    .matchedGeometryEffect(id: "entry-focus", in: space, isSource: true)
                    .allowsHitTesting(false)
            }
        }.animation(RecordMotion.animation(reduced: reduced), value: focused)
    }
}
