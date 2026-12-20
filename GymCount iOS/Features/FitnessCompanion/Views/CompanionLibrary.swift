import SwiftUI

struct CompanionLibrary: View {
    private enum Mode: String { case wave, closeup, workout }

    var preferences = CompanionPreferences()
    @Environment(\.companionSpeaker) private var speaker
    @EnvironmentObject private var journey: CompanionMemoryStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var mode = Mode.wave
    @State private var exercise = CompanionPose.Move.curl
    @State private var rotation = 0.0
    @State private var replay = 0
    @State private var hitMap = CompanionTouchMap()
    @State private var contact: CompanionTouch?
    @State private var request = 0
    @State private var reply: String?

    private var social: CompanionScene? {
        guard mode != .workout else { return nil }
        let engine = journey.dialogue
        return CompanionScene(character: selected, bond: journey.insights.bond,
                              feeling: engine.feeling(for: engine.greeting(.daily)),
                              request: request, touch: contact)
    }

    private func respond(_ point: CGPoint, _ size: CGSize) {
        let side = min(size.width, size.height)
        let origin = CGPoint(x: (size.width - side) / 2, y: (size.height - side) / 2)
        guard mode != .workout, let hit = hitMap.touch(at: point, side: side, origin: origin) else { return }
        react(to: hit)
    }

    private func react(to hit: CompanionTouch) {
        contact = hit
        let line = CompanionPersonality(character: selected, bond: journey.insights.bond)
            .touchLine(hit, turn: request)
        reply = line.text
        speaker?.respond(line.id)
        request += 1
    }

    private func resetInteraction() {
        contact = nil
        request = 0
        reply = nil
        hitMap = CompanionTouchMap()
    }

    private var stageValue: String {
        let angle = "\(Int((rotation * 180 / .pi).rounded()))°"
        return reply.map { angle + " · " + $0 } ?? angle
    }

