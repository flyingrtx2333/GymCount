import SwiftUI

private struct JournalRecordAction: EnvironmentKey {
    static let defaultValue: (UUID) -> Void = { _ in }
}

extension EnvironmentValues {
    var openJournalRecord: (UUID) -> Void {
        get { self[JournalRecordAction.self] }
        set { self[JournalRecordAction.self] = newValue }
    }
}

/// One quiet row below the greeting, shared with the post-workout recap.
struct CompanionJourneyBar: View {
    @EnvironmentObject private var journey: CompanionMemoryStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openJournalRecord) private var openRecord
    @Binding var presenting: Bool
    @State private var page: Page?
    @State private var selection: UUID?
    @State private var confirmed: Int?
    private var companion = CompanionPreferences()
    private enum Page: String, Identifiable {
        case journal, appointment
        var id: String { rawValue }
    }

    var body: some View {
        let stacked = typeSize >= .xxLarge
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 8))
        VStack(alignment: .leading, spacing: 0) {
            if journey.error != nil {
                CompanionRetry()
            } else {
                layout {
                    Button { show(.journal) } label: {
                        Label(journey.insights.days == 0 ? String(localized: "共同日记")
                              : String(localized: "一起练了 \(journey.insights.days) 天"), systemImage: "book.closed")
                            .foregroundStyle(Studio.ink)
                            .frame(minHeight: Studio.controlHeight)
                    }.accessibilityIdentifier("journey-open")
                    if !stacked { Spacer(minLength: 0) }
                    Button { show(.appointment) } label: {
                        Label(appointmentTitle, systemImage: journey.dialogue.pending == nil ? "calendar.badge.plus" : "calendar")
                            .frame(minHeight: Studio.controlHeight)
                    }.accessibilityIdentifier("journey-schedule")
                }
                .buttonStyle(RecordPressStyle())
                .foregroundStyle(Studio.accent)
                .font(Studio.Fonts.section)
                if let confirmed, confirmed == journey.dialogue.pending {
                    Text(CompanionPersonality(character: companion.character, memory: journey.memory)
                        .line(.init(.agreed), turn: journey.memory.appointments.history.count % 5))
                        .font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                        .accessibilityIdentifier("journey-confirmed")
                }
            }
        }
        .sheet(item: $page, onDismiss: {
            presenting = false
            if let id = selection { selection = nil; openRecord(id) }
        }) { destination in
            NavigationStack {
                switch destination {
                case .journal:
                    CompanionJourneyView { id in selection = id; page = nil }
                case .appointment:
                    CompanionAppointmentView { confirmed = $0 }
                }
            }
            .tint(Studio.accent)
        }
    }

    private var appointmentTitle: String {
        guard let key = journey.dialogue.pending,
              let date = TrainingPlanCalendar.date(for: key, in: TrainingPlanCalendar.local)
        else { return String(localized: "约下次") }
        if key == journey.dialogue.today { return String(localized: "今天有约") }
        return date.formatted(.dateTime.month().day().weekday(.abbreviated))
    }

    private func show(_ destination: Page) {
        presenting = true
        page = destination
    }
}

struct CompanionRetry: View {
    @EnvironmentObject private var journey: CompanionMemoryStore
    private var companion = CompanionPreferences()
    var body: some View {
        if let error = journey.error {
            HStack {
                Text(error).font(Studio.Fonts.body).foregroundStyle(Studio.warning)
                Button(String(localized: "重试")) { journey.retry(visible: companion.isShown) }
                    .buttonStyle(StudioSecondaryButton())
            }
        }
    }
}

