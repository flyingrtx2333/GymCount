import CoreImage
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count >= 3 else {
  fatalError("Usage: Gallery <source folder> <locale> [01 ... 08 | previews | motion]")
}
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let lang = CommandLine.arguments[2]
let languages = ["zh-Hans", "zh-Hant", "en-US", "ko"]
precondition(languages.contains(lang))
let english = lang == "en-US"
let korean = lang == "ko"
let output =
  ProcessInfo.processInfo.environment["GYMCOUNT_GALLERY"].map {
    URL(fileURLWithPath: $0, isDirectory: true)
  } ?? root
let directory = output.appendingPathComponent("posters/\(lang)", isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let paper = 0xf3f1eb
let ink = 0x20221d
let slate = 0x292e53
func t(_ cn: String, _ tw: String, _ en: String, _ ko: String) -> String {
  [cn, tw, en, ko][languages.firstIndex(of: lang)!]
}
func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
  CGColor(
    colorSpace: cs,
    components: [
      CGFloat(hex >> 16 & 255) / 255, CGFloat(hex >> 8 & 255) / 255, CGFloat(hex & 255) / 255,
      alpha,
    ])!
}
func load(_ name: String) -> CGImage {
  let url = (name.hasPrefix("posters/") ? output : root).appendingPathComponent(name)
  guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
    let im = CGImageSourceCreateImageAtIndex(src, 0, nil)
  else { fatalError("Missing \(url.lastPathComponent)") }
  return im
}
func art(_ name: String) -> CGImage { load("art/" + name) }
func screen(_ name: String) -> CGImage { load("native/" + lang + "/" + name + ".png") }
func write(_ image: CGImage, to url: URL) {
  let target = CGImageDestinationCreateWithURL(
    url as CFURL, UTType.png.identifier as CFString, 1, nil)!
  CGImageDestinationAddImage(target, image, nil)
  precondition(CGImageDestinationFinalize(target))
}
func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
  CGRect(x: x, y: y, width: w, height: h)
}
final class Page {
  let c: CGContext
  init(_ color: Int = paper, transparent: Bool = false) {
    c = CGContext(
      data: nil, width: 1320, height: 2868, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
      bitmapInfo: transparent
        ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.translateBy(x: 0, y: 2868)
    c.scaleBy(x: 1, y: -1)
    c.setFillColor(rgb(color))
    c.fill(box(0, 0, 1320, 2868))
    c.interpolationQuality = .high
    c.setShouldAntialias(true)
  }
  func group(_ x: CGFloat = 0, _ y: CGFloat = 0, _ rot: CGFloat = 0, _ f: () -> Void) {
    c.saveGState()
    c.translateBy(x: x, y: y)
    c.rotate(by: rot * .pi / 180)
    f()
    c.restoreGState()
  }
  func blend(_ y: CGFloat, _ end: CGFloat, _ colors: [CGColor]) {
    let grad = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: nil)!
    c.drawLinearGradient(
      grad, start: CGPoint(x: 0, y: y), end: CGPoint(x: 0, y: end),
      options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
  }
  func put(_ im: CGImage, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat) {
    let h = width * CGFloat(im.height) / CGFloat(im.width)
    group(x, y + h) {
      c.scaleBy(x: 1, y: -1)
      c.draw(im, in: box(0, 0, width, h))
    }
  }
  func type(
    _ text: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: Int = ink,
    _ limit: CGFloat = 1164, _ spacing: CGFloat = -0.03, _ centered: Bool = false
  ) {
    let face = t(
      "PingFangSC-Semibold", "PingFangTC-Semibold", "HelveticaNeue-Bold", "AppleSDGothicNeo-Bold")
    let font = CTFontCreateWithName(face as CFString, size, nil)
    precondition((CTFontCopyPostScriptName(font) as String) == face)
    let run = NSAttributedString(
      string: text,
      attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTKernAttributeName as String): spacing * size,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): rgb(color),
      ])
    let line = CTLineCreateWithAttributedString(run)
    let b = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    let scale = min(1, limit / b.width)
    let left = centered ? (1320 - b.width * scale) / 2 : x
    precondition(
      left >= 32 && left + b.width * scale < 1288 && y > 32 && y + scale * b.height < 2836, text)
    group(left - scale * b.minX, y + scale * b.maxY) {
      c.scaleBy(x: scale, y: -scale)
      c.textMatrix = .identity
      c.textPosition = .zero
      c.setTextDrawingMode(.fillStroke)
      c.setStrokeColor(rgb(color))
      c.setLineJoin(.round)
      c.setLineWidth(english ? size * 0.004 : size * 0.013)
      CTLineDraw(line, c)
    }
  }
  // Coordinates refer to the 440 x 956 point display, unaffected by export scale.
  func panel(
    _ id: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ a: CGFloat = 0,
    _ crop: CGRect? = nil, _ radius: CGFloat = 44, _ depth: CGFloat = 0.20
  ) {
    let im = screen(id)
    precondition(im.width == 1320 && im.height == 2868)
    let cut = crop ?? box(0, 0, 440, 956)
    precondition(box(0, 0, 440, 956).contains(cut))
    let k = w / cut.width
    let h = k * cut.height
    let rim: CGFloat = crop == nil ? 14 : 0
    let r = crop == nil ? w * 0.12 : radius
    let rect = box(0, 0, w, h)
    group(x, y, a) {
      group {
        c.setShadow(offset: CGSize(width: 0, height: 18), blur: 48, color: rgb(0x36281a, depth))
        c.setFillColor(rgb(crop == nil ? 0x1c1b1a : 0xf8f7f1))
        c.addPath(
          CGPath(
            roundedRect: rect.insetBy(dx: -rim, dy: -rim), cornerWidth: r + rim,
            cornerHeight: r + rim, transform: nil))
        c.fillPath()
      }
      if crop == nil {
        c.setStrokeColor(rgb(0xffffff, 0.32))
        c.setLineWidth(3)
        c.addPath(
          CGPath(
            roundedRect: rect.insetBy(dx: -10, dy: -10), cornerWidth: r + 10, cornerHeight: r + 10,
            transform: nil))
        c.strokePath()
      }
      c.addPath(CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil))
      c.clip()
      put(im, -cut.minX * k, -cut.minY * k, 440 * k)
    }
  }
  func export(_ id: String) {
    write(c.makeImage()!, to: directory.appendingPathComponent(id + ".png"))
  }
}
let selection = Set(CommandLine.arguments.dropFirst(3))
func want(_ id: String) -> Bool { selection.isEmpty || selection.contains(id) }

