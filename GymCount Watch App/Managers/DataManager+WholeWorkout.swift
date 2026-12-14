import Foundation
import Combine
import HealthKit
import WatchKit
import os

// MARK: - Whole training lifecycle
extension ExerciseType {
    var initialCountingMessage: String {
        if usesManualCounting { return String(localized: "手动计数") }
        return self == .benchPress ? String(localized: "估计中 · 结束时核准") : String(localized: "检测中")
    }
}

extension DataManager {
    var isWholeWorkout: Bool { currentSession?.wholeDraft != nil }
    var isWholeWorkoutPaused: Bool { currentSession?.wholeDraft?.pausedAt != nil }
    private var currentSets: [WorkoutReport.SetRecord] {
        if let cachedSets { return cachedSets }
        guard let session = currentSession else { return [] }
        let sets = WorkoutReport.group(session.repRecords, exercise: session.exerciseType)
        cachedSets = sets
        return sets
    }
    private var currentGroupCounts: (sets: Int, reps: Int?, prior: Int?) {
        let sets = currentSets
        return (sets.count, sets.last?.totalReps, sets.dropLast().last?.totalReps)
    }
    private var displayedGroup: (number: Int, reps: Int) {
        guard let session = currentSession, let draft = session.wholeDraft else {
            return (1, currentSession?.totalReps ?? 0)
        }
        let counts = currentGroupCounts
        // Closing moves the final group into completedSets before HealthKit and history finish saving.
        if counts.sets == 0, isFinishingWorkout || draft.pendingReport != nil,
           let last = draft.completedSets.last, last.exercise == session.exerciseType {
            return (draft.completedSets.count, last.totalReps)
        }
        return (draft.completedSets.count + max(1, counts.sets), counts.reps ?? 0)
    }
    var currentGroupNumber: Int { displayedGroup.number }
    var currentGroupReps: Int { displayedGroup.reps }
    var wholeTotalReps: Int { (currentSession?.wholeDraft?.completedSets.reduce(0) { $0 + $1.totalReps } ?? 0) + (currentSession?.totalReps ?? 0) }
    var restStartedAt: Date? {
        guard !isWholeWorkoutPaused else { return nil }
        let last = currentSession?.repRecords.last?.timestamp ?? currentSession?.wholeDraft?.completedSets.last?.endedAt
        if currentSession?.repRecords.isEmpty == true { return last }
        return last.flatMap { Date().timeIntervalSince($0) >= 15 ? $0 : nil }
    }

    #if DEBUG || GYMCOUNT_CAPTURE
    @MainActor
    func liveWorkout(at now: Date) -> (state: LiveWorkoutState, nextUpdate: Date?)? {
        guard let session = currentSession, !requiresWorkoutRecovery else { return nil }
        let draft = session.wholeDraft
        let previousSets = draft?.completedSets ?? []
        let lastRep = session.repRecords.last?.timestamp ?? previousSets.last?.endedAt
        let restStart = lastRep.flatMap { $0 >= idleAcknowledgedAt ? $0 : nil }
        let activity = restStart ?? max(lastRep ?? session.startTime, draft?.segmentStartedAt ?? session.resumedAt ?? session.startTime)
        let idleAt = max(activity, idleAcknowledgedAt).addingTimeInterval(Self.wholeIdleWarning)
        let rest = restStart.map { RestAdvice.schedule(after: $0, for: session.exerciseType, at: now) }
        let phase: LiveWorkoutState.Phase
        let next: Date?
        if isFinishingWorkout {
            phase = .saving; next = nil
        } else if countingFailed {
            phase = .review; next = nil
        } else if !session.isActive {
            phase = isSavingWorkout ? .saving : .review; next = nil
        } else if isWholeWorkoutPaused {
            phase = .paused; next = nil
        } else if now >= idleAt {
            phase = .idle; next = nil
        } else if rest?.due != nil {
            phase = .resting; next = min(rest?.next ?? idleAt, idleAt)
        } else {
            phase = .training; next = min(rest?.next ?? idleAt, idleAt)
        }
        let liveRepetition = session.repRecords.last?.id == livePhoneRepetition ? livePhoneRepetition : nil
        let group = displayedGroup
        let prior = draft == nil ? nil : currentGroupCounts.prior ?? previousSets.last.flatMap {
            $0.exercise == session.exerciseType ? $0.totalReps : nil
        }
        let closed = draft == nil ? [] : previousSets + currentSets.dropLast()
        let planSets = Dictionary(grouping: closed, by: { $0.exercise.rawValue }).mapValues {
            Array($0.map(\.totalReps).sorted(by: >).prefix(99))
        }
        let durations = previousSets.compactMap(\.measuredDuration)
        let currentDuration = session.activeDuration ?? WorkoutReport.measuredDuration(currentSets.flatMap(\.repetitions))
        let hasRepetitions = session.totalReps > 0 || !previousSets.isEmpty
        let movement = durations.isEmpty && currentDuration == nil && hasRepetitions
            ? nil : durations.reduce(currentDuration ?? 0, +)
        return (LiveWorkoutState(id: session.id, startedAt: session.startTime, exercise: session.exerciseType,
            weight: session.weight, group: group.number, repetitions: group.reps,
            total: previousSets.reduce(session.totalReps) { $0 + $1.totalReps },
            activityAt: max(activity, session.startTime), phase: phase, liveRepetition: liveRepetition, previousSetReps: prior,
            closedPlanSets: draft == nil ? nil : planSets, currentMovementDuration: movement,
            restAdvice: phase == .resting ? rest?.due : nil, hasRestClock: restStart != nil), next)
    }
    #endif

