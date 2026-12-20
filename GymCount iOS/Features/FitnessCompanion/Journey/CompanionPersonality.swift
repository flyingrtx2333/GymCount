import Foundation

struct CompanionPersonality {
    let character: CompanionCharacter
    var bond: CompanionBond = .meeting
    var bundle: Bundle = .main

    // The event stays factual. Personality controls the response, not the record.
    private enum GreetingStyle { case calm, attentive, playful, delighted, reunion }

    private func style(_ cue: CompanionDialogueEngine.Cue) -> GreetingStyle {
        if cue.celebrates { return .delighted }
        switch cue.scene {
        case .back, .week, .long: return .reunion
        case .rest, .pause, .partial: return .calm
        case .origin, .recall, .lastTotal, .familiarExercise: return .attentive
        default: return character == .feiyu || bond >= .close ? .playful : .attentive
        }
    }

    func gesture(for cue: CompanionDialogueEngine.Cue, tapped: Bool) -> CompanionGesture {
        let feeling = style(cue)
        if feeling == .calm { return .nod }
        switch character {
        case .xinglan:
            if cue.scene == .complete { return .highFive }
            if tapped && bond >= .longtime { return .victory }
            if bond >= .close && (feeling == .reunion || cue.scene == .origin || tapped) { return .heart }
            if feeling == .delighted {
                if bond >= .trusted { return .heart }
                return bond >= .inSync ? .highFive : .nod
            }
            if bond >= .trusted && feeling == .playful { return .victory }
            return bond >= .familiar ? .nod : .wave
        case .feiyu:
            // These lines can explicitly invite a high five, including the first session.
            switch cue.scene {
            case .first, .finish, .logged, .reply, .rhythm, .week: return .highFive
            case .milestone where cue.number != bond.rawValue: return .highFive
            default: break
            }
            if tapped && bond >= .inSync { return .highFive }
            if feeling == .delighted {
                if bond >= .close && cue.scene == .milestone { return .victory }
                return .fistPump
            }
            if feeling == .reunion { return bond >= .trusted ? .heart : .highFive }
            if bond >= .close { return .victory }
            return bond >= .familiar || tapped ? .highFive : .wave
        }
    }

    // Seven contextual lines per stage, interleaved with the existing variations.
    enum StageLine: Int, CaseIterable {
        case arrival, daily, reply, training, pause, rest, reunion
    }

    private func stageLine(for cue: CompanionDialogueEngine.Cue, turn: Int) -> StageLine? {
        if cue.scene == .milestone && cue.number == bond.rawValue { return .arrival }
        if cue.scene == .daily && turn.isMultiple(of: 2) { return .daily }
        if cue.scene == .reply && turn.isMultiple(of: 2) { return .reply }
        if !turn.isMultiple(of: 3) { return nil }
        switch cue.scene {
        case .start: return .training
        case .pause: return .pause
        case .rest: return .rest
        case .back, .week, .long: return .reunion
        default: return nil
        }
    }

    func reply(to touch: CompanionTouch, turn: Int) -> String {
        let key = character.rawValue + ".touch." + touch.rawValue
        let lines = bundle.localizedString(forKey: key, value: nil, table: "Companion").components(separatedBy: "|")
        return lines[turn % lines.count]
    }

    func line(_ cue: CompanionDialogueEngine.Cue, turn: Int) -> String {
        func lines(_ name: String) -> [String] {
            let key = character.rawValue + "." + name
            let value = bundle.localizedString(forKey: key, value: nil, table: "Companion")
            return value.components(separatedBy: "|")
        }
        let raw: String
        if bond != .meeting, let slot = stageLine(for: cue, turn: turn) {
            let options = lines("bond\(bond.rawValue)")
            if options.count == StageLine.allCases.count { raw = options[slot.rawValue] }
            else { raw = lines(cue.scene.rawValue)[0] }
        } else {
            let options = lines(cue.scene.rawValue)
            raw = options[turn % options.count]
        }
        return raw.replacingOccurrences(of: "{e}", with: cue.exercise?.recordName ?? "")
            .replacingOccurrences(of: "{n}", with: "\(cue.number)")
            .replacingOccurrences(of: "{a}", with: "\(cue.previous)")
            .replacingOccurrences(of: "{b}", with: "\(cue.current)")
    }
}
