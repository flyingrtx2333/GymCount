import MetalKit
import SwiftUI

/// The training, records and settings pages have short animations independent of the
/// workout clock and Watch motion.
struct CompanionGreetingModel: View {
    let character: CompanionCharacter
    let resting: Bool
    let request: Int
    let active: Bool
    var activity: CompanionPose.Portrait = .standard
    var social: CompanionScene?
    var hitMap: CompanionTouchMap?
    var offer: CompanionHomeVoice?
    @Environment(\.companionSpeaker) private var speaker
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = true
    @State private var renderer: CompanionRenderer?

    private var onScreen: Bool { active && visible && scenePhase == .active }
    private var canPlay: Bool { onScreen && !reduceMotion }
    private var pendingGreeting: CompanionHomeVoice? {
        onScreen && renderer?.character == character ? offer : nil
    }

    var body: some View {
        Group {
            if #available(iOS 18, *) {
                portrait.onScrollVisibilityChange(threshold: 0.1) { visible = $0 }
            } else {
                portrait
            }
        }
        .task(id: pendingGreeting) {
            guard let offer = pendingGreeting else { return }
            // Don't speak while scrolling past the card or navigating to a workout.
            do { try await Task.sleep(for: .milliseconds(650)) } catch { return }
            speaker?.greet(offer)
        }
        .task(id: character) {
            let selected = await CompanionAssets.load(character)
            if !Task.isCancelled { renderer = selected }
        }
    }

    @ViewBuilder private var portrait: some View {
        if let renderer, renderer.character == character {
            CompanionViewport(renderer: renderer, playing: canPlay,
                              content: .greeting(resting: resting, request: request, portrait: activity),
                              visible: onScreen, social: social, hitMap: hitMap)
        } else {
            let poster = switch activity {
            case .goal: "-goal"
            case .writing: "-writing"
            case .standard, .response: resting ? "-rest" : "-idle"
            }
            Image(character.assetPrefix + poster).resizable().scaledToFit()
        }
    }
}
