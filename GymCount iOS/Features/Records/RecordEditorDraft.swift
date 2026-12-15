import Foundation

// Editable text is preserved verbatim so unfinished fields survive relaunch.
struct RecordSetDraft: Codable, Identifiable, Hashable {
    var id = UUID()
    var exercise: ExerciseType
    var weight = ""
    var reps = ""
    var imported = false
    init(exercise: ExerciseType, weight: String = "") {
        self.exercise = exercise
        self.weight = exercise.equipment == .bodyweight ? "0" : weight
    }
    init(_ set: PhoneTrainingSet) {
        id = set.id; exercise = set.exercise; weight = WorkoutWeight.inputText(set.weight); reps = String(set.reps); imported = set.imported
    }
    var parsed: PhoneTrainingSet? { parsed(maxReps: 999) }
    func parsed(maxReps: Int) -> PhoneTrainingSet? {
        guard let weight = WorkoutWeight.parse(weight), WorkoutWeight.range.contains(weight),
              let reps = Int(reps), (1...maxReps).contains(reps) else { return nil }
        return PhoneTrainingSet(id: id, exercise: exercise, weight: weight, reps: reps, imported: imported)
    }
}

struct RecordEditorDraft: Codable, Identifiable, Hashable {
    var id = UUID()
    var recordID: UUID?
    var date = Date()
    var sets: [RecordSetDraft]
    var duration = ""
    var summaryReps = ""
    var summaryWeight = ""
    var note = ""

    mutating func selectExercise(_ exercise: ExerciseType, for setID: UUID,
                                 suggestedWeight: (ExerciseType) -> Double?) {
        guard let index = sets.firstIndex(where: { $0.id == setID }),
              sets[index].exercise != exercise else { return }
        if exercise.equipment == .bodyweight {
            sets[index].weight = "0"
        } else if sets[index].exercise.equipment != exercise.equipment || sets[index].weight.isEmpty {
            let last = sets[..<index].last { set in
                set.exercise.equipment == exercise.equipment && WorkoutWeight.parse(set.weight).map(WorkoutWeight.range.contains) == true
            }
            sets[index].weight = last?.weight ?? suggestedWeight(exercise).map { WorkoutWeight.inputText($0) } ?? ""
        }
        sets[index].exercise = exercise
    }
}
