import SwiftUI

// One label per height band keeps both sides clear of the silhouette.
struct MuscleCalloutOverlay: View {
    let anchors: [MuscleMapRegion: ProjectedMuscleAnchor]
    let activity: RecordMuscleActivity
    let selection: MuscleMapRegion?
    let onSelect: (MuscleMapRegion?) -> Void

    private struct Callout: Identifiable {
        let id: MuscleMapRegion
        let anchor: CGPoint
        let radius: CGFloat
        var end: CGPoint
        let left: Bool
        let color: Color
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let items = callouts(in: size)
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    for item in items {
                        let dx = item.end.x - item.anchor.x
                        var line = Path()
                        line.move(to: item.anchor)
                        line.addLine(to: CGPoint(x: item.anchor.x + min(18, abs(dx) * 0.48) * (item.left ? -1 : 1),
                                                 y: item.end.y))
                        line.addLine(to: item.end)
                        let focused = item.id == selection
                        let ink = focused ? MuscleHeatPalette.focus : Studio.ink.opacity(selection == nil ? 0.82 : 0.42)
                        if focused {
                            context.stroke(line, with: .color(Studio.background.opacity(0.84)), lineWidth: 3.5)
                        }
                        context.stroke(line, with: .color(ink), lineWidth: focused ? 1.8 : 0.75)
                        let dot = Path(ellipseIn: CGRect(x: item.anchor.x - item.radius, y: item.anchor.y - item.radius,
                                                        width: 2 * item.radius, height: 2 * item.radius))
                        context.fill(dot, with: .color(focused ? MuscleHeatPalette.focus : item.color))
                        context.stroke(dot, with: .color(.white), lineWidth: ProjectedMuscleAnchor.stroke)
                    }
                }
                .allowsHitTesting(false)
                ForEach(items) { item in
                    let width = (item.left ? item.end.x : size.width - item.end.x) - 12
                    Button { onSelect(item.id) } label: {
                        Group {
                            if selection == item.id {
                                ViewThatFits(in: .horizontal) {
                                    Text(item.id.title).fixedSize()
                                    Text(item.id.title).font(.system(size: 11, weight: .bold)).fixedSize()
                                    Text(item.id.calloutTitle).fixedSize()
                                    Text(item.id.calloutTitle).font(.system(size: 11, weight: .bold))
                                        .lineLimit(2).multilineTextAlignment(.center)
                                }
                                .font(.system(size: 13, weight: .bold))
                                .padding(.horizontal, 4).padding(.vertical, 3)
                                .foregroundStyle(MuscleHeatPalette.focus)
                                .background(MuscleHeatPalette.gold.opacity(0.20), in: RoundedRectangle(cornerRadius: 8))
                            } else {
                                Text(item.id.calloutTitle)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Studio.ink.opacity(selection == nil ? 1 : 0.58))
                            }
                        }
                        .lineLimit(1).minimumScaleFactor(0.65)
                        .frame(width: width, height: 44, alignment: item.left ? .trailing : .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioRowPressStyle())
                    .position(x: item.end.x + (width / 2 + 5) * (item.left ? -1 : 1), y: item.end.y)
                    .accessibilityHidden(true)
                }
            }
        }
    }

    private func callouts(in size: CGSize) -> [Callout] {
        guard size.width > 240, !anchors.isEmpty else { return [] }
        let regions = anchors.keys.sorted { (anchors[$0]?.point.y ?? 0) < (anchors[$1]?.point.y ?? 0) }
        var items: [Callout] = regions.enumerated().compactMap { index, region in
            guard let pair = anchors[region] else { return nil }
            let left = pair.left
            let point = pair.point
            let margin = left ? point.x : size.width - point.x
            let inset = min(size.width * 0.29, margin - 16, size.width / 2 - size.height * 0.198)
            guard inset >= 48 else { return nil }
            // Route the gluteal leader below the hand.
            let offset: CGFloat = region == .gluteusMaximus ? size.height * 0.105 : [-14, 0, 14][index]
            let end = CGPoint(x: left ? inset : size.width - inset, y: max(55, point.y + offset))
            let color = activity.regions[region].map {
                Color(uiColor: Studio.uiColor(MuscleHeatPalette.color(for: $0, maximum: activity.maximum)))
            } ?? Studio.muted
            return Callout(id: region, anchor: point, radius: pair.radius, end: end, left: left, color: color)
        }
        // Mirrored pins can put adjacent labels on one side. Stack by the
        // projected height so their leaders and 44-point targets stay apart.
        for left in [true, false] {
            let order = items.indices.filter { items[$0].left == left }.sorted { items[$0].anchor.y < items[$1].anchor.y }
            var top: CGFloat = 55
            for index in order {
                items[index].end.y = max(top, items[index].end.y)
                top = items[index].end.y + Studio.controlHeight
            }
        }
        return items
    }
}