private struct CompanionAppointmentView: View {
    @EnvironmentObject private var journey: CompanionMemoryStore
    @EnvironmentObject private var plans: TrainingPlanStore
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Date?
    @State private var custom = false
    @State private var now = Date.now
    let confirmed: (Int?) -> Void
    private var calendar: Calendar { TrainingPlanCalendar.local }
    private var tomorrow: Date { calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))! }
    private var next: Date? { plans.schedule.nextTraining(after: now, in: calendar)?.0 }
    private var pending: Date? {
        journey.dialogue.pending.flatMap { TrainingPlanCalendar.date(for: $0, in: calendar) }
    }
    private var selected: Date { chosen ?? next ?? tomorrow }

    var body: some View {
        List {
            if let pending {
                Section {
                    Label(pending.formatted(.dateTime.year().month().day().weekday(.wide)), systemImage: "calendar")
                }
            }
            Section {
                if let next { choice(String(localized: "下个计划日"), date: next, id: "next") }
                if next != tomorrow { choice(String(localized: "明天"), date: tomorrow, id: "tomorrow") }
                let later = calendar.date(byAdding: .day, value: 1, to: tomorrow)!
                if next != later { choice(String(localized: "后天"), date: later, id: "later") }
                Button {
                    custom = true
                    chosen = selected
                } label: {
                    Label(String(localized: "选择日期"), systemImage: "calendar.badge.plus")
                        .frame(minHeight: Studio.controlHeight)
                }.accessibilityIdentifier("journey-custom")
                if custom {
                    DatePicker(String(localized: "选择日期"),
                               selection: Binding(get: { selected }, set: { chosen = $0 }),
                               in: tomorrow..., displayedComponents: .date)
                        .datePickerStyle(.graphical)
                }
            }
            if pending != nil {
                Button(String(localized: "取消约定"), role: .destructive) { save(nil) }
                    .accessibilityIdentifier("journey-cancel")
            }
            if journey.error != nil { CompanionRetry() }
        }
        .scrollContentBackground(.hidden).background(Studio.background)
        .navigationTitle(pending == nil ? String(localized: "约下次") : String(localized: "修改约定"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(pending == nil ? String(localized: "暂不约定") : String(localized: "返回")) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "约好了")) { save(selected) }
                    .disabled(selected < tomorrow || pending.map { calendar.isDate($0, inSameDayAs: selected) } == true)
                    .accessibilityIdentifier("journey-confirm")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            now = .now; chosen = nil; custom = false
        }
    }

    private func choice(_ label: String, date: Date, id: String) -> some View {
        let checked = !custom && calendar.isDate(date, inSameDayAs: selected)
        return Button {
            custom = false
            chosen = date
        } label: {
            HStack {
                Text(label).foregroundStyle(Studio.ink)
                Spacer()
                Text(date, format: .dateTime.month().day().weekday(.abbreviated)).foregroundStyle(Studio.muted)
                Image(systemName: "checkmark").opacity(checked ? 1 : 0)
            }
            .font(Studio.Fonts.body)
            .frame(minHeight: Studio.controlHeight).contentShape(Rectangle())
        }
        .accessibilityAddTraits(checked ? .isSelected : [])
        .accessibilityIdentifier("journey-" + id)
    }

    private func save(_ date: Date?) {
        if journey.arrange(date) {
            confirmed(date.map { TrainingPlanCalendar.key($0, in: calendar) })
            dismiss()
        }
    }
}

struct CompanionRecap: View {
    let record: PhoneTrainingSession
    @EnvironmentObject private var journey: CompanionMemoryStore
    @EnvironmentObject private var store: PhoneWorkoutStore
    @EnvironmentObject private var plans: TrainingPlanStore
    @Environment(\.dynamicTypeSize) private var size
    @State private var presenting = false
    private var companion = CompanionPreferences()

    var body: some View {
        if let entry = journey.insights.journal.first(where: { $0.id == record.id }) {
            let cue = journey.dialogue.recap(entry, fallback: fallback)
            let actor = CompanionPersonality(character: companion.character, memory: journey.memory)
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(companion.character.name()).font(Studio.Fonts.section).foregroundStyle(Studio.accent)
                        Text(actor.line(cue, turn: journey.dialogue.offset))
                            .font(Studio.Fonts.body).fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("journey-recap")
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if !size.isAccessibilitySize {
                        CompanionGreetingModel(character: companion.character, resting: false, request: 0,
                                               active: !presenting, activity: cue.celebrates ? .celebration : .writing)
                            .frame(width: 112, height: 124)
                    }
                }
                CompanionJourneyBar(presenting: $presenting)
            }
            .padding(.horizontal, Studio.inset).padding(.vertical, 8)
            .background(Studio.surface, in: RoundedRectangle(cornerRadius: Studio.mediaRadius))
        } else if journey.error != nil { CompanionRetry() }
    }

    private var fallback: CompanionDialogueEngine.Scene {
        let date = record.startTime, calendar = TrainingPlanCalendar.local
        guard let plan = plans.schedule.day(on: date, in: calendar), !plan.isRest else { return .finish }
        let records = store.history.filter { calendar.isDate($0.startTime, inSameDayAs: date) }
        let day = TrainingPlanActivity(records: records).day(on: date, in: calendar)
        return day.completed(plan) >= plan.target ? .complete : .partial
    }
}
