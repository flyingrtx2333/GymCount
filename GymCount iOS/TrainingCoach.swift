#if GYMCOUNT_SYNC
import Foundation

/// Short cues are selected locally. Only the exercise is used, never a guess at the user's form.
struct TrainingCoach {
    struct Catalog: Decodable {
        let exercises: [String: [String]]
        let lines: [String: [String: String]]

        static let bundled: Self = {
            guard let url = Bundle.main.url(forResource: "TrainingCoach", withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let catalog = try? JSONDecoder().decode(Self.self, from: data)
            else { return Self(exercises: [:], lines: [:]) }
            return catalog
        }()

        func text(_ key: String, language: String) -> String? {
            guard let line = lines[key] else { return nil }
            if language.hasPrefix("zh"), let chinese = line["zh"] {
                return language.hasPrefix("zh-Hant")
                    ? chinese.applyingTransform(StringTransform("Hans-Hant"), reverse: false) ?? chinese
                    : chinese
            }
            return line[language] ?? line["en"]
        }
    }

    private var decks: [ExerciseType: [String]] = [:]
    private var previous: String?
    private let catalog: Catalog

    init(catalog: Catalog = .bundled) { self.catalog = catalog }

    mutating func draw(for exercise: ExerciseType) -> String? {
        var deck = decks[exercise] ?? []
        if deck.isEmpty { deck = catalog.exercises[exercise.rawValue]?.shuffled() ?? [] }
        if deck.count > 1, deck.last == previous { deck.swapAt(0, deck.count - 1) }
        guard let key = deck.popLast() else { return nil }
        decks[exercise] = deck
        previous = key
        return key
    }
}
#endif
