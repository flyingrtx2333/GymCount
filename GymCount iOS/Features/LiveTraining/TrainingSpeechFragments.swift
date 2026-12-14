import Foundation

enum TrainingSpeechFragments {
    // A long set or workout can exceed the ranges recorded as complete phrases.
    // Speak the number and units with word pieces from the same offline voice.
    static func mandarinFragments(for key: String, in bank: [String: Data]) -> [String] {
        let pair = key.split(separator: "-", maxSplits: 1)
        guard pair.count == 2, let n = Int(pair[1]), n >= 0,
              ["count", "group", "reps", "finish"].contains(pair[0]) else { return [] }
        if pair[0] == "finish", bank["reps-\(n)"] != nil {
            return ["finish-prefix", "reps-\(n)"]
        }
        let symbols: [Character: String] = [
            "〇": "number-zero", "零": "number-zero", "一": "count-1", "二": "count-2",
            "三": "count-3", "四": "count-4", "五": "count-5", "六": "count-6",
            "七": "count-7", "八": "count-8", "九": "count-9", "十": "count-10",
            "百": "number-hundred", "千": "number-thousand", "万": "number-wan", "亿": "number-yi",
        ]
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "zh_Hans_CN")
        formatter.numberStyle = .spellOut
        let words = formatter.string(from: NSNumber(value: n)) ?? ""
        let keys = words.compactMap { symbols[$0] }
        // ICU switches to decimal notation above its spell-out limit.
        let number = !keys.isEmpty && keys.count == words.count ? keys : String(n).map {
            $0 == "0" ? "number-zero" : "count-\($0)"
        }
        switch pair[0] {
        case "group": return ["set-prefix"] + number + ["set-unit"]
        case "reps": return number + ["rep-unit"]
        case "finish": return ["finish-prefix"] + number + ["rep-unit"]
        default: return number
        }
    }

    static func numberFragments(for key: String, korean: Bool) -> [String] {
        let pair = key.split(separator: "-", maxSplits: 1)
        guard pair.count == 2, let n = Int(pair[1]), n >= 0,
              ["count", "group", "reps", "finish"].contains(pair[0]) else { return [] }
        var number: [String] = []
        var rest = n
        if n >= 100_000 {
            number = String(n).map { digit in
                if korean { return "number-\(digit)" }
                return digit == "0" ? "number-zero" : "count-\(digit)"
            }
        } else if korean {
            for (place, clip) in [(10000, "wan"), (1000, "thousand"), (100, "hundred"), (10, "ten")] {
                let digit = rest / place
                if digit > 1 { number.append("number-\(digit)") }
                if digit > 0 { number.append("number-" + clip) }
                rest %= place
            }
            if rest > 0 || n == 0 { number.append("number-\(rest)") }
        } else {
            for (place, clip) in [(1000, "thousand"), (100, "hundred")] {
                if rest >= place { number += ["count-\(rest / place)", "number-" + clip] }
                rest %= place
            }
            if rest > 0 { number.append("count-\(rest)") }
            if n == 0 { number.append("number-zero") }
        }
        switch pair[0] {
        case "group": return korean ? number + ["set-unit"] : ["set-prefix"] + number
        case "reps": return number + ["rep-unit"]
        case "finish": return ["finish-prefix"] + number + ["rep-unit"]
        default: return number
        }
    }
}
