#if GYMCOUNT_SYNC
import SwiftUI

extension LiveWorkoutState {
    var liveExerciseDetail: String {
        if exercise.equipment == .bodyweight {
            return exercise.usesManualCounting ? String(localized: "手动计数") : exercise.equipment.title
        }
        return weight.formatted(.number.precision(.fractionLength(0...2))) + " " + String(localized: "公斤")
    }
}

struct LiveTrainingStage<VoiceButton: View>: View {
    let workout: LiveWorkoutState
    @ObservedObject var live: PhoneLiveTraining
    let active: Bool
    let viewport: CGSize
    @ViewBuilder var voiceButton: VoiceButton
    @Environment(\.dynamicTypeSize) private var typeSize

    private var connected: Bool { live.connection == .connected }

    private var side: CGFloat {
        // The Metal camera is square. Allow room for both hands at maximum reach.
        let width = min(viewport.width, 640)
        let limit = switch workout.exercise {
        case .benchPress, .crunch: width * 1.04
        case .lateralRaise: width * 1.09
        default: width * 1.16
        }
        let controls: CGFloat = typeSize >= .xxLarge || width < 355 ? 430 : 301
        return min(limit, max(224, viewport.height - controls))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            FitnessCompanionView(workout: workout, connected: connected, motion: live.motion,
                                 stageSide: side, active: active, training: live.companion)
        }
        .padding(.bottom, 8)
        .frame(width: min(viewport.width, 640))
        .clipped()
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            if let caption = live.caption {
                let spoken = Label(caption, systemImage: "waveform")
                    .font(Studio.Fonts.section)
                    .foregroundStyle(Studio.accent)
                    .accessibilityIdentifier("live-training-heading")
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        exercise.fixedSize()
                        Spacer(minLength: 0)
                        spoken.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        exercise
                        spoken.fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                exercise.frame(maxWidth: .infinity, alignment: .leading)
            }
            voiceButton.background(Studio.surface.opacity(0.9), in: Circle())
        }
        .foregroundStyle(Studio.ink)
        .padding(.horizontal, Studio.inset)
        .padding(.top, 6)
    }

    private var exercise: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(workout.exercise.recordName)
                .font(Studio.Fonts.title)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("live-training-exercise")
            details.font(Studio.Fonts.control)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var details: some View {
        let status = HStack(spacing: 5) {
            Circle().fill(connected && workout.phase == .training ? Studio.success : Studio.accent)
                .frame(width: 7, height: 7)
            Text(connected ? workout.phase.title : live.connection.title)
                .accessibilityIdentifier("live-training-status")
        }
        let detail = Group {
            if workout.exercise.equipment == .bodyweight {
                Text(workout.liveExerciseDetail)
                    .accessibilityIdentifier("live-training-bodyweight")
            } else {
                Label(workout.liveExerciseDetail, systemImage: "dumbbell.fill")
                    .monospacedDigit()
                    .accessibilityIdentifier("live-training-weight")
            }
        }
        let stacked = VStack(alignment: .leading, spacing: 6) {
            status
            detail
        }
        if typeSize.isAccessibilitySize {
            stacked
        } else {
            // Measure the full value and unit before the header makes room for a spoken count.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    status.fixedSize()
                    detail.fixedSize()
                }
                stacked
            }
        }
    }
}

struct LiveTrainingRoom: View {
    let trainingExercise: ExerciseType?

    // The seated and lying poses use a higher floor in the square camera.
    private var raisedFloor: Bool {
        switch trainingExercise {
        case .benchPress, .crunch, .russianTwist: true
        default: false
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            let lift = raisedFloor ? height * 0.15 : 0
            ZStack(alignment: .bottom) {
                Image(decorative: "TrainingRoom")
                    .resizable()
                    .frame(width: width * 1.16, height: height * 0.96)
                    .frame(width: width, height: height * 0.96 - lift, alignment: .bottomTrailing)
                    .clipped()
                    .overlay {
                        LinearGradient(stops: [
                            .init(color: Studio.background, location: 0),
                            .init(color: Studio.background.opacity(0.04), location: 0.29),
                            .init(color: Studio.background.opacity(0.08), location: 0.72),
                            .init(color: Studio.background, location: 1)
                        ], startPoint: .top, endPoint: .bottom)
                    }
                    .frame(height: height, alignment: .top)
                Ellipse()
                    .fill(Studio.accent.opacity(0.08))
                    .overlay(Ellipse().stroke(Studio.accent.opacity(0.25), lineWidth: 1))
                    .frame(width: raisedFloor ? min(width * 0.96, height) : min(width * 0.84, height * 0.78),
                           height: height * (raisedFloor ? 0.19 : 0.13))
                    .padding(.bottom, height * 0.02 + lift)
            }
        }
        .allowsHitTesting(false)
    }
}
#endif
