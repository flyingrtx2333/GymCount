import SwiftUI
import HealthKit
import UserNotifications

enum WatchHealthPermissionGuide {
    static let path = String(localized: "设置 → 健康 → 数据来源、App 和服务 → 健身计数器")
    static let instruction = String(localized: "开启「允许写入」中的「体能训练」。")
    static let alternateName = String(localized: "应用也可能显示为 PowerReps。")
    static let message = String(localized: "在手表本机打开：\n") + path + "\n" + instruction + "\n" + alternateName
}

struct WatchPermissionStatus {
    let healthKitStatus: HKAuthorizationStatus
    let notificationStatus: UNAuthorizationStatus

    // MARK: - HealthKit 状态

    var healthKitStatusIcon: String {
        switch healthKitStatus.rawValue {
        case 2: return "checkmark.circle.fill"
        case 1: return "xmark.circle.fill"
        default: return "questionmark.circle.fill"
        }
    }
    var healthKitStatusColor: Color {
        switch healthKitStatus.rawValue {
        case 2: return .green
        case 1: return .red
        default: return .orange
        }
    }
    var healthKitStatusText: String {
        switch healthKitStatus.rawValue {
        case 2: return NSLocalizedString("authorized", comment: "已授权")
        case 1: return NSLocalizedString("denied", comment: "已拒绝")
        default: return NSLocalizedString("not_determined", comment: "未确定")
        }
    }

    // MARK: - 通知状态

    var notificationStatusIcon: String {
        switch notificationStatus {
        case .authorized: return "checkmark.circle.fill"
        case .denied: return "xmark.circle.fill"
        default: return "questionmark.circle.fill"
        }
    }
    var notificationStatusColor: Color {
        switch notificationStatus {
        case .authorized: return .green
        case .denied: return .red
        default: return .orange
        }
    }
    var notificationStatusText: String {
        switch notificationStatus {
        case .authorized: return NSLocalizedString("authorized", comment: "已授权")
        case .denied: return NSLocalizedString("denied", comment: "已拒绝")
        case .provisional: return NSLocalizedString("provisional", comment: "临时授权")
        default: return NSLocalizedString("not_determined", comment: "未确定")
        }
    }
}

// MARK: - 状态显示行

struct StatusRow: View {
    let icon: String
    let iconColor: Color
    let label: String
    let value: String

    var body: some View {
        Label(value, systemImage: icon)
            .font(GymStyle.caption).foregroundStyle(iconColor)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label).accessibilityValue(value)
    }
}