    private func validateWorkoutWeight(_ weight: Double, for exercise: ExerciseType) -> Bool {
        if exercise.equipment == .bodyweight && weight != 0 {
            wholeWorkoutError = String(localized: "徒手动作无需设置重量")
            return false
        }
        guard WorkoutWeight.range.contains(weight) else {
            wholeWorkoutError = String(localized: "重量须在 0–500 公斤之间")
            return false
        }
        return true
    }

    @MainActor func cancelWorkoutWeight(_ request: WorkoutWeightRequest) {
        if pendingWorkoutWeight?.id == request.id { pendingWorkoutWeight = nil }
    }

    @MainActor @discardableResult
    func confirmWorkoutWeight(_ request: WorkoutWeightRequest, value: Double) async -> Bool {
        guard pendingWorkoutWeight?.id == request.id, WorkoutWeight.range.contains(value) else { return false }
        pendingWorkoutWeight = nil
        guard currentSession?.id == request.sessionID else { return false }
        let accepted: Bool
        if request.sessionID == nil {
            accepted = await startWholeWorkout(exerciseType: request.exercise, weight: value)
        } else {
            accepted = await switchWholeWorkoutExercise(exerciseType: request.exercise, weight: value)
        }
        if accepted {
            settings.setWeight(value, for: request.exercise.equipment)
            saveSettings()
        }
        return accepted
    }

    @MainActor @discardableResult
    func startWholeWorkout(exerciseType: ExerciseType, weight requestedWeight: Double? = nil) async -> Bool {
        guard !isSavingWorkout, canStartWorkout() else { return false }
        guard exerciseType.canStartWorkout else {
            wholeWorkoutError = String(localized: "手表计数仍在校准")
            return false
        }
        guard let weight = requestedWeight ?? settings.defaultWeight(for: exerciseType) else {
            pendingWorkoutWeight = WorkoutWeightRequest(exercise: exerciseType, sessionID: nil)
            return false
        }
        guard validateWorkoutWeight(weight, for: exerciseType) else { return false }
        isSavingWorkout = true; defer { isSavingWorkout = false }
        completedWholeWorkout = nil; wholeWorkoutError = nil
        startWorkout(exerciseType: exerciseType, weight: weight, whole: true)
        guard let session = currentSession, session.wholeDraft != nil else { return false }
        startWholeIdleMonitor()
        observeLiveHealth()
        if settings.healthKitSyncEnabled {
            do {
                try await healthKitManager.liveWorkout.begin(id: session.id, startDate: session.startTime)
                if var active = currentSession, active.id == session.id {
                    active.wholeDraft?.healthSessionStarted = true; updateCurrentSession(active)
                }
            }
            catch { wholeWorkoutError = error.localizedDescription }
        }
        return true
    }

