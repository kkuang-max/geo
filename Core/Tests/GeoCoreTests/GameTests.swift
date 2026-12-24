import XCTest
@testable import GeoCore

final class GameTests: XCTestCase {
    let t0 = 1_790_000_000.0
    let paris = Coordinate(lat: 48.857, lng: 2.352)
    let tokyo = Coordinate(lat: 35.677, lng: 139.65)

    func live(_ ids: [String] = ["a", "b"]) -> Game {
        var g = Game(id: "g1", mode: .live, places: [1, 2], roundSeconds: 60, hostID: "a")
        for i in ids { g.join(id: i, name: i, at: t0 - 10) }
        g.startAt = t0
        return g
    }

    func testDistanceAndScoring() {
        XCTAssertEqual(paris.distance(to: tokyo), 9712, accuracy: 30)
        XCTAssertEqual(Coordinate(lat: 0, lng: 179.9).distance(to: Coordinate(lat: 0, lng: -179.9)), 22.2, accuracy: 0.2)
        XCTAssertEqual(Scoring.points(distanceKm: 0.4), 5000)
        XCTAssertGreaterThan(Scoring.points(distanceKm: 100), Scoring.points(distanceKm: 500))
        XCTAssertLessThan(Scoring.points(distanceKm: 20000), 5)
    }

    func testRoundTripThroughLink() throws {
        var g = live()
        g.join(id: "a", name: "José B", at: t0)
        g.submit(Guess(coordinate: Coordinate(lat: -33.857, lng: -151.215), at: t0 + 12.3), round: 1, playerID: "a")
        g.deadline = t0 + 3600
        g.expected = 7
        let url = try XCTUnwrap(GameCodec.url(for: g))
        XCTAssertEqual(GameCodec.game(from: url), g)
    }

    func testFullChatFitsInALink() throws {
        var g = Game(id: "abcdefgh", mode: .deadline, places: [100, 101, 102, 103, 104], deadline: t0, expected: 32, hostID: "p0000000")
        for n in 0..<32 {
            let id = "p" + String(repeating: "0", count: 7 - String(n).count) + String(n)
            g.join(id: id, name: "Maximilian99", at: t0)
            for r in 0..<5 { g.submit(Guess(coordinate: Coordinate(lat: -89.999, lng: -179.999), at: t0 + Double(r)), round: r, playerID: id) }
        }
        let url = try XCTUnwrap(GameCodec.url(for: g))
        XCTAssertLessThan(url.absoluteString.count, GameCodec.maxLength)
        XCTAssertEqual(GameCodec.game(from: url), g)
    }

    func testRejectsJunk() {
        for s in ["", "hello", "1~a~X~1~1o~~~1~a", "1~a~L~~1o~~~1~a", "1~a~L~1~0~~~1~a", "9~a~L~1~1o~~~1~a"] {
            XCTAssertNil(GameCodec.decode(s), s)
        }
    }

    func testNamesCannotBreakTheFormat() {
        XCTAssertEqual(GameCodec.cleanName("  K~a*t.e_ 🎉 "), "Kate")
    }

    func testMergeIsOrderIndependent() {
        let base = live(["a", "b", "c"])
        var x = base, y = base
        x.submit(Guess(coordinate: paris, at: t0 + 5), round: 0, playerID: "b")
        y.submit(Guess(coordinate: tokyo, at: t0 + 6), round: 0, playerID: "c")
        y.join(id: "d", name: "d", at: t0 + 1)
        var xy = x, yx = y
        xy.merge(y); yx.merge(x)
        XCTAssertEqual(xy, yx)
        XCTAssertEqual(xy.players.count, 4)
        var again = xy; again.merge(x)
        XCTAssertEqual(again, xy)
    }

    func testFirstGuessIsFinal() {
        var g = live()
        g.submit(Guess(coordinate: paris, at: t0 + 5), round: 0, playerID: "a")
        g.submit(Guess(coordinate: tokyo, at: t0 + 9), round: 0, playerID: "a")
        XCTAssertEqual(g.players["a"]?.guesses[0]?.coordinate, paris)
    }

