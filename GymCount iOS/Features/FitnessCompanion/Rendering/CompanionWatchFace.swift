import CoreText
import Metal
#if os(macOS)
import AppKit
private typealias DialFont = NSFont
#else
import UIKit
private typealias DialFont = UIFont
#endif

/// Read-only miniature of WholeWorkoutView on the 41 mm display.
/// Keep the cache per viewport so a demo can never overwrite a live set.
struct CompanionWatchFace: Equatable {
    var exercise = "bicep_curl"
    var group = 2
    var count = 5
    var total = 13
    var weight: Double? = 10
    var manual = false
    var paused = false

    static let preview = Self()

    struct Cache {
        private var snapshot: CompanionWatchFace?
        private var minute: Int?
        private var texture: MTLTexture?

        mutating func display(_ value: CompanionWatchFace, at date: Date,
                              queue: MTLCommandQueue) -> MTLTexture? {
            let stamp = Int(date.timeIntervalSince1970 / 60)
            if snapshot != value || minute != stamp || texture?.device !== queue.device {
                let clock = date.formatted(.dateTime.hour().minute())
                // A queued frame may still be sampling the previous texture.
                texture = value.makeTexture(clock: clock, queue: queue)
                snapshot = value
                minute = stamp
            }
            return texture
        }
    }

    func makeTexture(clock: String, queue: MTLCommandQueue) -> MTLTexture? {
        let width = 176, height = 215
        let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let canvas = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                     bytesPerRow: width*4, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: info), let pixels = canvas.data else { return nil }
        draw(in: canvas, clock: clock)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
            width: width, height: height, mipmapped: true)
        descriptor.usage = .shaderRead
        descriptor.storageMode = .shared
        guard let texture = queue.device.makeTexture(descriptor: descriptor),
              let command = queue.makeCommandBuffer(),
              let encoder = command.makeBlitCommandEncoder() else { return nil }
        texture.replace(region: MTLRegionMake2D(0,0,width,height), mipmapLevel: 0,
                        withBytes: pixels, bytesPerRow: canvas.bytesPerRow)
        encoder.generateMipmaps(for: texture)
        encoder.endEncoding()
        command.commit()
        return texture
    }

    private func draw(in c: CGContext, clock: String) {
        let ink = CGColor(red: 244/255, green: 241/255, blue: 232/255, alpha: 1)
        let muted = CGColor(red: 171/255, green: 169/255, blue: 159/255, alpha: 1)
        let accent = CGColor(red: 0.95, green: 0.78, blue: 0.47, alpha: 1)
        let red = CGColor(red: 1, green: 0.36, blue: 0.36, alpha: 1)
        // Use Watch points with a top-left origin. Fit localized titles and
        // decimal weights in separate columns, including three-digit counts.
        c.translateBy(x: 0, y: 215)
        c.scaleBy(x: 1, y: -1)
        c.setFillColor(CGColor(gray: 0, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: 176, height: 215))
        func label(_ text: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ size: CGFloat,
                   _ color: CGColor, _ weight: DialFont.Weight = .regular, align: CGFloat = 0.5,
                   rounded: Bool = false) {
            var font = DialFont.systemFont(ofSize: size, weight: weight)
            if rounded, let descriptor = font.fontDescriptor.withDesign(.rounded) {
                #if os(macOS)
                font = DialFont(descriptor: descriptor, size: size) ?? font
                #else
                font = DialFont(descriptor: descriptor, size: size)
                #endif
            }
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
            ]))
            let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            let scale = min(1, width / max(1,bounds.width))
            c.saveGState()
            c.translateBy(x: x + (width-bounds.width*scale)*align, y: y)
            c.scaleBy(x: scale, y: -max(0.77,scale))
            c.textMatrix = .identity
            c.textPosition = CGPoint(x: -bounds.minX, y: -bounds.midY)
            CTLineDraw(line,c)
            c.restoreGState()
        }
        func pill(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: CGColor) {
            c.setFillColor(color)
            c.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h),
                             cornerWidth: r, cornerHeight: r, transform: nil))
            c.fillPath()
        }
        label(String(localized: "第 \(group) 组"),15,20,72,11,muted,align: 0)
        label(clock,91,20,70,15,CGColor(gray: 1,alpha: 1),.semibold,align: 1)
        let name = NSLocalizedString(exercise, value: exercise == "bicep_curl" ? "哑铃弯举" : exercise, comment: "")
        label(name,14,50,86,14,ink,.semibold,align: 0)
        if let weight {
            let value = weight.formatted(.number.grouping(.never).precision(.significantDigits(1...15)))
            label(String(localized: "\(value) 公斤"),104,50,39,11,muted,.medium,align: 1)
            c.setLineWidth(1)
            c.setStrokeColor(muted)
            c.strokeLineSegments(between: [CGPoint(x:148,y:49),CGPoint(x:151,y:52),
                                           CGPoint(x:151,y:52),CGPoint(x:154,y:49)])
        } else {
            label(manual ? String(localized: "手动计数") : String(localized: "徒手"),104,50,58,11,muted,align: 1)
        }

        let showTotal = group > 1 || total > count
        let center: CGFloat = 107 + (showTotal ? 0 : 7) - (paused ? 6 : 0)
        label(String(count),49,center,78,52,ink,.medium,rounded: true)
        pill(22,center-1,12,2,1,paused || count == 0 ? muted : ink)
        pill(138,center-1,12,2,1,paused ? muted : ink)
        pill(143,center-6,2,12,1,paused ? muted : ink)
        if paused { label(String(localized: "已暂停"),16,showTotal ? 134 : 145,140,11,accent) }
        if showTotal { label(String(localized: "合计 \(total) 次"),12,149,148,11,muted) }

        pill(10,161,152,44,22,CGColor(gray: 0.21,alpha: 1))
        pill(11,162,150,42,21,CGColor(gray: 0.13,alpha: 1))
        if paused {
            c.setFillColor(accent)
            c.move(to: CGPoint(x: 32,y: 177))
            c.addLine(to: CGPoint(x: 42,y: 183))
            c.addLine(to: CGPoint(x: 32,y: 189))
            c.fillPath()
        } else {
            for x: CGFloat in [31,36] { pill(x,178,3.5,11,1,ink) }
        }
        pill(80.5,177.5,11,11,2,red)
        for x: CGFloat in [130,135,140] { pill(x,182,2.6,2.6,1.3,ink) }
    }
}
