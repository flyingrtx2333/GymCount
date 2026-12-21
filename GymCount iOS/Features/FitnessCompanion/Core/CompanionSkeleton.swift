import simd
import Foundation

// One indexed mesh, one pose palette. Dimensions are in centimetres, +Y up, +Z forward.
extension CompanionCharacter {
    // The sleeve and watch attach to the shoulder and wrist. Extend the upper
    // arm between them, leaving the wrist, dial and finger scale unchanged.
    var shoulderOffset: Float { 13.72 }
    var upperArmLength: Float { 29 }
    var thighLength: Float { 45 }
    var shinLength: Float { 44.5 }
    var hipOffset: Float { 7.62 }
    var spineExtension: Float { 2.7 }
    var headScale: Float { 0.86 }
}

enum CompanionBone: Int, CaseIterable {
    static let dial = SIMD3<Float>(-5.38,-21.58,0.23)
    static let crown = SIMD3<Float>(0,37.61,0.69)
    static let earLobe = SIMD3<Float>(9.88,8.003,-0.41)
    // Feiyu's attachments in the rest space of the head and the jacket.
    static let hoopHinge = SIMD3<Float>(9.83,8.64,-1.08)
    static let featherPin = SIMD3<Float>(-9.12,17.75,9.18)
    static let zipperHinge = SIMD3<Float>(0,46.34,5.28)
    case floor, hips, jacket, head, bob, bun, bench, bar
    case leftThigh, rightThigh, leftCalf, rightCalf, leftShoe, rightShoe
    case leftArm, rightArm, leftForearm, rightForearm, leftHand, rightHand
    case leftBell, rightBell, leftPalm, rightPalm
    // Ordered skin rings, from the upper segment to the transported lower segment.
    case leftKneeTop, leftKnee, leftKneeBase, leftShin
    case rightKneeTop, rightKnee, rightKneeBase, rightShin
    case leftElbowTop, leftElbow, leftElbowBase, leftRadius
    case rightElbowTop, rightElbow, rightElbowBase, rightRadius
    // Three hip frames and one sleeve head per side, within the 4 KB palette.
    case leftWaist, leftYoke, leftPanel, leftSleeveHead
    case rightWaist, rightYoke, rightPanel, rightSleeveHead
    case lumbar, neck, leftClavicle, rightClavicle, leftToe, rightToe
    // Each open hand has five knuckles followed by the five distal links.
    case leftLittle, leftRing, leftMiddle, leftIndex, leftThumb
    case leftLittleTip, leftRingTip, leftMiddleTip, leftIndexTip, leftThumbTip
    case rightLittle, rightRing, rightMiddle, rightIndex, rightThumb
    case rightLittleTip, rightRingTip, rightMiddleTip, rightIndexTip, rightThumbTip
    case clipboard, pen
    // One more joint at the last crease of each long finger.
    case leftLittleEnd, leftRingEnd, leftMiddleEnd, leftIndexEnd
    case rightLittleEnd, rightRingEnd, rightMiddleEnd, rightIndexEnd
    case bottle
}

// Both the mesh and the pose solver use these rest-space knuckles. The thumb
// has only two phalanges. Its base is set into the side of the palm.
struct CompanionDigit {
    typealias V = SIMD3<Float>
    let root, middle, end: CompanionBone
    let base: V
    let first, second, length, radius: Float
    let thumb: Bool

    init(_ side: Float, _ index: Int) {
        thumb = index == 4
        let start = side < 0 ? CompanionBone.leftLittle : .rightLittle
        let last = side < 0 ? CompanionBone.leftLittleEnd : .rightLittleEnd
        root = CompanionBone(rawValue: start.rawValue + index)!
        middle = CompanionBone(rawValue: start.rawValue + index + 5)!
        end = thumb ? middle : CompanionBone(rawValue: last.rawValue + index)!
        let scale: Float = [0.74,0.94,1,0.93,0.82][index]
        first = 3.28 * scale
        second = 5.48 * scale
        length = (thumb ? 6.42 : 7.52) * scale
        radius = [0.78,0.87,0.9,0.87,1.06][index]
        let row: Float = [4.96,5.46,5.66,5.42,0][index]
        base = thumb ? V(2.45*side,-2.2,0.55) : V((Float(index)-1.5)*1.81*side,-row,0)
    }

    func along(_ distance: Float) -> V { base - V(0,distance,0) }
    var padRadius: Float { 0.76 * radius }
    var pad: V { along(length - padRadius) }
}
