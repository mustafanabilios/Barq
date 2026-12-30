import Foundation

/// When Barq may ask for a rating: after the first fast transfer, after the 10th and after the 20th. Never again after that.
/// Apple shows its card three times a year at most, so there is exactly one for each.
struct ReviewPlan: Codable, Equatable {
    static let steps = [1, 10, 20]
    /// Never twice in a row, for example when the first fast one was the ninth.
    static let rest = 5

    private(set) var transfers = 0
    /// Steps that are behind us.
    private(set) var behind = 0
    private var lastAt = 0
    /// How often the words of the next step were shown without Apple's card, because the person was quicker.
    private var hurried = 0

    mutating func add() { transfers += 1 }

    func due(isFast: Bool) -> Int? {
        guard let step = Self.steps.lastIndex(where: { $0 <= transfers }), step >= behind,
              behind == 0 || transfers - lastAt >= Self.rest else { return nil }
        return step == 0 && !isFast ? nil : step
    }

    mutating func asked(_ step: Int) { (behind, lastAt, hurried) = (step + 1, transfers, 0) }

    /// The person left before Apple's card came. Once more at the next chance, then it is enough.
    mutating func missed(_ step: Int) {
        hurried += 1
        if hurried == 2 { asked(step) }
    }

    /// Fast enough to be proud of. Small things are over in a moment, whatever their speed is.
    static func isFast(bytes: Int64, seconds: Double) -> Bool { seconds <= 5 || Double(bytes) / seconds >= 15_000_000 }
}
