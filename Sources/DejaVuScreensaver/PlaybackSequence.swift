import Foundation

struct PlaybackSequence {
    private(set) var history: [Int] = []
    private(set) var cursor = -1
    private var bag: [Int] = []
    /// One lap's order, decided once per reset so every lap repeats it.
    private var lapOrder: [Int] = []
    private var itemCount = 0
    private var order: PhotoOrder = .random
    /// History indices where each lap (one pass through the bag) begins.
    private var lapStarts: [Int] = []
    private var startsNewLap = false
    /// Items taken out of this run ("Don't Show Again"); skipped everywhere, including history.
    private var removed: Set<Int> = []

    var current: Int? {
        guard history.indices.contains(cursor) else { return nil }
        return history[cursor]
    }

    var lap: Int { lapStarts.lastIndex { $0 <= cursor }.map { $0 + 1 } ?? 0 }
    var positionInLap: Int {
        guard let start = lapStarts.last(where: { $0 <= cursor }) else { return 0 }
        return history[start...cursor].filter { !removed.contains($0) }.count
    }

    /// `start`: play this index first, then continue in the lap order from there.
    mutating func reset(itemCount: Int, order: PhotoOrder = .random, startingAt start: Int? = nil) {
        self.itemCount = max(0, itemCount)
        self.order = order
        history = []
        cursor = -1
        lapStarts = []
        lapOrder = []
        removed = []
        refillBag()
        // lapOrder is in pop order (last = played first); rotate the play order to begin at start.
        let playOrder = Array(lapOrder.reversed())
        if let start, let index = playOrder.firstIndex(of: start) {
            lapOrder = Array((playOrder[index...] + playOrder[..<index]).reversed())
            bag = lapOrder
        }
    }

    mutating func next() -> Int? {
        guard itemCount > removed.count else { return nil }

        while cursor + 1 < history.count {
            cursor += 1
            if !removed.contains(history[cursor]) { return history[cursor] }
        }

        var next: Int
        repeat {
            if bag.isEmpty { refillBag() }
            guard let popped = bag.popLast() else { return nil }
            next = popped
        } while removed.contains(next)
        history.append(next)
        cursor = history.count - 1
        if startsNewLap {
            lapStarts.append(cursor)
            startsNewLap = false
        }
        return next
    }

    mutating func previous() -> Int? {
        guard let index = history[..<max(cursor, 0)].lastIndex(where: { !removed.contains($0) }) else {
            return current.flatMap { removed.contains($0) ? nil : $0 }
        }
        cursor = index
        return history[index]
    }

    /// Removed items keep their place in the lap order, so restore puts them back where they were.
    mutating func remove(_ item: Int) {
        removed.insert(item)
    }

    func isRemoved(_ item: Int) -> Bool { removed.contains(item) }

    /// Undo of remove: the item plays again, and the cursor goes back to where it was shown.
    mutating func restore(_ item: Int) {
        removed.remove(item)
        if let index = history.lastIndex(of: item) { cursor = index }
    }

    private mutating func refillBag() {
        startsNewLap = true
        if lapOrder.isEmpty {
            let indices = Array(0..<itemCount)
            switch order {
            case .random: lapOrder = indices.shuffled()
            case .chronological: lapOrder = indices.reversed()
            case .reverseChronological: lapOrder = indices
            }
        }
        bag = lapOrder
    }
}
