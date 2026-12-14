import SwiftUI

struct CompanionLibrary: View {
    var preferences = CompanionPreferences()
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var mode = CompanionPose.Preview.wave
    @State private var rotation = 0.0
    @State private var replay = 0

    private var selected: CompanionCharacter { preferences.character }
    private static let navy = Color(red: 0.076, green: 0.103, blue: 0.177)
    private var gold: Color { Color(red: 1, green: 0.886, blue: 0.647) }

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(spacing: 16) {
                    stage(height: min(440, max(285, viewport.size.height - 314)))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 230 : 132),
                                                 spacing: 12)], spacing: 12) {
                        ForEach(CompanionCharacter.allCases, id: \.self) { option in
                            card(option)
                        }
                    }
                    visibility
                        .tint(Studio.accent)
                        .padding(.horizontal, 16).padding(.vertical, 13)
                        .background(Studio.surface, in: RoundedRectangle(cornerRadius: 17))
                }
                .padding(Studio.inset)
                .frame(maxWidth: 570)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Studio.background)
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
                CompanionShowcase(character: selected, mode: mode, orbit: Float(rotation))
                    .aspectRatio(1, contentMode: .fit)
                    .overlay(alignment: .bottom) {
                        if mode == .closeup {
                            LinearGradient(colors: [.clear, Self.navy], startPoint: .top, endPoint: .bottom)
                                .frame(height: height * 0.14)
                                .allowsHitTesting(false)
                        }
                    }
                    .id(replay)
                    .accessibilityHidden(true)
            }
            .frame(height: height)
            .contentShape(Rectangle())
            .overlay { CompanionRotation(angle: $rotation) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(selected.name()))
            .accessibilityHint("拖动旋转")
            .accessibilityValue(Text(verbatim: "\(Int((rotation * 180 / .pi).rounded()))°"))
            .accessibilityIdentifier("companion-showcase")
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
            controls {
                modeButton(.wave, "问候", "hand.wave.fill")
                modeButton(.closeup, "特写", "person.crop.square")
                modeButton(.curl, "跟练", "dumbbell.fill")
            }
            .padding(4)
            .background(.black.opacity(0.26), in: RoundedRectangle(cornerRadius: 26))
            .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(.white.opacity(0.14)))
            .padding(.horizontal, large ? 12 : 20).padding(.bottom, 15)
        }
        .background(Self.navy)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func modeButton(_ choice: CompanionPose.Preview, _ title: LocalizedStringKey, _ symbol: String) -> some View {
        let active = choice == mode
        return Button {
            mode = choice
            rotation = 0
            replay += 1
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

    private func card(_ character: CompanionCharacter) -> some View {
        let active = character == selected
        let star = character == .xinglan
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button {
            if !active { rotation = 0; replay += 1 }
            preferences.character = character
            preferences.isShown = true
        } label: {
            VStack(spacing: 0) {
                ZStack(alignment: .top) {
                    let colors: [Color] = star
                        ? [Color(red: 0.51, green: 0.65, blue: 0.85), Color(red: 0.63, green: 0.89, blue: 0.94)]
                        : [Color(red: 0.98, green: 0.81, blue: 0.61), Color(red: 0.98, green: 0.91, blue: 0.77)]
                    LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    Circle().fill(.white.opacity(0.22)).frame(width: 131, height: 131).padding(.top, 14)
                    Image(decorative: character.assetPrefix + "-portrait")
                        .resizable().scaledToFit().frame(maxWidth: 154).frame(height: 154, alignment: .top)
                }
                .frame(height: 108, alignment: .top).clipShape(Rectangle())
                HStack {
                    Text(character.name()).font(Studio.Fonts.control).foregroundStyle(Studio.ink)
                    Spacer(minLength: 4)
                    Image(systemName: active ? "checkmark.circle.fill" : "circle")
                        .font(.title3).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(active ? Studio.accent : Studio.muted.opacity(0.52))
                }
                .padding(.horizontal, 14).padding(.vertical, 11)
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
