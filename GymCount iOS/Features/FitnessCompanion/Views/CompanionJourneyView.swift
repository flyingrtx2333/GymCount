import SwiftUI

struct CompanionJourneyView: View {
    @EnvironmentObject private var journey: CompanionMemoryStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @State private var preferences = false
    private var companion = CompanionPreferences()
    let open: (UUID) -> Void
    private var insights: CompanionTrainingInsights { journey.insights }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                header
                if let favorite = insights.favorite {
                    habits(favorite)
                }
                ForEach(insights.journal) { entry in
                    Button { open(entry.id) } label: {
                        page(entry)
                    }
                    .buttonStyle(RecordPressStyle())
                    .accessibilityIdentifier("journey-record-" + entry.id.uuidString)
                    Divider().overlay(Studio.line)
                }
                if let date = journey.memory.periods.first?.start {
                    HStack {
                        Image(systemName: "sparkles").foregroundStyle(Studio.accent)
                        Text("初次相遇").font(Studio.Fonts.section)
                        Spacer()
                        Text(date, style: .date).font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                    }.padding(.vertical, Studio.spacing)
                }
            }
            .padding(.horizontal, Studio.inset)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Studio.ink).background(Studio.background)
        .navigationTitle("共同日记").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "完成")) { dismiss() }.accessibilityIdentifier("journey-close")
            }
            ToolbarItem(placement: .primaryAction) {
                Button { preferences = true } label: {
                    Label("互动偏好", systemImage: "slider.horizontal.3")
                }.accessibilityIdentifier("journey-preferences")
            }
        }
        .navigationDestination(isPresented: $preferences) { CompanionInteractionSettings() }
    }

    private var header: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 8) {
                Text("一起练了 \(insights.days) 天").font(Studio.Fonts.title)
                    .accessibilityIdentifier("journey-days")
                Label(String(localized: "如约训练 \(insights.fulfilled.count) 次"), systemImage: "calendar.badge.checkmark")
                    .font(Studio.Fonts.body).foregroundStyle(Studio.accent)
                if let key = journey.dialogue.pending,
                   let date = TrainingPlanCalendar.date(for: key, in: TrainingPlanCalendar.local) {
                    Text(String(localized: "下次约定") + " · " + date.formatted(.dateTime.month().day()))
                        .font(Studio.Fonts.body)
                }
            }
            .padding(Studio.inset)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !size.isAccessibilitySize {
                CompanionGreetingModel(character: companion.character, resting: false, request: 0,
                                       active: !preferences, activity: .writing)
                    .frame(width: 130, height: 148)
            }
        }
        .background(Studio.surface, in: RoundedRectangle(cornerRadius: Studio.mediaRadius))
        .padding(.vertical, 10)
    }

    private func habits(_ favorite: ExerciseType) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("近四周训练 \(insights.recentDays) 天").font(Studio.Fonts.section)
            let hour = insights.usualHour.flatMap { Calendar.current.date(bySettingHour: $0, minute: 0, second: 0, of: .now) }
            LabeledContent(String(localized: "常练动作"), value: favorite.recordName).font(Studio.Fonts.body)
            if let hour {
                LabeledContent(String(localized: "常练时间"), value: hour.formatted(date: .omitted, time: .shortened))
                    .font(Studio.Fonts.body)
            }
            if let set = insights.latest[favorite] {
                let weight = set.exercise.equipment == .bodyweight ? "" : String(format: String(localized: "%.1f 公斤"), set.weight) + " · "
                let counts = set.counts.suffix(6).map(String.init).joined(separator: " / ")
                Text(String(localized: "上次") + " · " + weight + (set.counts.count > 6 ? "… / " : "") + counts)
                    .font(Studio.Fonts.body).monospacedDigit()
            }
        }
        .padding(.vertical, 10)
    }

    private func page(_ entry: CompanionTrainingInsights.Entry) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(entry.start, format: .dateTime.year().month().day().hour().minute())
                    .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                Text((entry.exercise?.recordName ?? String(localized: "训练")) + " · " + String(localized: "\(entry.reps) 次"))
                    .font(Studio.Fonts.section)
                if let milestone = entry.milestone {
                    Label(milestone == 1 ? String(localized: "第一次一起训练") : String(localized: "第 \(milestone) 个训练日"),
                          systemImage: "star.fill").foregroundStyle(Studio.accent)
                }
                if entry.met {
                    Label(entry.day == insights.fulfilled.min() ? String(localized: "第一次如约而至") : String(localized: "如约而至"),
                          systemImage: "calendar.badge.checkmark").foregroundStyle(Studio.success)
                }
                if let days = entry.returnAfter {
                    Text("时隔 \(days) 天，又见面了").foregroundStyle(Studio.muted)
                }
                if let progress = entry.progress {
                    let name = progress.current.exercise.recordName
                    Text(name + " · " + String(localized: "末组 \(progress.previous) → \(progress.last) 次"))
                }
            }
            .font(Studio.Fonts.body).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Image(systemName: "chevron.forward").font(Studio.Fonts.control).foregroundStyle(Studio.muted)
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
    }
}

struct CompanionInteractionSettings: View {
    @EnvironmentObject private var journey: CompanionMemoryStore
    @Environment(\.dismiss) private var dismiss
    @State private var nickname = ""
    @State private var mode = CompanionMemory.Encouragement.personal

    var body: some View {
        Form {
            Section("伴侣怎么称呼你") {
                TextField("称呼", text: $nickname)
                    .accessibilityIdentifier("journey-nickname")
                    .onChange(of: nickname) { _, value in nickname = String(value.prefix(20)) }
            }
            Picker("鼓励方式", selection: $mode) {
                Text("个性化鼓励").tag(CompanionMemory.Encouragement.personal)
                Text("简短回应").tag(CompanionMemory.Encouragement.quiet)
            }
            .pickerStyle(.inline)
            if journey.error != nil { CompanionRetry() }
        }
        .navigationTitle("互动偏好").navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden).background(Studio.background)
        .onAppear {
            nickname = journey.memory.nickname
            mode = journey.memory.encouragement
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "保存")) {
                    if journey.personalize(nickname, encouragement: mode) { dismiss() }
                }.accessibilityIdentifier("journey-save-preferences")
            }
        }
    }
}
