import UIKit

/// Throttled haptics for continuous gestures such as chart scrubbing.
///
/// Reuses one pre-warmed generator (instead of allocating a new one per tick) and
/// enforces a minimum interval between ticks so fast drags across dense data
/// feel like a soft ratchet rather than a buzz.
@MainActor
final class ScrubHaptics {
    private let generator = UISelectionFeedbackGenerator()
    private let minInterval: TimeInterval
    private var lastTick: Date = .distantPast
    private var lastId: AnyHashable?

    init(minInterval: TimeInterval = 0.12) {
        self.minInterval = minInterval
    }

    /// Call when a scrub gesture starts so the Taptic Engine is ready.
    func begin() {
        generator.prepare()
    }

    /// Call on every drag update with the id of the item currently under the finger.
    /// Fires only when the item actually changed and the throttle window has elapsed.
    func move(to id: AnyHashable) {
        guard id != lastId else { return }
        lastId = id

        let now = Date()
        guard now.timeIntervalSince(lastTick) >= minInterval else { return }
        lastTick = now

        generator.selectionChanged()
        generator.prepare()
    }

    /// Call when the gesture ends.
    func end() {
        lastId = nil
    }
}