func hero(_ id: String, _ pose: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat) {
  let p = Page()
  p.put(art("day.jpg"), -225, 340, 3820)
  p.blend(435, 915, [rgb(paper), rgb(paper, 0.36), rgb(paper, 0)])
  p.blend(1780, 2868, [rgb(0xf7e7d5, 0), rgb(0xf5e4d0, 0.26)])
  p.put(art("star-\(pose).png"), x, y, size)
  p.type(t("3D 健身伴侣", "3D 健身伴侶", "Your 3D partner", "3D 운동 파트너"), 76, 100, english ? 165 : 176)
  p.type(t("和你同步练", "和你同步練", "moves with you", "나와 함께 움직여요"), 76, 303, english ? 174 : 201, slate)
  p.panel("light", 67, 2326, 1168, -3.0, box(0, 679, 440, 125), 54, 0.26)
  p.export(id)
}
if want("01") { hero("01", "pull", -1200, 372, 3710) }

extension Page {
  // Mount native displays on the four inside glass corners of the existing store photograph.
  func insert(_ id: String, _ points: [(CGFloat, CGFloat)], _ corner: CGFloat) {
    let im = screen(id)
    let width = CGFloat(im.width)
    let height = CGFloat(im.height)
    let surface = CGContext(
      data: nil, width: im.width, height: im.height, bitsPerComponent: 8, bytesPerRow: 0,
      space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let bounds = box(0, 0, width, height)
    surface.addPath(
      CGPath(
        roundedRect: bounds, cornerWidth: width * corner, cornerHeight: width * corner,
        transform: nil))
    surface.clip()
    surface.interpolationQuality = .high
    surface.draw(im, in: bounds)
    let factor: CGFloat = 3
    let corners = points.map { CIVector(x: $0.0 * factor, y: (2868 - $0.1) * factor) }
    let layer = CIImage(cgImage: surface.makeImage()!).applyingFilter(
      "CIPerspectiveTransform",
      parameters: [
        "inputTopLeft": corners[0], "inputTopRight": corners[1],
        "inputBottomRight": corners[2], "inputBottomLeft": corners[3],
      ])
    let extent = layer.extent.integral
    let snapshot = CIContext().createCGImage(layer, from: extent)!
    put(snapshot, extent.minX / factor, 2868 - extent.maxY / factor, extent.width / factor)
  }
}
if want("02") {
  let p = Page()
  p.put(art("athlete-" + (lang == "zh-Hant" ? "zh-Hans" : lang) + ".png"), 0, 0, 1320)
  if lang == "zh-Hant" {
    p.blend(429, 530, [rgb(paper), rgb(paper, 0)])
    p.type("手錶計次，", 76, 76, 171)
    p.type("手機即時報數", 76, 269, 159)
  }
  let offset: CGFloat = korean ? -10 : 0
  let glass: [(CGFloat, CGFloat)] =
    korean
    ? [(927, 1795), (1212, 1791), (1132, 2377), (838, 2365)]
    : [(925, 1805), (1216, 1804), (1136, 2392), (834, 2380)]
  p.insert("pair", glass, 0.112)
  p.insert(
    "watch",
    [(144, 1476 + offset), (296, 1457 + offset), (320, 1599 + offset), (164, 1616 + offset)], 0.19)
  p.export("02")
}
if want("03") {
  let p = Page()
  p.type(t("6 个哑铃动作", "6 個啞鈴動作", "6 dumbbell moves", "덤벨 운동 6종"), 80, 96, english ? 142 : 170)
  p.type(t("跟上你的节奏", "跟上你的節奏", "At your pace", "내 리듬에 맞춰"), 80, 299, english ? 182 : 177, slate)
  p.panel("side", 161, 598, 998, 0, nil, 40, 0.24)
  p.export("03")
}
if want("04") {
  let p = Page()
  p.type(t("选个搭档", "選個搭檔", "Pick your", "함께 운동할"), 82, 146, 182)
  p.type(t("一起练", "一起練", "partner", "파트너 선택"), 82, 354, 202, slate)
  p.panel("portrait", 98, 701, 1024, -4.2)
  p.panel("lili", 101, 1752, 1148, 3.2, box(16, 133, 408, 506), 64)
  p.export("04")
}
if want("05") {
  let p = Page()
  p.panel("detail", 73, 128, 1174, 1.0, box(4, 114, 432, 180))
  p.panel("sensors", 20, 674, 1248, -3, box(1, 290, 438, 112))
  p.panel("sensors", 121, 984, 1140, 3.4, box(11, 452, 418, 362))
  p.type(t("回看", "回看", "Track", "운동 리듬을"), 82, 2206, 185)
  p.type(t("每一次弯举", "每一次彎舉", "every rep", "확인하세요"), 82, 2426, 189)
  p.export("05")
}
if want("06") {
  let p = Page()
  p.type(t("练了哪里", "練了哪裡", "See which", "어디를 단련했는지"), 84, 132, 189)
  p.type(t("一目了然", "一目瞭然", "muscles worked", "한눈에 확인"), 84, 353, 188)
  p.panel("heat", 41, 766, 1117, -5.4, box(7, english ? 164 : 157, 426, 572), 52)
  p.panel("chart", 156, 2229, 1064, 3.5, box(1, 107, 438, 217))
  p.export("06")
}
if want("07") {
  let p = Page()
  p.panel("chart", 71, 161, 1168, 0, box(2, 60, 436, 110))
  p.panel("calendar", 13, 570, 1220, -5.2, box(5, english ? 279 : 272, 425, 294))
  p.panel("chart", 190, 1350, 1065, 5.3, box(2, 325, 436, 211))
  p.type(t("坚持，", "堅持，", "Your streak", "꾸준함이"), 84, 2096, 197)
  p.type(t("看得见", "看得見", "at a glance", "보여요"), 84, 2327, 197)
  p.export("07")
}
if want("08") {
  let p = Page()
  p.type(t("每次努力", "每次努力", "Every set", "매일의 노력을"), 82, 136, 182)
  p.type(t("都有记录", "都有記錄", "in your log", "기록하세요"), 82, 351, 182)
  p.panel("records", 58, 802, 1082, -5.9)
  p.blend(2468, 2764, [rgb(paper, 0), rgb(paper)])
  p.export("08")
}
// Source-over matte for the optional in-browser playback. Both glass areas are transparent.
if selection.contains("motion") {
  try FileManager.default.createDirectory(
    at: output.appendingPathComponent("demo"), withIntermediateDirectories: true)
  let p = Page(paper, transparent: true)
  p.blend(320, 1440, [rgb(0xf6f4ef), rgb(0xebdfcf)])
  func frame(
    _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ r: CGFloat, _ b: CGFloat
  ) {
    let rect = box(x, y, width, height)
    func outline(_ offset: CGFloat) -> CGPath {
      CGPath(
        roundedRect: rect.insetBy(dx: -offset, dy: -offset), cornerWidth: r + offset,
        cornerHeight: r + offset, transform: nil)
    }
    p.group {
      p.c.setShadow(offset: CGSize(width: 0, height: 12), blur: 26, color: rgb(0x271809, 0.23))
      p.c.setFillColor(rgb(0x262423))
      p.c.addPath(outline(b))
      p.c.fillPath()
    }
    p.group {
      p.c.setStrokeColor(rgb(0x9b9385))
      p.c.setLineWidth(1.6)
      p.c.addPath(outline(b - 2))
      p.c.strokePath()
      p.c.addPath(outline(0))
      p.c.clip()
      p.c.clear(rect)
    }
  }
  frame(44, 38, 660, 1434, 82, 10)
  frame(756, 655, 352, 430, 82, 14)
  p.type(t("3D 健身伴侣", "3D 健身伴侶", "Your 3D partner", "3D 운동 파트너"), 758, 441, 60, ink, 350)
  p.type(t("和你同步练", "和你同步練", "moves with you", "나와 함께 움직여요"), 758, 517, 68, slate, 352)
  let im = p.c.makeImage()!.cropping(to: box(0, 0, 1160, 1512))!
  write(im, to: output.appendingPathComponent("demo/" + lang + "-frame.png"))
}
// Build the overview and lightweight index separately from the original PNGs.
if selection.contains("previews") {
  let base = output.appendingPathComponent("previews/\(lang)")
  try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
  func sheet(_ indices: [Int], _ columns: Int, _ width: Int, _ gap: Int, _ name: String) {
    let height = Int((CGFloat(width) * 2868 / 1320).rounded())
    let w = (width + gap) * columns + gap
    let h = (height + gap) * ((indices.count + columns - 1) / columns) + gap
    let c = CGContext(
      data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.interpolationQuality = .high
    c.setFillColor(rgb(0xdcdad4))
    c.fill(CGRect(x: 0, y: 0, width: w, height: h))
    for (i, index) in indices.enumerated() {
      let im = load("posters/\(lang)/0\(index).png")
      precondition(im.width == 1320 && im.height == 2868 && im.bitsPerComponent == 8)
      let x = gap + i % columns * (width + gap)
      let y = h - (i / columns + 1) * (height + gap)
      c.draw(im, in: CGRect(x: x, y: y, width: width, height: height))
    }
    let target = CGImageDestinationCreateWithURL(
      base.appendingPathComponent(name + ".jpg") as CFURL, UTType.jpeg.identifier as CFString, 1,
      nil)!
    CGImageDestinationAddImage(
      target, c.makeImage()!, [kCGImageDestinationLossyCompressionQuality: 0.93] as CFDictionary)
    precondition(CGImageDestinationFinalize(target))
  }
  for i in 1...8 { sheet([i], 1, 660, 0, "0\(i)") }
  sheet(Array(1...8), 4, 373, 10, "overview")
  sheet([1, 2, 3, 4], 4, 362, 10, "companion")
}