    private var selected: CompanionCharacter { preferences.character }
    private var preview: CompanionPose.Preview {
        switch mode {
        case .wave: .wave
        case .closeup: .closeup
        case .workout: .workout(exercise)
        }
    }
    private static let navy = Color(red: 0.076, green: 0.103, blue: 0.177)
    private var gold: Color { Color(red: 1, green: 0.886, blue: 0.647) }

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(spacing: 16) {
                    stage(height: min(440, max(285, viewport.size.height - (journey.error == nil ? 350 : 314))))
                    LazyVGrid(columns: cards, spacing: 12) {
                        ForEach(CompanionCharacter.allCases, id: \.self) { option in
                            card(option)
                        }
                    }
                    visibility
                        .tint(Studio.accent)
                        .padding(.horizontal, 16).padding(.vertical, 13)
                        .background(Studio.surface, in: RoundedRectangle(cornerRadius: 17))
                    if let error = journey.error {
                        HStack {
                            Text(error).font(Studio.Fonts.body).foregroundStyle(Studio.warning)
                            Button(String(localized: "重试")) { journey.retry(visible: preferences.isShown) }
                                .buttonStyle(StudioSecondaryButton())
                        }
                    }
                }
                .padding(Studio.inset)
                .frame(maxWidth: 570)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Studio.background)
        .onChange(of: selected) { _, _ in resetInteraction() }
        .onChange(of: mode) { _, _ in resetInteraction(); speaker?.stop() }
        .onChange(of: preferences.isShown) { _, visible in if !visible { speaker?.stop() } }
        .onDisappear { speaker?.stop() }
        .task(id: request) {
            guard reply != nil else { return }
            try? await Task.sleep(for: .seconds(2.8))
            if !Task.isCancelled { reply = nil }
        }
        .navigationTitle("健身伴侣")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
    }

    @ViewBuilder private var visibility: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 10) {
                Text("显示健身伴侣").font(Studio.Fonts.control).foregroundStyle(Studio.ink)
                    .fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
                Toggle("显示健身伴侣", isOn: preferences.$isShown)
                    .labelsHidden().accessibilityIdentifier("companion-visible")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Toggle(isOn: preferences.$isShown) {
                Label("显示健身伴侣", systemImage: "figure.strengthtraining.traditional")
                    .foregroundStyle(Studio.ink).font(Studio.Fonts.control)
            }
            .accessibilityIdentifier("companion-visible")
        }
    }

    private func stage(height: CGFloat) -> some View {
        let large = typeSize.isAccessibilitySize
        let controls = large ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 5))
        return VStack(spacing: 0) {
            if large {
                Text(selected.name()).font(Studio.Fonts.section).foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16).padding(.horizontal, 14).accessibilityHidden(true)
            }
            ZStack {
                CompanionSky(star: selected == .xinglan)
                CompanionShowcase(character: selected, mode: preview, orbit: Float(rotation), replay: replay,
                                  social: social, hitMap: hitMap)
                    .aspectRatio(1, contentMode: .fit)
                    .mask {
                        if mode == .closeup {
                            // On short screens the square viewport ends inside
                            // the stage. Blend the cropped sleeves into the sky.
                            LinearGradient(stops: [
                                .init(color: .clear, location: 0), .init(color: .white, location: 0.11),
                                .init(color: .white, location: 0.89), .init(color: .clear, location: 1)
                            ], startPoint: .leading, endPoint: .trailing)
                            .mask {
                                LinearGradient(stops: [
                                    .init(color: .white, location: 0.83), .init(color: .clear, location: 1)
                                ], startPoint: .top, endPoint: .bottom)
                            }
                        } else {
                            Rectangle().fill(.white)
                        }
                    }
                    .accessibilityHidden(true)
            }
            .frame(height: mode == .workout ? height - 48 : height)
            .contentShape(Rectangle())
            .overlay { CompanionRotation(angle: $rotation, tap: respond) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(selected.name()))
            .accessibilityHint("拖动旋转")
            .accessibilityValue(Text(verbatim: stageValue))
            .accessibilityIdentifier("companion-showcase")
            .accessibilityActions {
                if mode != .workout {
                    Button(selected.greetingHint) { react(to: .head) }
                }
            }
            .accessibilityAdjustableAction { rotation += $0 == .increment ? .pi/6 : -.pi/6 }
            .overlay(alignment: .topLeading) {
                if !large {
                    Text(selected.name()).font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.65)
                        .frame(maxWidth: 101, alignment: .leading)
                        .padding(.leading, 19).padding(.top, 17).accessibilityHidden(true)
                }
            }
            .overlay(alignment: .topTrailing) {
                if !reduced || rotation != 0 {
                    Button {
                        rotation = 0
                        resetInteraction()
                        replay += 1
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44)
                            .foregroundStyle(.white).background(.white.opacity(0.13), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("重播动作")
                    .accessibilityIdentifier("companion-replay")
                    .padding(12)
                }
            }
            if mode == .workout {
                exerciseSelector
                    .padding(.horizontal, large ? 12 : 20)
                    .padding(.bottom, 4)
                    .onChange(of: exercise) { _, _ in rotation = 0 }
            }
            controls {
                modeButton(.wave, "问候", "hand.wave.fill")
                modeButton(.closeup, "特写", "person.crop.square")
                modeButton(.workout, "跟练", "dumbbell.fill")
            }
            .padding(4)
            .background(.black.opacity(0.26), in: RoundedRectangle(cornerRadius: 26))
            .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(.white.opacity(0.14)))
            .padding(.horizontal, large ? 12 : 20).padding(.bottom, 15)
            if journey.error == nil || reply != nil {
                ZStack {
                    if journey.error == nil {
                        bondSummary.opacity(reply == nil ? 1 : 0)
                    }
                    if let reply {
                        Text(reply)
                            .font(Studio.Fonts.section).foregroundStyle(gold)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityHidden(true) // Also read with the stage value.
                    }
                }
                .animation(RecordMotion.press(reduced: reduced), value: reply)
                .padding(.horizontal, large ? Studio.inset : 24)
                .padding(.bottom, 17)
            }
        }
        .background(Self.navy)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private var bondSummary: some View {
        let bond = journey.insights.bond
        let days = journey.insights.days
        let title: LocalizedStringKey = switch bond {
        case .meeting: "初识"
        case .familiar: "熟悉"
        case .inSync: "默契"
        case .close: "亲近"
        case .trusted: "信赖"
        case .longtime: "陪伴"
        }
        let hearts = HStack(spacing: 3) {
            ForEach(CompanionBond.allCases, id: \.rawValue) { stage in
                Image(systemName: stage <= bond ? "heart.fill" : "heart")
                    .foregroundStyle(stage <= bond ? gold : .white.opacity(0.55))
            }
        }
        .font(.caption)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityHidden(true)
        let label = Text(title).font(.subheadline.bold()).foregroundStyle(gold)
        let duration = days == 1 ? Text("一起练了 1 天") : Text("一起练了 \(days) 天")
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                label
                hearts
                Spacer(minLength: 0)
                duration
            }
            VStack(spacing: 6) {
                label
                hearts
                duration
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline)
        .foregroundStyle(.white)
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("亲密度"))
        .accessibilityValue(Text("\(Text(title)) · \(duration)"))
        .accessibilityIdentifier("companion-bond")
    }

    private var exerciseSelector: some View {
        HStack(spacing: 4) {
            stepButton(forward: false)
            Menu {
                Picker("选择动作", selection: $exercise) {
                    ForEach(CompanionPose.Preview.exercises, id: \.self) { move in
                        Text(LocalizedStringKey(move.rawValue)).tag(move)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                HStack(spacing: 6) {
                    Text(LocalizedStringKey(exercise.rawValue))
                        .font(Studio.Fonts.section)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.down")
                        .font(Studio.Fonts.control).foregroundStyle(gold)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }
            .menuOrder(.fixed)
            .accessibilityLabel("选择动作")
            .accessibilityValue(Text(LocalizedStringKey(exercise.rawValue)))
            .accessibilityIdentifier("companion-exercise")
            stepButton(forward: true)
        }
        .foregroundStyle(.white)
    }

    private func stepButton(forward: Bool) -> some View {
        Button {
            let moves = CompanionPose.Preview.exercises
            guard let index = moves.firstIndex(of: exercise) else { return }
            exercise = moves[(index + (forward ? 1 : moves.count - 1)) % moves.count]
        } label: {
            Image(systemName: forward ? "chevron.forward" : "chevron.backward")
                .font(Studio.Fonts.section)
                .frame(width: 32, height: 32)
                .background(.white.opacity(0.10), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(forward ? Text("下一个动作") : Text("上一个动作"))
        .accessibilityIdentifier(forward ? "companion-next" : "companion-previous")
    }

    private func modeButton(_ choice: Mode, _ title: LocalizedStringKey, _ symbol: String) -> some View {
        let active = choice == mode
        return Button {
            if mode == choice {
                resetInteraction()
                replay += 1
            }
            mode = choice
            rotation = 0
        } label: {
            Group {
                if typeSize.isAccessibilitySize {
                    Text(title)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ViewThatFits(in: .horizontal) {
                        Label(title, systemImage: symbol).fixedSize()
                        Text(title).lineLimit(1).minimumScaleFactor(0.75)
                    }
                }
            }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(active ? Color(red: 0.14, green: 0.14, blue: 0.22) : .white)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(active ? gold : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("companion-mode-\(choice.rawValue)")
    }

    private var cards: [GridItem] {
        let count = typeSize.isAccessibilitySize ? 1 : CompanionCharacter.allCases.count
        return Array(repeating: GridItem(.flexible(), spacing: 10), count: count)
    }

    private func card(_ character: CompanionCharacter) -> some View {
        let active = character == selected
        let colors: [Color] = switch character {
        case .feiyu: [Color(red: 1, green: 0.71, blue: 0.55), Color(red: 1, green: 0.92, blue: 0.76)]
        case .xinglan: [Color(red: 0.51, green: 0.65, blue: 0.85), Color(red: 0.63, green: 0.89, blue: 0.94)]
        }
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button {
            if !active && mode != .workout { rotation = 0 }
            preferences.character = character
            preferences.isShown = true
            speaker?.play(character.rawValue + ".welcome")
        } label: {
            VStack(spacing: 0) {
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(height: 106)
                    .overlay(alignment: .top) {
                        Circle().fill(.white.opacity(0.22)).frame(width: 131, height: 131).padding(.top, 14)
                        Image(decorative: character.assetPrefix + "-portrait")
                            .resizable().scaledToFit().frame(width: 148, height: 148)
                    }
                    .clipped()
                HStack(spacing: 2) {
                    Text(character.name()).font(Studio.Fonts.control).foregroundStyle(Studio.ink)
                        .lineLimit(1).minimumScaleFactor(0.79)
                    Spacer(minLength: 4)
                    Image(systemName: active ? "checkmark.circle.fill" : "circle")
                        .font(.title3).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(active ? Studio.accent : Studio.muted.opacity(0.52))
                }
                .padding(.horizontal, 9).padding(.vertical, 11)
            }
            .background(Studio.surface).clipShape(shape)
            .overlay(shape.strokeBorder(active ? Studio.accent : Studio.line, lineWidth: active ? 2.2 : Studio.hairline))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(character.name()))
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("companion-option-\(character.rawValue)")
    }
}
