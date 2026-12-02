#if DEBUG || GYMCOUNT_INTERNAL_LEADERBOARD
import SwiftUI
import GameKit

enum WeeklyTrainingScore {
    static func seconds(_ history: [PhoneTrainingSession], during week: DateInterval, now: Date) -> Int {
        var seen = Set<UUID>()
        var total: TimeInterval = 0
        for item in history {
            guard item.manualEntry != true, let summary = item.watchSummary,
                  summary.date < week.end,
                  seen.insert(summary.id).inserted else { continue }
            let end = summary.date.addingTimeInterval(summary.duration)
            guard end > week.start, end <= now else { continue }
            if let report = summary.workoutReport, report.activeDuration != nil {
                let ranges = report.sets.flatMap(\.repetitions).compactMap { rep -> WorkoutReport.TimeRange? in
                    guard let start = rep.startedAt else { return nil }
                    let lower = max(start, week.start), upper = min(rep.completedAt, week.end)
                    return lower < upper ? .init(startedAt: lower, endedAt: upper) : nil
                }
                total += WorkoutReport.unionDuration(ranges)
            } else if summary.date >= week.start, end <= week.end, let duration = summary.activeDuration,
                      duration.isFinite, duration > 0 {
                total += min(duration, summary.duration)
            }
        }
        return Int(min(total.rounded(), week.duration))
    }
}

@MainActor
final class WeeklyLeaderboard: ObservableObject {
    static let identifier = "com.flyingrtx.GymCount.weeklyActiveSeconds"
    @Published private(set) var enabled: Bool
    @Published private(set) var rank: Int?
    @Published private(set) var gain = 0
    private(set) var improvedWorkoutID: UUID?
    @Published private(set) var week: DateInterval?
    @Published private(set) var board: GKLeaderboard?
    @Published private(set) var error: String?
    @Published private(set) var loading = false
    @Published var login: UIViewController?
    private let defaults: UserDefaults
    private let store: PhoneWorkoutStore
    private var pending = false
    private var generation = 0
    private var installedHandler = false
    private var account: String?
    init(defaults: UserDefaults, store: PhoneWorkoutStore) {
        self.defaults = defaults
        self.store = store
        enabled = defaults.bool(forKey: "weeklyBoard.enabled")
    }
    func join() {
        enabled = true
        defaults.set(true, forKey: "weeklyBoard.enabled")
        refresh()
    }
    func leave() {
        generation += 1
        enabled = false
        defaults.set(false, forKey: "weeklyBoard.enabled")
        defaults.removeObject(forKey: "weeklyBoard.player")
        pending = false
        rank = nil; gain = 0; week = nil; board = nil; login = nil; error = nil
        if installedHandler { GKLocalPlayer.local.authenticateHandler = nil; installedHandler = false }
    }
    func refresh() {
        guard enabled else { return }
        let player = GKLocalPlayer.local
        if !installedHandler {
            installedHandler = true
            player.authenticateHandler = { [weak self] controller, failure in
                Task { @MainActor in
                    guard let self, self.enabled else { return }
                    self.login = controller
                    if player.isAuthenticated {
                        if self.account != player.gamePlayerID {
                            self.generation += 1
                            self.account = player.gamePlayerID
                            self.rank = nil; self.gain = 0; self.board = nil
                        }
                        self.refresh()
                    } else {
                        self.generation += 1
                        self.rank = nil; self.gain = 0; self.board = nil
                        self.error = failure?.localizedDescription
                    }
                }
            }
        }
        guard player.isAuthenticated else { return }
        pending = true
        guard !loading else { return }
        loading = true
        Task {
            while pending && enabled && player.isAuthenticated {
                pending = false
                let token = generation, identity = player.gamePlayerID
                if let previousPlayer = defaults.string(forKey: "weeklyBoard.player"), previousPlayer != identity {
                    leave()
                    break
                }
                defaults.set(identity, forKey: "weeklyBoard.player")
                @MainActor func valid() -> Bool { enabled && token == generation && player.isAuthenticated && player.gamePlayerID == identity }
                do {
                    guard let current = try await GKLeaderboard.loadLeaderboards(IDs: [Self.identifier]).first,
                          let start = current.startDate, current.duration > 0 else { throw BoardError.unavailable }
                    let period = DateInterval(start: start, duration: current.duration)
                    let now = Date()
                    guard valid() else { continue }
                    if now < start { throw BoardError.upcoming(start) }
                    guard now < period.end else { throw BoardError.unavailable }
                    let score = WeeklyTrainingScore.seconds(store.history, during: period, now: now)
                    let receipt = "weeklyBoard.score." + identity + "." + String(Int(period.start.timeIntervalSince1970))
                    let before = try await current.loadEntries(for: .global, timeScope: .allTime, range: NSRange(location: 1, length: 1)).0
                    guard valid() else { continue }
                    let previous = defaults.object(forKey: receipt) as? Int
                    var after = before
                    // A fresh or partially restored phone must not lower a score posted elsewhere.
                    let revised = previous.map { $0 == before?.score && score < $0 } ?? false
                    if score > (before?.score ?? 0) || revised {
                        try await current.submitScore(score, context: 0, player: player)
                        guard valid() else { continue }
                        defaults.set(score, forKey: receipt)
                        after = try await current.loadEntries(for: .global, timeScope: .allTime, range: NSRange(location: 1, length: 1)).0
                        guard valid() else { continue }
                        improvedWorkoutID = store.history.filter {
                            $0.watchSummary != nil && $0.manualEntry != true && period.contains($0.startTime)
                        }.max { $0.startTime < $1.startTime }?.id
                        gain = max(0, (before?.rank ?? 0) - (after?.rank ?? 0))
                    } else if week != period { gain = 0 }
                    week = period; rank = after?.rank; board = current; error = nil
                } catch {
                    guard valid() else { continue }
                    self.error = error.localizedDescription
                    if let week, Date() >= week.end { board = nil; rank = nil; gain = 0 }
                }
            }
            loading = false
        }
    }
    enum BoardError: LocalizedError {
        case unavailable
        case upcoming(Date)
        var errorDescription: String? {
            switch self {
            case .unavailable: String(localized: "周榜暂不可用")
            case .upcoming(let date): String(localized: "首期周榜将于 \(date.formatted(date: .abbreviated, time: .shortened)) 开始")
            }
        }
    }
}

