import SwiftUI
import UserNotifications
import UIKit

struct TrainingPreferences: View {
    @FocusState.Binding var editingGoal: Bool
    var companion = CompanionPreferences()
    @EnvironmentObject private var trainingReminder: PhoneTrainingReminder
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openURL) private var openURL

    var body: some View {
        let enabled = Binding(get: { trainingReminder.enabled }, set: { value in
            Task { await trainingReminder.setEnabled(value) }
        })
        return VStack(alignment: .leading, spacing: 0) {
            DailyGoalRow(reminder: trainingReminder, editing: $editingGoal)
            NavigationLink {
                CompanionLibrary()
            } label: {
                SettingsRowLabel(title: String(localized: "健身伴侣"), symbol: "figure.strengthtraining.traditional",
                                 value: companion.isShown ? companion.character.name() : String(localized: "已隐藏"))
            }
            .accessibilityIdentifier("settings-companion-library")
            .buttonStyle(RecordPressStyle())
            .padding(.horizontal, Studio.inset)
            .background(Studio.surface)
            Rectangle().fill(Studio.line).frame(height: Studio.hairline)
                .padding(.leading, Studio.inset + (typeSize.isAccessibilitySize ? 0 : 40))
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    if !typeSize.isAccessibilitySize {
                        Image(systemName: "bell").font(.body).imageScale(.large)
                            .foregroundStyle(Studio.accent).frame(width: 28).accessibilityHidden(true)
                    }
                    Text("未达标提醒").font(Studio.Fonts.body.weight(.medium)).foregroundStyle(Studio.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: .leading)
                        .contentShape(Rectangle()).onTapGesture { enabled.wrappedValue.toggle() }
                        .accessibilityHidden(true)
                    if trainingReminder.enabled && typeSize < .xxLarge {
                        reminderTime.labelsHidden()
                    }
                    Toggle("未达标提醒", isOn: enabled)
                        .labelsHidden().toggleStyle(.switch).fixedSize()
                        .frame(minHeight: Studio.controlHeight)
                        .accessibilityHint(trainingReminder.enabled ? trainingReminder.reminderTime.formatted(date: .omitted, time: .shortened) : "")
                        .accessibilityIdentifier("training-reminder-toggle")
                }
                if trainingReminder.enabled {
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("提醒时间").font(Studio.Fonts.body).foregroundStyle(Studio.ink)
                                .accessibilityHidden(true)
                            reminderTime.labelsHidden()
                        }.padding(.vertical, 6)
                    } else if typeSize >= .xxLarge {
                        reminderTime
                    }
                    if let error = trainingReminder.error {
                        Button { Task { await resolveReminderError() } } label: {
                            HStack(spacing: 5) {
                                Text(error == .permission ? String(localized: "通知未授权 · 去开启") :
                                     error.localizedDescription + " · " + String(localized: "重试"))
                                    .fixedSize(horizontal: false, vertical: true)
                                Image(systemName: "chevron.forward").font(.caption).accessibilityHidden(true)
                            }
                            .font(.footnote.weight(.medium)).foregroundStyle(Studio.accent)
                            .frame(minHeight: Studio.controlHeight, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(RecordPressStyle())
                        .padding(.leading, typeSize.isAccessibilitySize ? 0 : 40)
                        .accessibilityIdentifier("training-reminder-status")
                    }
                }
            }
            .disabled(trainingReminder.updating)
            .padding(.horizontal, Studio.inset)
            .padding(.vertical, 4)
            .background(Studio.surface)
        }
    }

    private var reminderTime: some View {
        DatePicker("提醒时间", selection: Binding(get: { trainingReminder.reminderTime }, set: trainingReminder.setTime),
                   displayedComponents: .hourAndMinute)
            .accessibilityIdentifier("training-reminder-time")
    }

    private func resolveReminderError() async {
        if trainingReminder.authorized {
            await trainingReminder.refresh()
            return
        }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        if settings.authorizationStatus == .denied {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        } else {
            await trainingReminder.refresh(requestPermission: true)
        }
    }

}
