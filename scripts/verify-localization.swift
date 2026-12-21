import Foundation

// Inspect the actual compiled app resources; no device installation or user data access.
@main
struct VerifyLocalization {
    static func main() throws {
        let arguments = CommandLine.arguments
        guard arguments.count == 3 else {
            fatalError("Usage: verify-localization <iPhone.app> <localization-extraction-directory>")
        }
        let phone = URL(fileURLWithPath: arguments[1])
        let watch = phone.appendingPathComponent("Watch/GymCount Watch App.app")
        let extraction = URL(fileURLWithPath: arguments[2])
        var keys: [String: Set<String>] = [:]
        let files = FileManager.default.enumerator(at: extraction, includingPropertiesForKeys: nil)!
        for case let file as URL in files where file.pathExtension == "stringsdata" {
            let data = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
            // Shared files compile into both targets; Release optimization may move
            // extracted calls between source files, so use the owning build target.
            let target: String
            if file.path.contains("/GymCount Watch App.build/") { target = "Watch" }
            else if file.path.contains("/GymCount.build/") { target = "iPhone" }
            else { continue }
            let tables = data["tables"] as? [String: [[String: Any]]] ?? [:]
            for item in tables["Localizable"] ?? [] {
                let key = item["key"] as! String
                if !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    keys[target, default: []].insert(key)
                }
            }
        }
        precondition(!(keys["iPhone"] ?? []).isEmpty && !(keys["Watch"] ?? []).isEmpty,
                     "No compiler-extracted UI strings were found")
        var result: [String: Any] = [:]
        let names = ["en": "PowerReps", "zh-Hans": "健身计数器", "zh-Hant": "健身計數器", "ko": "운동 카운터", "ja": "筋トレカウンター"]
        for (target, app) in [("iPhone", phone), ("Watch", watch)] {
            let bundle = Bundle(url: app)!
            let languages = bundle.localizations
            precondition(Set(languages).isSuperset(of: names.keys))
            for (preference, expected) in [("en-US", "en"), ("zh-Hans-CN", "zh-Hans"),
                                           ("zh-TW", "zh-Hant"), ("zh-HK", "zh-Hant"), ("ko-KR", "ko"), ("ja-JP", "ja")] {
                precondition(Bundle.preferredLocalizations(from: languages, forPreferences: [preference]).first == expected)
            }
            let tables = ["Localizable", "InfoPlist", "AppShortcuts"] + (target == "iPhone" ? ["WholeWorkout", "Companion"] : [])
            for (language, expectedName) in names {
                let resources = app.appendingPathComponent(language + ".lproj")
                let localized = Bundle(url: resources)!
                precondition(localized.localizedString(forKey: "CFBundleDisplayName", value: nil, table: "InfoPlist") == expectedName)
                var checked = 0
                for tableName in tables {
                    let reference = try readTable(tableName, in: app.appendingPathComponent("en.lproj"))
                    let table = try readTable(tableName, in: resources)
                    let pluralURL = resources.appendingPathComponent(tableName + ".stringsdict")
                    var plurals: [String: [String: Any]] = [:]
                    if FileManager.default.fileExists(atPath: pluralURL.path) {
                        plurals = try PropertyListSerialization.propertyList(
                            from: Data(contentsOf: pluralURL), format: nil) as! [String: [String: Any]]
                    }
                    precondition(Set(table.keys) == Set(reference.keys), "Keys differ for \(target)/\(language)/\(tableName)")
                    if tableName == "Localizable" {
                        if target == "Watch" {
                            precondition(table["app_name"] == expectedName, "Watch app name mismatch for \(language)")
                        }
                        let missing = keys[target]!.subtracting(table.keys)
                        precondition(missing.isEmpty, "Missing \(target)/\(language): \(missing.sorted())")
                    }
                    for (key, translation) in table {
                        let source = reference[key]!
                        precondition(!translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || source.isEmpty,
                                     "Empty translation for \(target)/\(language): \(key)")
                        let lookupFormat = plurals[key]?["NSStringLocalizedFormatKey"] as? String ?? translation
                        precondition(localized.localizedString(forKey: key, value: nil, table: tableName) == lookupFormat,
                                     "Lookup mismatch: \(target)/\(language)/\(tableName)/\(key)")
                        precondition(placeholders(source) == placeholders(translation), "Format mismatch: \(key)")
                        // The Chinese voice is credited under its original name in every locale.
                        if language == "en" || language == "ko", key != "小Y",
                           key.range(of: "\\p{Han}", options: .regularExpression) != nil {
                            precondition(translation != key, "Untranslated: \(key)")
                        }
                        checked += 1
                    }
                }
                var summary: [String: Any] = ["name": expectedName, "verifiedUIKeys": keys[target]!.count,
                                               "verifiedEntries": checked]
                if target == "iPhone" {
                    summary["startTraining"] = localized.localizedString(forKey: "开始训练", value: nil, table: nil)
                }
                result[target + "/" + language] = summary
            }
        }
        let activity = phone.appendingPathComponent("PlugIns/GymCountWorkoutActivity.appex")
        if FileManager.default.fileExists(atPath: activity.path) {
            // The widget shares the phone table, but its build phase also copies exercise icons.
            let icons = activity.appendingPathComponent("ExerciseIcons")
            let assets = try FileManager.default.contentsOfDirectory(atPath: icons.path)
            precondition(assets.contains { $0.hasSuffix(".png") }, "Missing Live Activity exercise icons")
            for language in names.keys {
                let folder = language + ".lproj"
                let widget = try readTable("Localizable", in: activity.appendingPathComponent(folder))
                let app = try readTable("Localizable", in: phone.appendingPathComponent(folder))
                precondition(widget == app, "Live Activity strings differ for \(language)")
            }
            result["liveActivityLocalizations"] = names.keys.sorted()
        }
        result["physicalDeviceUIValidated"] = false
        let json = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: json, as: UTF8.self))
    }

    static func readTable(_ name: String, in folder: URL) throws -> [String: String] {
        try PropertyListSerialization.propertyList(
            from: Data(contentsOf: folder.appendingPathComponent(name + ".strings")),
            format: nil) as! [String: String]
    }

    static func placeholders(_ value: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: #"%%|%(?:\d+\$)?(?:\.\d+)?(?:lld|ld|d|f|@)|\$\{\w+\}"#)
        let tokens = regex.matches(in: value, range: NSRange(value.startIndex..., in: value)).map {
            String(value[Range($0.range, in: value)!])
        }
        return tokens.filter { !$0.hasPrefix("${") } + tokens.filter { $0.hasPrefix("${") }.sorted()
    }
}
