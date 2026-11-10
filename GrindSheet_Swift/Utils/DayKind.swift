import Foundation

/// A best guess at what kind of day a set of lifts was ("Push day", "Leg day", "Full body"),
/// from the categories trained. Returns nil when there's nothing to say.
///
/// It reads category *names*, so it understands the usual set (Chest, Back, Shoulders, Arms, Legs,
/// Core) and falls back to naming the categories for anything custom.
enum DayKind {
    static func label(forCategoryNames names: [String]) -> String? {
        var seen: [String] = []
        for name in names {
            let trimmed = name.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty, !seen.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                seen.append(trimmed)
            }
        }
        guard !seen.isEmpty else { return nil }
        
        let set = Set(seen.map { $0.lowercased() })
        let known: Set<String> = ["chest", "back", "shoulders", "arms", "legs", "core"]
        
        // Anything custom: just name what was trained
        guard set.isSubset(of: known) else {
            if seen.count == 1 { return "\(seen[0]) day" }
            return seen.count == 2 ? seen.joined(separator: " & ") : "Full body"
        }
        
        if set.count == 1, let only = seen.first {
            return only.lowercased() == "legs" ? "Leg day" : "\(only) day"
        }
        
        let upper = set.intersection(["chest", "back", "shoulders", "arms"])
        if set.contains("legs") {
            // Legs with at least two upper-body groups is a full-body day; legs (+ core) is a leg day
            return upper.count >= 2 ? "Full body" : (upper.isEmpty ? "Leg day" : "Legs & \(upper.first!.capitalized)")
        }
        
        let pushes = set.contains("chest") || set.contains("shoulders")
        let pulls = set.contains("back")
        switch (pushes, pulls) {
        case (true, true): return "Upper body"
        case (true, false): return set.isSubset(of: ["chest", "shoulders", "arms", "core"]) ? "Push day" : nil
        case (false, true): return set.isSubset(of: ["back", "arms", "core"]) ? "Pull day" : nil
        case (false, false): return set.contains("arms") && set.contains("core") ? "Arms & Core" : nil
        }
    }
}
