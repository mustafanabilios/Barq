import StoreKit
import SwiftUI

/// Barq's own words on the screen that says "Done!", and a moment later Apple's card with the stars.
/// Apple allows no window of our own that asks for a rating (guideline 5.6.1), so these are words without a button.
@MainActor
final class ReviewMoment: ObservableObject {
    static let shared = ReviewMoment()

    /// Which words are on the screen.
    @Published private(set) var step: Int?
    @Published private(set) var isDue = false
    /// Goes up each time Apple's card should come.
    @Published private(set) var asks = 0

    private static let key = "review"
    private var plan: ReviewPlan
    private var next: Int?
    private var work: Task<Void, Never>?

    private init() {
        plan = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(ReviewPlan.self, from: $0) } ?? ReviewPlan()
    }

    func transferDone(bytes: Int64, seconds: Double) {
        leave()
        plan.add()
        next = plan.due(isFast: ReviewPlan.isFast(bytes: bytes, seconds: seconds))
        isDue = next != nil
        save()
    }

    /// Everything about the transfer has been said and seen.
    func screenIsDone() {
        guard let next, work == nil else { return }
        work = Task {
            await pause(0.9)
            // Finished while Barq was away: wait until somebody looks.
            while !Task.isCancelled, UIApplication.shared.applicationState != .active { await pause(0.5) }
            guard !Task.isCancelled else { return }
            withAnimation(.snappy(duration: 0.45)) { step = next }
            await pause(2.4)
            guard !Task.isCancelled, UIApplication.shared.applicationState == .active else { return }
            plan.asked(next)
            save()
            (self.next, isDue) = (nil, false)
            ConnectionLog.add("review: asked after \(plan.transfers) transfers")
            asks += 1
        }
    }

    /// The screen is gone, or the next files are coming.
    func leave() {
        work?.cancel()
        work = nil
        if let next, step != nil {
            plan.missed(next)
            save()
        }
        next = nil
        if step != nil { step = nil }
        if isDue { isDue = false }
    }

    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(plan), forKey: Self.key) }

    private func pause(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9)) }

    #if DEBUG
    func showDemo(_ step: Int) { self.step = step }
    #endif
}

struct ReviewNote: View {
    @ObservedObject private var moment = ReviewMoment.shared

    var body: some View {
        if let step = moment.step {
            let words = Self.words(step)
            HStack(spacing: 14) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.inverse)
                    .frame(width: 48, height: 48)
                    .background(Theme.ink, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    words.title.font(.system(size: Theme.isSmall ? 17 : 19, weight: .heavy))
                    words.text.font(.system(size: Theme.isSmall ? 14 : 16, weight: .semibold)).foregroundStyle(Theme.muted)
                }
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(14)
            // Not black: that would look like one more button.
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.top, 6)
            .accessibilityElement(children: .combine)
            .transition(.scale(scale: 0.85).combined(with: .opacity))
        }
    }

    /// The same voice as Barq's ads: they are loud, we are fast.
    private static func words(_ step: Int) -> (title: Text, text: Text) {
        switch step {
        case 0: return (Text("Lightning fast. No noise."), Text("They got big by being loud. We grow with you, and with your rating."))
        case 1: return (Text("Still no noise."), Text("They have ads everywhere. We have you. One word from you beats them all."))
        default: return (Text("With you, we keep growing."), Text("With your rating, we’ll pass them all. As fast as lightning."))
        }
    }
}

/// Lets Apple's card come. It belongs to the whole window, so it doesn't matter which screen is open.
struct ReviewCard: ViewModifier {
    @ObservedObject private var moment = ReviewMoment.shared
    @Environment(\.requestReview) private var requestReview

    func body(content: Content) -> some View {
        content.onChange(of: moment.asks) {
            #if DEBUG
            if UserDefaults.standard.string(forKey: "auto") != nil { return }
            #endif
            requestReview()
        }
    }
}
