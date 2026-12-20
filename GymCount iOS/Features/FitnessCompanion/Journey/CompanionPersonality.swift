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

    struct Line {
        let id: String
        let text: String
    }

    enum SetResponse: String, CaseIterable {
        case more, same, moreFive, sameFive
    }

    func setLine(_ response: SetResponse) -> Line {
        let key = character.rawValue + ".break." + response.rawValue
        return Line(id: key, text: bundle.localizedString(forKey: key, value: nil, table: "Companion"))
    }

    private func pick(_ name: String, turn: Int) -> Line {
        let key = character.rawValue + "." + name
        let options = bundle.localizedString(forKey: key, value: nil, table: "Companion").components(separatedBy: "|")
        let index = turn % options.count
        return Line(id: "\(key).\(index)", text: options[index])
    }

    func touchLine(_ touch: CompanionTouch, turn: Int) -> Line {
        pick("touch." + touch.rawValue, turn: turn)
    }

    func reply(to touch: CompanionTouch, turn: Int) -> String {
        touchLine(touch, turn: turn).text
    }

    func dialogueLine(_ cue: CompanionDialogueEngine.Cue, turn: Int) -> Line {
        let selected: Line
        if bond != .meeting, let slot = stageLine(for: cue, turn: turn) {
            selected = pick("bond\(bond.rawValue)", turn: slot.rawValue)
        } else {
            selected = pick(cue.scene.rawValue, turn: turn)
        }
        let text = selected.text.replacingOccurrences(of: "{e}", with: cue.exercise?.recordName ?? "")
            .replacingOccurrences(of: "{n}", with: "\(cue.number)")
            .replacingOccurrences(of: "{a}", with: "\(cue.previous)")
            .replacingOccurrences(of: "{b}", with: "\(cue.current)")
        return Line(id: selected.id, text: text)
    }

    func line(_ cue: CompanionDialogueEngine.Cue, turn: Int) -> String {
        dialogueLine(cue, turn: turn).text
    }
}
