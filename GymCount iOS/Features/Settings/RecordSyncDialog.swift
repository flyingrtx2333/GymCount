import SwiftUI

#if GYMCOUNT_SYNC
extension View {
    func recordSyncDialog(isPresented: Binding<Bool>) -> some View {
        fullScreenCover(isPresented: isPresented) { RecordSyncDialog() }
    }
}

extension PhoneCaptureStore {
    fileprivate var recordSyncState: WorkoutSyncState {
        switch watchSetupState {
        case .unpaired: .unpaired
        case .notInstalled: .notInstalled
        case .waiting:
            switch workoutSyncState {
            case .receiving, .succeeded, .failed: workoutSyncState
            default: .waiting
            }
        case .ready:
            switch workoutSyncState {
            case .unpaired, .notInstalled: .idle
            default: workoutSyncState
            }
        case .checking: workoutSyncState
        }
    }
    var recordSyncStatus: String {
        let state = recordSyncState
        if state == .idle {
            return watchSetupState == .checking
                ? String(localized: "检查手表连接") : String(localized: "可同步训练记录")
        }
        if state == .failed, !workoutSyncMessage.isEmpty { return workoutSyncMessage }
        return state.title
    }
}

private struct RecordSyncDialog: View {
    @EnvironmentObject private var capture: PhoneCaptureStore
    @EnvironmentObject private var store: PhoneWorkoutStore

    private var state: WorkoutSyncState { capture.recordSyncState }
    private var syncing: Bool { state == .connecting || state == .receiving }
    private var status: String { capture.recordSyncStatus }

    var body: some View {
        RecordCompactDialog(title: String(localized: "手表同步"), symbol: "applewatch",
                            identifier: "record-sync-dialog", closeIdentifier: "sync-close") {
            HStack(spacing: 8) {
                if syncing { ProgressView().accessibilityHidden(true) }
                Text(status).font(Studio.Fonts.body)
                    .foregroundStyle(state == .failed ? Color.red : Studio.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("sync-status")
            }
            if let last = store.lastSyncAt {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        Text(String(localized: "最后同步")).fixedSize()
                        Spacer(minLength: 0)
                        dateLabel(last).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(String(localized: "最后同步"))
                        dateLabel(last)
                    }
                }
                .font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("sync-last-time")
            }
            if !syncing {
                action.frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private func dateLabel(_ last: Date) -> some View {
        Text(last.formatted(date: .abbreviated, time: .shortened)).monospacedDigit()
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var action: some View {
        switch state {
        case .unpaired:
            Link(String(localized: "查看配对指南"), destination: URL(string: "https://support.apple.com/guide/watch/apdde4d6f98e/watchos")!)
                .buttonStyle(StudioPrimaryButton())
        case .notInstalled:
            Link(String(localized: "查看安装指南"), destination: URL(string: "https://support.apple.com/109023")!)
                .buttonStyle(StudioPrimaryButton())
        default:
            Button(state == .failed ? String(localized: "重试") : String(localized: "立即同步")) {
                capture.requestWorkoutHistory(force: true)
            }
            .buttonStyle(StudioPrimaryButton())
            .accessibilityIdentifier("sync-now")
        }
    }
}
#endif