    @MainActor
    func observeLiveHealth() {
        liveHealthObservation = healthKitManager.liveWorkout.$errorMessage.dropFirst()
            .receive(on: DispatchQueue.main).sink { [weak self] error in
                guard let self, self.isWholeWorkout, let error,
                      self.healthKitManager.liveWorkout.workoutID == self.currentSession?.id else { return }
                self.wholeWorkoutError = error
            }
    }

    private var canChangeWholeWorkout: Bool {
        isWholeWorkout && currentSession?.isActive == true && currentSession?.wholeDraft?.pendingReport == nil &&
            !requiresWorkoutRecovery && !wholeWorkoutEndedAfterIdle
    }

    func startWholeIdleMonitor() {
        wholeIdleTask?.cancel(); idleAcknowledgedAt = Date(); wholeWorkoutIdlePrompt = false
        let workoutID = currentSession?.id
        wholeIdleTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
                guard let self, self.currentSession?.id == workoutID, self.isWholeWorkout else { return }
                await self.checkWholeWorkoutIdle()
                if self.wholeWorkoutEndedAfterIdle { return }
            }
        }
    }

    @MainActor
    func checkWholeWorkoutIdle(at now: Date = Date()) async {
        guard canChangeWholeWorkout, !isWholeWorkoutPaused, !isSavingWorkout, !historyReadFailed,
              let session = currentSession, let draft = session.wholeDraft else { return }
        let lastRep = session.repRecords.last?.timestamp ?? draft.completedSets.last?.endedAt ?? draft.startedAt
        let idle = now.timeIntervalSince(max(lastRep, idleAcknowledgedAt))
        if idle >= Self.wholeIdleLimit {
            wholeWorkoutEndedAfterIdle = true
            await finishWholeWorkout()
        } else if idle >= Self.wholeIdleWarning, !wholeWorkoutIdlePrompt {
            wholeWorkoutIdlePrompt = true
            WKInterfaceDevice.current().play(.notification)
        }
    }

    func continueWholeWorkoutAfterIdle() { idleAcknowledgedAt = Date(); wholeWorkoutIdlePrompt = false }

    /// Persist the finalized segment before resetting the detector or changing exercise.
    @MainActor
    private func closeWholeSegment(trimIdleTail: Bool = false) async -> Date? {
        let trace = WorkoutSaveDiagnostics.shared.begin("segment.close")
        defer { trace.end(outcome: saveError == nil ? "returned" : "error") }
        await motionDetector.stopDetectionAsync()
        guard var session = currentSession, var draft = session.wholeDraft else { return nil }
        let sets = WorkoutReport.group(session.repRecords, exercise: session.exerciseType)
        let start = draft.segmentStartedAt ?? session.startTime
        let now = Date()
        let lastRepEnd = sets.last?.endedAt.addingTimeInterval(0.25) ?? start
        let end = trimIdleTail ? min(now, max(start, lastRepEnd)) : now
        // Keep each real sensor segment even though the combined report uses a
        // different multi-exercise timeline. Never label the final block as the full session.
        if let diagnostics, !trimIdleTail || !sets.isEmpty {
            if draft.segmentID == nil {
                draft.segmentID = UUID(); session.wholeDraft = draft
                guard checkpoint(session) else { return nil }
                currentSession = session
            }
            let segment = WorkoutHistory(id: draft.segmentID!, date: start,
                exerciseType: session.exerciseType, totalReps: session.totalReps,
                maxWeight: session.repRecords.map(\.weight).max() ?? session.weight,
                duration: max(0, end.timeIntervalSince(start)), activeDuration: session.activeDuration,
                totalWeight: session.repRecords.reduce(0) { $0 + $1.weight })
            let url = reportSensorArchive.fileURL(workoutID: draft.id, segmentID: segment.id)
            do {
                try await WorkoutFileIO.workoutSave.perform(diagnosticPhase: "save.timeline") {
                    if let timeline = try WorkoutSaveDiagnostics.shared.measure("timeline.build", {
                        try diagnostics.timeline(for: segment, trimToDuration: trimIdleTail)
                    }) {
                        let data = try WorkoutSaveDiagnostics.shared.measure("timeline.encode") { try diagnostics.encodedTimeline(timeline) }
                        guard data.count <= WorkoutTimeline.maximumFileBytes else { throw WorkoutTimeline.Failure.invalid }
                        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                        let count = try FileManager.default.contentsOfDirectory(at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil)
                            .filter { $0.pathExtension == "json" }.count
                        guard count < WorkoutReportSensors.maximumSegments || FileManager.default.fileExists(atPath: url.path) else { throw WorkoutTimeline.Failure.invalid }
                        try WorkoutSaveDiagnostics.shared.measure("timeline.write") {
                            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                        }
                    }
                }
            } catch {
                reportCountingFailure(String(localized: "保存失败，计数已暂停，请重试"))
                saveError = String(localized: "采样保存失败，请重试")
                return nil
            }
        }
        draft.completedSets += sets
        draft.segmentStartedAt = Date()
        draft.segmentID = UUID()
        session.wholeDraft = draft; session.repRecords = []; session.activeDuration = nil
        guard checkpoint(session) else { reportCountingFailure(String(localized: "保存失败，计数已暂停，请重试")); return nil }
        currentSession = session
        automaticBenchCycles = [:]; automaticSquatCycles = [:]; removedBenchIDs = []
        diagnostics = nil
        motionDetector.onRawAcceleration = nil; motionDetector.onRawDeviceMotion = nil
        motionDetector.onRawBenchAnalysis = nil; motionDetector.onRawRepDetected = nil
        return end
    }

    private func restartWholeDetection(preserveRest: Bool = false) {
        guard let session = currentSession, !isWholeWorkoutPaused, !requiresWorkoutRecovery else { return }
        let diagnostics = WorkoutDiagnostics(prepareTimeline: true); self.diagnostics = diagnostics
        motionDetector.onRawAcceleration = { diagnostics.raw.append($0) }
        motionDetector.onRawDeviceMotion = { diagnostics.raw.appendMotion($0) }
        motionDetector.onRawBenchAnalysis = { diagnostics.raw.setBenchAnalysis($0) }
        motionDetector.onRawRepDetected = { diagnostics.raw.markRep(at: $0) }
        samplingInterrupted = false
        countingFailed = false
        countingMessage = session.exerciseType.initialCountingMessage
        sensorWallAnchor = Date().timeIntervalSince1970 - ProcessInfo.processInfo.systemUptime
        motionDetector.configureForExercise(session.exerciseType)
        motionDetector.startDetection()
        if !preserveRest { continueWholeWorkoutAfterIdle() }
    }

    @MainActor @discardableResult
    func nextWholeWorkoutSet() async -> Bool {
        guard canChangeWholeWorkout, !isWholeWorkoutPaused, !isSavingWorkout else { return false }
        isSavingWorkout = true; defer { isSavingWorkout = false }
        guard await closeWholeSegment() != nil else { return false }
        restartWholeDetection(preserveRest: true)
        return true
    }

    @MainActor @discardableResult
    func switchWholeWorkoutExercise(exerciseType: ExerciseType, weight requestedWeight: Double? = nil) async -> Bool {
        guard canChangeWholeWorkout, !isSavingWorkout, pendingWorkoutWeight == nil,
              let current = currentSession else { return false }
        guard current.exerciseType == exerciseType || exerciseType.canStartWorkout else {
            wholeWorkoutError = String(localized: "手表计数仍在校准")
            return false
        }
        guard let weight = requestedWeight ?? current.weightForSwitch(to: exerciseType, settings: settings) else {
            pendingWorkoutWeight = WorkoutWeightRequest(exercise: exerciseType, sessionID: current.id)
            return false
        }
        guard validateWorkoutWeight(weight, for: exerciseType) else { return false }
        if current.exerciseType == exerciseType && current.weight == weight { return true }
        isSavingWorkout = true; defer { isSavingWorkout = false }
        guard await closeWholeSegment() != nil, var session = currentSession else { return false }
        if session.exerciseType.equipment != exerciseType.equipment {
            var previous = session.wholeDraft?.previousEquipmentWeights ?? [:]
            previous[session.exerciseType.equipment.rawValue] = session.weight
            session.wholeDraft?.previousEquipmentWeights = previous
        }
        session.exerciseType = exerciseType; session.weight = weight
        guard checkpoint(session) else { reportCountingFailure(String(localized: "保存失败，计数已暂停，请重试")); return false }
        currentSession = session
        restartWholeDetection()
        return true
    }

    @MainActor
    func pauseWholeWorkout() async {
        guard canChangeWholeWorkout, !isWholeWorkoutPaused, !isSavingWorkout else { return }
        isSavingWorkout = true; defer { isSavingWorkout = false }
        guard await closeWholeSegment() != nil, var session = currentSession else { return }
        session.wholeDraft?.pausedAt = Date()
        guard checkpoint(session) else { reportCountingFailure(String(localized: "保存失败，计数已暂停，请重试")); return }
        currentSession = session
        wholeWorkoutIdlePrompt = false
        healthKitManager.liveWorkout.pause()
    }

    @MainActor
    func resumeWholeWorkout() async {
        guard isWholeWorkoutPaused, !isSavingWorkout, !requiresWorkoutRecovery,
              var session = currentSession, let pause = session.wholeDraft?.pausedAt else { return }
        session.wholeDraft?.pauses.append(.init(startedAt: pause, endedAt: Date()))
        session.wholeDraft?.pausedAt = nil
        session.wholeDraft?.segmentStartedAt = Date()
        session.wholeDraft?.segmentID = UUID()
        guard checkpoint(session) else { return }
        currentSession = session
        healthKitManager.liveWorkout.resume()
        restartWholeDetection()
    }

    @MainActor @discardableResult
    func finishWholeWorkout() async -> Bool {
        guard isWholeWorkout, !isSavingWorkout, !historyReadFailed else { return false }
        pendingWorkoutWeight = nil
        let saveStarted = ProcessInfo.processInfo.systemUptime
        isFinishingWorkout = true
        isSavingWorkout = true
        let trace = WorkoutSaveDiagnostics.shared.begin("workout.save")
        defer {
            isFinishingWorkout = false
            isSavingWorkout = false
            trace.end(outcome: self.currentSession == nil ? "saved" : "retained")
            workoutSaveLog.notice("phase=workout_total seconds=\(ProcessInfo.processInfo.systemUptime - saveStarted) saved=\(self.currentSession == nil)")
        }
        saveError = nil; wholeWorkoutIdlePrompt = false
        if currentSession?.wholeDraft?.pendingReport == nil {
            let endedAfterIdle = wholeWorkoutEndedAfterIdle
            guard let segmentEnd = await closeWholeSegment(trimIdleTail: endedAfterIdle),
                  var session = currentSession, var draft = session.wholeDraft else {
                if endedAfterIdle { healthKitManager.liveWorkout.pause() }
                return false
            }
            workoutSaveLog.notice("phase=segment_save seconds=\(ProcessInfo.processInfo.systemUptime - saveStarted)")
            if draft.completedSets.isEmpty {
                let discarded = discardCurrentWorkout()
                if !discarded { healthKitManager.liveWorkout.pause() }
                return discarded
            }
            let end: Date
            if endedAfterIdle {
                // Keep the earlier segments and explicit pauses within the saved report.
                end = max(segmentEnd, draft.pauses.last?.endedAt ?? draft.startedAt)
            } else {
                end = requiresWorkoutRecovery ? (session.endTime ?? Date()) : Date()
            }
            if let pausedAt = draft.pausedAt { draft.pauses.append(.init(startedAt: pausedAt, endedAt: end)); draft.pausedAt = nil }
            var report = WorkoutReport(startedAt: draft.startedAt, endedAt: end, sets: draft.completedSets, pauses: draft.pauses)
            if draft.healthSessionStarted == true && !requiresWorkoutRecovery {
                do {
                    let result = try await healthKitManager.liveWorkout.finish(at: end,
                        saveToHealth: settings.healthKitSyncEnabled && settings.autoSyncToHealthKit)
                    report.activeEnergyKcal = result.activeEnergyKilocalories
                    report.measuredAverageHeartRate = result.averageHeartRate
                    report.measuredMaximumHeartRate = result.maximumHeartRate
                    report.healthWorkoutID = result.workoutUUID
                    report.heartRates = result.heartRateSamples.map { .init(date: $0.date, bpm: $0.beatsPerMinute) }
                    report.metricsComplete = !draft.metricsInterrupted
                } catch {
                    let result = healthKitManager.liveWorkout.snapshot()
                    healthKitManager.liveWorkout.discard(id: session.id)
                    report.activeEnergyKcal = result.activeEnergyKilocalories
                    report.measuredAverageHeartRate = result.averageHeartRate
                    report.measuredMaximumHeartRate = result.maximumHeartRate
                    report.heartRates = result.heartRateSamples.map { .init(date: $0.date, bpm: $0.beatsPerMinute) }
                }
            }
            report.heartRates = report.heartRates.filter { $0.date >= report.startedAt && $0.date <= report.endedAt }
            do { try WorkoutSaveDiagnostics.shared.measure("report.validate") { try report.validate() } }
            catch { saveError = String(localized: "训练数据校验失败，请重试"); return false }
            draft.pendingReport = report; session.wholeDraft = draft; session.endTime = end
            currentSession = session
            guard checkpoint(session) else { return false }
        }
        guard let session = currentSession, let draft = session.wholeDraft, let report = draft.pendingReport else { return false }
        if report.sets.isEmpty { return discardCurrentWorkout() }
        let history = WorkoutHistory(id: draft.id, date: report.startedAt,
            exerciseType: report.sets.first?.exercise ?? session.exerciseType, totalReps: report.totalReps,
            maxWeight: report.maxWeight, duration: report.duration, activeDuration: report.activeDuration,
            totalWeight: report.totalWeight, workoutReport: report)
        let next = [history] + workoutHistory.filter { $0.id != history.id }
        let url = historyURL
        let historyStarted = ProcessInfo.processInfo.systemUptime
        do {
            let prior = next.count == workoutHistory.count + 1 ? encodedHistory : nil
            encodedHistory = try await WorkoutFileIO.workoutSave.perform(diagnosticPhase: "save.history") {
                let data = try WorkoutSaveDiagnostics.shared.measure("history.encode") {
                    // Noncompact legacy files and UUID replacements are normalized once.
                    guard let prior, prior.first == 0x5b, prior.last == 0x5d, next.count > 1 else {
                        return try JSONEncoder().encode(next)
                    }
                    var data = Data([0x5b])
                    data.append(try JSONEncoder().encode(history))
                    data.append(0x2c)
                    data.append(prior.dropFirst())
                    return data
                }
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try WorkoutSaveDiagnostics.shared.measure("history.write") {
                    try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                }
                return data
            }
        } catch { saveError = String(localized: "保存失败，训练仍在本页，请重试"); return false }
        workoutSaveLog.notice("phase=history_save seconds=\(ProcessInfo.processInfo.systemUptime - historyStarted)")
        workoutHistory = next
        currentSession = nil; checkpointedSession = nil
        requiresWorkoutRecovery = false; canResumeRecoveredWorkout = false
        wholeIdleTask?.cancel(); wholeIdleTask = nil
        try? draftStore.clear()
        completedWorkout = nil; completedWholeWorkout = report
        if settings.healthKitSyncEnabled && settings.autoSyncToHealthKit && report.healthWorkoutID == nil {
            wholeWorkoutError = String(localized: "训练已保存，健康记录未写入")
        }
        WKInterfaceDevice.current().play(.success)
        #if DEBUG || GYMCOUNT_CAPTURE
        WatchCaptureLink.shared.syncWorkouts()
        #endif
        return true
    }
}

