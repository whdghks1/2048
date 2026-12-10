import Foundation
func check(_ condition: @autoclosure () -> Bool, _ name: String) {
    guard condition() else { fatalError(name) }
    print("PASS: \(name)")
}
check(Game.merge([2,2,2,2]).cells == [4,4,0,0], "pairwise merge")
check(Game.merge([2,2,4,0]).cells == [4,4,0,0], "no chain merge")
check(Game.merge([0,4,0,4]).score == 8, "merge score")
var g = Game(); g.cells[0] = 2; g.cells[1] = 2
check(g.shifted(.left).cells[0] == 4, "left")
check(g.shifted(.right).cells[3] == 4, "right")
g = Game(); g.cells[0] = 2; g.cells[4] = 2
check(g.shifted(.up).cells[0] == 4, "up")
check(g.shifted(.down).cells[12] == 4, "down")
g = Game(); g.cells[0] = 2
let before = g
check(!g.move(.left) && g == before, "no-op does not spawn")
check(g.move(.right) && g.cells.filter { $0 != 0 }.count == 2, "valid move spawns one")
g.cells = [2,4,2,4,4,2,4,2,2,4,2,4,4,2,4,2]
check(g.isOver, "game over")
g.cells[0] = 4
check(!g.isOver, "full board with merge")
g = Game(); g.cells[0] = 1024; g.cells[1] = 1024
check(g.shifted(.left).reached2048, "win")
check(Game.fresh().cells.filter { $0 != 0 }.count == 2, "initial tiles")
let data = try JSONEncoder().encode(g)
check(try! JSONDecoder().decode(Game.self, from: data) == g, "save roundtrip")

g = Game()
g.cells = [2, 2, 4, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
g = g.shifted(.left)
check(g.maxTile == 8 && g.score == 12, "largest tile differs from cumulative score")
g = g.shifted(.right)
check(g.maxTile == 8, "largest tile unchanged by slide")
g = Game(); g.cells[0] = 256; g.cells[1] = 256
check(g.shifted(.left).maxTile == 512, "largest tile after merge")
let restored = try JSONDecoder().decode(Game.self, from: JSONEncoder().encode(g))
check(restored.maxTile == 256, "largest tile restored from saved board")