private struct GameLogin: UIViewControllerRepresentable {
    let controller: UIViewController
    func makeUIViewController(context: Context) -> UIViewController { controller }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

struct WeeklyLeaderboardView: View {
    @EnvironmentObject private var model: WeeklyLeaderboard
    @Environment(\.dismiss) private var dismiss
    @State private var friends = false
    @State private var entries: [GKLeaderboard.Entry] = []
    @State private var gap: Int?
    @State private var failure: String?
    @State private var fetching = false
    @State private var retry = 0
    var body: some View {
        NavigationStack {
            List {
                if !model.enabled {
                    Text("加入后，每周向 Game Center 提交手表记录的动作总时长。")
                    Button("加入周榜") { model.join() }
                } else {
                    Picker("排行榜", selection: $friends) {
                        Text("全球").tag(false)
                        Text("好友").tag(true)
                    }.pickerStyle(.segmented)
                    if let error = model.error ?? failure {
                        Text(verbatim: error)
                        Button("重试") { retry += 1; model.refresh() }
                    } else if model.loading || fetching {
                        ProgressView()
                    } else if model.board == nil {
                        if model.login != nil {
                            Text("登录 Game Center")
                        } else { Text("请在系统设置中登录 Game Center") }
                    } else if entries.isEmpty { Text("暂无排名") }
                    else {
                        if let gap {
                            LabeledContent("距上一名", value: Duration.seconds(gap).formatted(.time(pattern: .minuteSecond)))
                        }
                        ForEach(entries, id: \.player.gamePlayerID) { entry in
                            HStack {
                                Text("#\(entry.rank)").monospacedDigit()
                                Text(verbatim: entry.player.displayName)
                                if entry.player == GKLocalPlayer.local {
                                    Text("我").font(Studio.Fonts.caption.weight(.semibold))
                                }
                                Spacer()
                                Text(verbatim: entry.formattedScore).monospacedDigit()
                            }.foregroundStyle(entry.player == GKLocalPlayer.local ? Studio.accent : Studio.ink)
                                .accessibilityElement(children: .combine)
                        }
                    }
                    Button("停止参榜") { model.leave() }
                }
            }.navigationTitle("每周训练榜").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
        .onAppear { model.refresh() }
        .sheet(isPresented: Binding(get: { model.login != nil }, set: { if !$0 { model.login = nil } })) {
            if let controller = model.login { GameLogin(controller: controller) }
        }
        .task(id: "\(friends)-\(model.enabled)-\(model.loading)-\(retry)") {
            entries = []; gap = nil; failure = nil; fetching = false
            guard model.enabled, !model.loading, let board = model.board else { return }
            fetching = true
            do {
                let scope: GKLeaderboard.PlayerScope = friends ? .friendsOnly : .global
                let first = try await board.loadEntries(for: scope, timeScope: .allTime, range: NSRange(location: 1, length: 9))
                let rank = first.0?.rank
                let rows = if let rank, rank > 5 {
                    try await board.loadEntries(for: scope, timeScope: .allTime, range: NSRange(location: rank - 4, length: 9)).1
                } else { first.1 }
                try Task.checkCancellation()
                entries = rows
                if let me = first.0, let previous = rows.first(where: { $0.rank == me.rank - 1 }) { gap = max(0, previous.score - me.score) }
            } catch { if !Task.isCancelled { failure = error.localizedDescription } }
            if !Task.isCancelled { fetching = false }
        }
    }
}
#endif