    func testLiveTimetable() {
        var g = live()
        XCTAssertEqual(g.livePhase(at: t0 - 3), .countdown(until: t0))
        XCTAssertEqual(g.livePhase(at: t0 + 59), .playing(round: 0, until: t0 + 60))
        XCTAssertEqual(g.livePhase(at: t0 + 61), .reveal(round: 0, until: t0 + 72))
        XCTAssertEqual(g.livePhase(at: t0 + 73), .playing(round: 1, until: t0 + 132))
        XCTAssertEqual(g.livePhase(at: t0 + 145), .finished)

        // Everyone in: the round ends a second after the last guess.
        g.submit(Guess(coordinate: paris, at: t0 + 10), round: 0, playerID: "a")
        XCTAssertEqual(g.livePhase(at: t0 + 15), .playing(round: 0, until: t0 + 60))
        g.submit(Guess(coordinate: paris, at: t0 + 20), round: 0, playerID: "b")
        XCTAssertEqual(g.livePhase(at: t0 + 22), .reveal(round: 0, until: t0 + 33))
        XCTAssertEqual(g.livePhase(at: t0 + 34), .playing(round: 1, until: t0 + 93))
    }

    func testLatecomerDoesNotHoldUpTheRound() {
        var g = live()
        g.join(id: "late", name: "late", at: t0 + 5)
        g.submit(Guess(coordinate: paris, at: t0 + 10), round: 0, playerID: "a")
        g.submit(Guess(coordinate: paris, at: t0 + 11), round: 0, playerID: "b")
        XCTAssertEqual(g.livePhase(at: t0 + 13), .reveal(round: 0, until: t0 + 24))
    }

    func testLateGuessScoresNothing() {
        var g = live()
        g.submit(Guess(coordinate: paris, at: t0 + 61), round: 0, playerID: "a")
        g.submit(Guess(coordinate: paris, at: t0 + 70), round: 0, playerID: "b")
        XCTAssertNotNil(g.result(for: "a", round: 0, answer: paris))
        XCTAssertNil(g.result(for: "b", round: 0, answer: paris))
    }

    func testDeadlineResultsStayHidden() {
        var g = Game(id: "d", mode: .deadline, places: [1], deadline: t0 + 100, expected: 2, hostID: "a")
        g.join(id: "a", name: "a", at: t0)
        g.submit(Guess(coordinate: paris, at: t0 + 1), round: 0, playerID: "a")
        XCTAssertFalse(g.resultsOpen(at: t0 + 2)) // b has not opened it yet
        XCTAssertTrue(g.resultsOpen(at: t0 + 100))
        g.join(id: "b", name: "b", at: t0 + 3)
        XCTAssertFalse(g.resultsOpen(at: t0 + 4))
        g.submit(Guess(coordinate: tokyo, at: t0 + 5), round: 0, playerID: "b")
        XCTAssertTrue(g.resultsOpen(at: t0 + 6))
    }

    func testStandingsShareRanksOnTies() {
        var g = live(["a", "b", "c"])
        for p in ["a", "b"] { g.submit(Guess(coordinate: paris, at: t0 + 5), round: 0, playerID: p) }
        let s = g.standings(answers: [paris, tokyo], through: 0)
        XCTAssertEqual(s.map(\.rank), [1, 1, 3])
        XCTAssertEqual(s.map(\.total), [5000, 5000, 0])
        XCTAssertEqual(s[2].perRound, [nil, nil])
    }

    func testPickerAvoidsRecentAndRepeats() {
        let all = (0..<20).map { Place(id: $0, file: "", lat: 0, lng: 0, name: "", country: "C\($0 % 6)", author: "", license: "", source: "") }
        let p = PlacePicker.pick(5, from: all, avoiding: Array(0..<10))
        XCTAssertEqual(Set(p).count, 5)
        XCTAssertTrue(p.allSatisfy { $0 >= 10 })
        XCTAssertEqual(Set(p.map { $0 % 6 }).count, 5)
        XCTAssertEqual(PlacePicker.pick(5, from: all, avoiding: Array(0..<20)).count, 5)
    }
}
