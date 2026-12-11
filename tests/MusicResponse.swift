import Foundation

@main
struct MusicResponseCheck {
    static func main() {
        let values = stride(from: 0.0, through: 1.0, by: 0.1).map(MusicResponse.brightness)
        precondition(values.first == 0 && values.last == 1)
        precondition(zip(values, values.dropFirst()).allSatisfy { $0 < $1 })
        precondition(values[5] < 0.5 && values[8] < 0.8)
        precondition(MusicResponse.brightness(for: -1) == 0)
        precondition(MusicResponse.brightness(for: 2) == 1)
        let quiet = MusicResponse.reference(previous: 1, target: 0, elapsed: 6)
        precondition(quiet > 0.6 && quiet < 0.61)
        precondition(MusicResponse.reference(previous: quiet, target: 0.9, elapsed: 1) == 0.9)
        precondition(MusicResponse.reference(previous: 0.3, target: 0, elapsed: 100) == 0.28)
        var rhythm = MidrangeRhythmDetector()
        precondition(rhythm.update(level: 0, elapsed: 0.05) == 0)
        let attack = rhythm.update(level: 0.3, elapsed: 0.05)
        precondition(attack > 0)
        let held = rhythm.update(level: 0.3, elapsed: 0.10)
        precondition(held < attack)
        _ = rhythm.update(level: 0, elapsed: 0.20)
        let nextAttack = rhythm.update(level: 0.3, elapsed: 0.05)
        precondition(nextAttack > held)
        print("Music response checks passed")
    }
}
