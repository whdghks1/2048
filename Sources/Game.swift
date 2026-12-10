import Foundation

enum Direction: CaseIterable { case left, right, up, down }

struct Game: Codable, Equatable {
    var cells = Array(repeating: 0, count: 16)
    var score = 0
    var maxTile: Int { cells.max() ?? 0 }
    var reached2048: Bool { maxTile >= 2048 }
    var isOver: Bool { !Direction.allCases.contains { shifted($0).cells != cells } }
    var isValid: Bool {
        cells.count == 16 && score >= 0 && cells.allSatisfy { $0 == 0 || ($0 >= 2 && ($0 & ($0 - 1)) == 0) }
    }

    static func fresh() -> Game {
        var game = Game()
        game.spawn(); game.spawn()
        return game
    }

    static func merge(_ line: [Int]) -> (cells: [Int], score: Int) {
        let values = line.filter { $0 != 0 }
        var result: [Int] = [], points = 0, i = 0
        while i < values.count {
            if i + 1 < values.count && values[i] == values[i + 1] {
                let tile = values[i] * 2
                result.append(tile); points += tile; i += 2
            } else {
                result.append(values[i]); i += 1
            }
        }
        result += Array(repeating: 0, count: line.count - result.count)
        return (result, points)
    }

    func shifted(_ direction: Direction) -> Game {
        var next = self
        for i in 0..<4 {
            let indices = (0..<4).map { j -> Int in
                switch direction {
                case .left: return i * 4 + j
                case .right: return i * 4 + 3 - j
                case .up: return j * 4 + i
                case .down: return (3 - j) * 4 + i
                }
            }
            let merged = Self.merge(indices.map { cells[$0] })
            for (index, value) in zip(indices, merged.cells) { next.cells[index] = value }
            next.score += merged.score
        }
        return next
    }

    @discardableResult mutating func move(_ direction: Direction) -> Bool {
        let next = shifted(direction)
        guard next.cells != cells else { return false }
        self = next
        spawn()
        return true
    }

    private mutating func spawn() {
        guard let index = cells.indices.filter({ cells[$0] == 0 }).randomElement() else { return }
        cells[index] = Int.random(in: 0..<10) == 0 ? 4 : 2
    }
}
