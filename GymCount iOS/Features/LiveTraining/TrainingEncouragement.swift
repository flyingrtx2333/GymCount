#if GYMCOUNT_SYNC
import Foundation

extension TrainingVoice {
    enum Encouragement: String, CaseIterable {
        case tenReps, twentyReps, surpassedSet, firstSetBack
        case rhythm, nice, steady, going
        case lovely, justRight, pace, strongSet, yourPace
        case easy, greatRep, breathe, steadyNow, focus
        case inGroove, eachRep, goodSet, withYou, bravo
        case oneByOne, ownRhythm, cheer, keepItUp, energy

        case benchBeat, squatBeat, deadliftBeat, barPressBeat, shoulderBeat, rowBeat, curlBeat, hammerBeat, frontBeat, lateralBeat, splitBeat
        case pressSteady, curlSteady, squatSteady, raiseSteady, slower, backAgain, matchedSet

        static let neutral: [Self] = [.nice, .steady, .going, .lovely, .yourPace, .greatRep, .breathe, .focus, .eachRep, .goodSet, .withYou, .bravo, .oneByOne, .cheer, .keepItUp, .energy, .justRight, .pace, .strongSet, .easy, .steadyNow, .inGroove, .ownRhythm, .rhythm]
        var text: String {
            switch self {
            case .tenReps: String(localized: "这一组十次了！")
            case .twentyReps: String(localized: "这一组已经二十次了。")
            case .surpassedSet: String(localized: "比上一组多一次了！")
            case .firstSetBack: String(localized: "新的一组，开了个好头。")
            case .benchBeat: String(localized: "卧推节奏正好，保持住。")
            case .squatBeat: String(localized: "深蹲一下一下，节奏真稳。")
            case .deadliftBeat: String(localized: "这组硬拉，节奏很稳。")
            case .barPressBeat: String(localized: "杠铃推举，保持这个节奏。")
            case .shoulderBeat: String(localized: "哑铃推举，一下一下跟上了。")
            case .rowBeat: String(localized: "这几下划船节奏很好。")
            case .curlBeat: String(localized: "哑铃弯举，就照这个节奏来。")
            case .hammerBeat: String(localized: "锤式弯举，这几下很有节奏。")
            case .frontBeat: String(localized: "前平举，保持这几下的节奏。")
            case .lateralBeat: String(localized: "侧平举，这组节奏真稳。")
            case .splitBeat: String(localized: "分腿蹲，这几下节奏正好。")
            case .pressSteady: String(localized: "这几下推得很稳。")
            case .curlSteady: String(localized: "弯举节奏很好。")
            case .squatSteady: String(localized: "这几下深蹲节奏很好。")
            case .raiseSteady: String(localized: "平举节奏很稳。")
            case .slower: String(localized: "慢一点也好，按自己的节奏。")
            case .backAgain: String(localized: "好，接上了。")
            case .matchedSet: String(localized: "追平上一组了！")
            case .rhythm: String(localized: "加油，保持节奏！")
            case .nice: String(localized: "做得好！")
            case .steady: String(localized: "稳稳来！")
            case .going: String(localized: "继续加油！")
            case .lovely: String(localized: "漂亮！")
            case .justRight: String(localized: "对，就这样！")
            case .pace: String(localized: "节奏不错！")
            case .strongSet: String(localized: "这组有劲儿！")
            case .yourPace: String(localized: "按你的节奏来。")
            case .easy: String(localized: "慢慢来，不着急。")
            case .greatRep: String(localized: "这一下很棒！")
            case .breathe: String(localized: "呼吸放轻松。")
            case .steadyNow: String(localized: "稳住，漂亮！")
            case .focus: String(localized: "专注眼前这一下。")
            case .inGroove: String(localized: "找到感觉了！")
            case .eachRep: String(localized: "每一下都算数。")
            case .goodSet: String(localized: "练得不错！")
            case .withYou: String(localized: "我陪你练。")
            case .bravo: String(localized: "好样的！")
            case .oneByOne: String(localized: "一个一个来。")
            case .ownRhythm: String(localized: "对，保持这个速度。")
            case .cheer: String(localized: "给自己点个赞！")
            case .keepItUp: String(localized: "真棒，继续！")
            case .energy: String(localized: "好，有力量！")
            }
        }
    }
}
#endif
