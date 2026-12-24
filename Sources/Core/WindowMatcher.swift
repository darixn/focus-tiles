import CoreGraphics

/// Pairs saved slots with open windows of one app.
public enum WindowMatcher {
    public struct Candidate: Sendable {
        /// Front-to-back position now.
        public var order: Int
        public var frame: CGRect

        public init(order: Int, frame: CGRect) {
            self.order = order
            self.frame = frame
        }
    }

    public struct Target: Sendable {
        public var order: Int
        public var frame: CGRect

        public init(order: Int, frame: CGRect) {
            self.order = order
            self.frame = frame
        }
    }

    /// Returns, for each target, the index of its window or nil. As many targets as possible
    /// are matched; among those pairings the one with the lowest total cost wins.
    public static func match(targets: [Target], candidates: [Candidate]) -> [Int?] {
        let wanted = min(targets.count, candidates.count)
        var result = [Int?](repeating: nil, count: targets.count)
        guard wanted > 0 else { return result }

        // The exact search is exponential in the window count, so fall back when it is large.
        guard candidates.count <= 12, targets.count <= 24 else {
            var free = Set(candidates.indices)
            for (i, target) in targets.enumerated() {
                let pick = free.min {
                    (cost(target, candidates[$0]), $0) < (cost(target, candidates[$1]), $1)
                }
                if let pick {
                    result[i] = pick
                    free.remove(pick)
                }
            }
            return result
        }

        struct Key: Hashable { let target: Int; let used: Int }
        var memo: [Key: (matched: Int, cost: Double, choice: Int?)] = [:]

        func solve(_ i: Int, _ used: Int) -> (matched: Int, cost: Double, choice: Int?) {
            if i == targets.count { return (0, 0, nil) }
            let key = Key(target: i, used: used)
            if let hit = memo[key] { return hit }
            var best = solve(i + 1, used)
            best.choice = nil
            for j in candidates.indices where used & (1 << j) == 0 {
                let rest = solve(i + 1, used | (1 << j))
                let option = (matched: rest.matched + 1,
                              cost: rest.cost + cost(targets[i], candidates[j]),
                              choice: Optional(j))
                if option.matched > best.matched
                    || (option.matched == best.matched && option.cost < best.cost) {
                    best = option
                }
            }
            memo[key] = best
            return best
        }

        var used = 0
        for i in targets.indices {
            if let j = solve(i, used).choice {
                result[i] = j
                used |= 1 << j
            }
        }
        return result
    }

    /// Distance between centres plus size difference, in points, with a smaller penalty
    /// for a change in window order.
    static func cost(_ target: Target, _ candidate: Candidate) -> Double {
        let dx = target.frame.midX - candidate.frame.midX
        let dy = target.frame.midY - candidate.frame.midY
        let size = abs(target.frame.width - candidate.frame.width)
            + abs(target.frame.height - candidate.frame.height)
        return (dx * dx + dy * dy).squareRoot() + size / 2
            + Double(abs(target.order - candidate.order)) * 100
    }
}
