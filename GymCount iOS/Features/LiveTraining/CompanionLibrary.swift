import SwiftUI

// Use the app's environment store, including isolated UI-test suites. Hiding a
// companion keeps the choice, so showing it again restores the same character.
struct CompanionPreferences: DynamicProperty {
    @AppStorage("training.companion.character") var character = CompanionCharacter.lili
    @AppStorage("training.companion.visible") var isShown = true
}

extension CompanionCharacter {
    func name(in bundle: Bundle = .main) -> String {
        switch self {
        case .lili: String(localized: "栗栗", bundle: bundle)
        case .xinglan: String(localized: "星澜", bundle: bundle)
        }
    }

    func previewTitle(in bundle: Bundle = .main) -> String {
        switch self {
        case .lili: String(localized: "预览栗栗", bundle: bundle)
        case .xinglan: String(localized: "预览星澜", bundle: bundle)
        }
    }
}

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
        .navigationTitle("宠物库")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
    }

    @ViewBuilder private var visibility: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 10) {
                Text("显示宠物").font(Studio.Fonts.control).foregroundStyle(Studio.ink)
                    .fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
                Toggle("显示宠物", isOn: preferences.$isShown)
                    .labelsHidden().accessibilityIdentifier("companion-visible")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Toggle(isOn: preferences.$isShown) {
                Label("显示宠物", systemImage: "pawprint.fill")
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

// Reject vertical movement before recognition. The enclosing ScrollView must
// still be usable when a drag begins on the model, especially at large type.
private struct CompanionRotation: UIViewRepresentable {
    @Binding var angle: Double

    func makeCoordinator() -> Coordinator { Coordinator(angle: $angle) }
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let coordinator = context.coordinator
        let pan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.turn(_:)))
        pan.delegate = coordinator
        pan.maximumNumberOfTouches = 1
        view.addGestureRecognizer(pan)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) { context.coordinator.angle = $angle }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var angle: Binding<Double>
        init(angle: Binding<Double>) { self.angle = angle }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let movement = pan.velocity(in: pan.view)
            return abs(movement.x) > abs(movement.y)
        }

        @objc func turn(_ pan: UIPanGestureRecognizer) {
            let dx = pan.translation(in: pan.view).x
            angle.wrappedValue = (angle.wrappedValue + Double(dx)/84).truncatingRemainder(dividingBy: 2 * .pi)
            pan.setTranslation(.zero, in: pan.view)
        }
    }
}

private struct CompanionSky: View {
    let star: Bool

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height, unit = min(w,h)
            let center = CGPoint(x: w/2, y: h/2)
            let navy = Color(red: 0.076, green: 0.103, blue: 0.177)
            let light = star ? Color(red: 0.34, green: 0.91, blue: 1) : Color(red: 1, green: 0.77, blue: 0.44)
            let haze = star ? Color(red: 0.14, green: 0.33, blue: 0.55) : Color(red: 0.42, green: 0.29, blue: 0.34)
            let chart = Color(red: 1, green: 0.88, blue: 0.61)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                Gradient(colors: [light.opacity(0.6),haze,navy]), center: center, startRadius: 0, endRadius: unit*0.58))
            func orbit(_ radius: CGFloat, _ angle: CGFloat) -> CGPoint {
                CGPoint(x: center.x + radius*cos(angle), y: center.y + radius*sin(angle))
            }
            func sparkle(_ point: CGPoint, _ r: CGFloat, _ color: Color) {
                var path = Path()
                for i in 0..<8 {
                    let a = CGFloat(i) * .pi / 4
                    let d = i.isMultiple(of: 2) ? r : r*0.25
                    let p = CGPoint(x: point.x + d*cos(a), y: point.y + 1.36*d*sin(a))
                    if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                path.closeSubpath()
                context.fill(path, with: .color(color))
            }
            for i in 0..<86 {
                let x = CGFloat(i*131 % 97)/97, y = CGFloat((i*i*29+i*17) % 109)/109
                let p = CGPoint(x: x*w, y: y*h)
                if i % 11 == 0 { sparkle(p, 3, .white.opacity(0.8)) }
                else { context.fill(Path(ellipseIn: CGRect(origin: p, size: CGSize(width: 1.8, height: 1.8))),
                                    with: .color(.white.opacity(0.52))) }
            }
            for u in [0.334,0.35,0.406] {
                let r = unit*u
                let ring = Path(ellipseIn: CGRect(x: center.x-r, y: center.y-r, width: 2*r, height: 2*r))
                context.stroke(ring, with: .color(chart.opacity(u == 0.35 ? 0.53 : 0.25)), lineWidth: 0.8)
            }
            for i in 0..<72 {
                let angle = CGFloat(i) * .pi / 36
                let major = i % 6 == 0
                var tick = Path()
                tick.move(to: orbit(unit*0.351,angle))
                tick.addLine(to: orbit(unit*(major ? 0.385 : 0.363),angle))
                context.stroke(tick, with: .color(chart.opacity(0.57)), lineWidth: 0.8)
                if major { sparkle(orbit(unit*0.406,angle),i % 18 == 0 ? 5 : 2.8, chart) }
            }
            let y = center.y+unit*0.431
            let floor = CGRect(x: center.x-0.325*unit, y: y-0.042*unit, width: 0.65*unit, height: 0.084*unit)
            context.fill(Path(ellipseIn: floor), with: .linearGradient(Gradient(colors: [light.opacity(0.35),navy]),
                                                                      startPoint: center, endPoint: CGPoint(x: w/2,y: h)))
            for inset in [0.0,0.045] {
                context.stroke(Path(ellipseIn: floor.insetBy(dx: unit*inset,dy: unit*inset*0.115)),
                               with: .color(light.opacity(0.62)), lineWidth: 0.9)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
