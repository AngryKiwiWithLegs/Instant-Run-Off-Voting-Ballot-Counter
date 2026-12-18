//
//  Instant_Run_Off_Ballot_CounterTests.swift
//  Instant Run-Off Ballot CounterTests
//

import Foundation
import Testing
@testable import Instant_Run_Off_Ballot_Counter

private func ballots(_ rankings: [[String]]) -> [Ballot] {
    rankings.map { Ballot(rankedCandidates: $0) }
}

private func repeated(_ ranking: [String], _ times: Int) -> [[String]] {
    Array(repeating: ranking, count: times)
}

// MARK: - Counting

struct IRVEngineTests {

    @Test func majorityInFirstRound() {
        let rounds = IRVEngine.calculateWinner(
            candidates: ["A", "B", "C"],
            ballots: ballots(repeated(["A"], 3) + [["B"], ["C"]])
        )
        #expect(rounds.count == 1)
        #expect(rounds[0].winner == "A")
        #expect(rounds[0].wonByMajority)
        #expect(rounds[0].majorityThreshold == 3)
    }

    @Test func transferShowsWhereVotesWent() {
        // A 4, B 3, C 2 (C's voters: one prefers B next, one has no next choice).
        let rounds = IRVEngine.calculateWinner(
            candidates: ["A", "B", "C"],
            ballots: ballots(repeated(["A"], 4) + repeated(["B", "A"], 3) + [["C", "B"], ["C"]])
        )
        #expect(rounds[0].eliminatedCandidate == "C")
        #expect(rounds[0].tieBreak == nil)
        #expect(rounds[0].transfer == VoteTransfer(from: "C", ballotCount: 2, received: ["B": 1], exhausted: 1))
        #expect(rounds[1].voteCounts == ["A": 4, "B": 4])
        #expect(rounds[1].exhaustedBallots == 1)
        #expect(rounds[1].totalVotes == 8)
    }

    @Test func nextRoundEqualsThisRoundPlusTransfers() {
        let rankings: [[String]] = [
            ["A", "B", "C", "D"], ["B", "C"], ["C", "D", "A"], ["D"], ["A", "D"],
            ["B", "A"], ["C", "B"], ["D", "C", "B"], ["A"], ["B", "D"], ["C"], ["D", "A"],
        ]
        let rounds = IRVEngine.calculateWinner(candidates: ["A", "B", "C", "D"], ballots: ballots(rankings))
        for (round, next) in zip(rounds, rounds.dropFirst()) {
            let out = try! #require(round.eliminatedCandidate)
            let transfer = try! #require(round.transfer)
            #expect(transfer.ballotCount == round.voteCounts[out])
            #expect(transfer.ballotCount == transfer.received.values.reduce(0, +) + transfer.exhausted)
            for (candidate, votes) in next.voteCounts {
                #expect(votes == round.voteCounts[candidate]! + (transfer.received[candidate] ?? 0))
            }
            #expect(next.exhaustedBallots == round.exhaustedBallots + transfer.exhausted)
        }
    }

    @Test func tieForLastBrokenByEarlierRound() {
        // Round 1: A 3, B 2, C 1 -> C out, C's vote goes to B.
        // Round 2: A 3, B 3 -> tied; in round 1 B had fewer, so B is out.
        let rounds = IRVEngine.calculateWinner(
            candidates: ["A", "B", "C"],
            ballots: ballots(repeated(["A"], 3) + repeated(["B"], 2) + [["C", "B"]])
        )
        #expect(rounds.count == 3)
        #expect(rounds[1].eliminatedCandidate == "B")
        #expect(rounds[1].tieBreak == TieBreak(tiedCandidates: ["A", "B"], method: .earlierRound(1)))
        #expect(rounds[2].winner == "A")
        #expect(rounds[2].wonByMajority)
    }

    @Test func tieInFirstRoundEliminatesCandidateAddedLater() {
        let input = ballots(repeated(["A"], 2) + [["B", "A"], ["C", "A"]])
        let rounds = IRVEngine.calculateWinner(candidates: ["A", "B", "C"], ballots: input)
        #expect(rounds[0].eliminatedCandidate == "C")
        #expect(rounds[0].tieBreak == TieBreak(tiedCandidates: ["B", "C"], method: .candidateOrder))

        // Listing the candidates the other way round flips who goes out.
        let flipped = IRVEngine.calculateWinner(candidates: ["A", "C", "B"], ballots: input)
        #expect(flipped[0].eliminatedCandidate == "B")
    }

    @Test func sameInputAlwaysSameResult() {
        let input = ballots([["A"], ["B"], ["C"], ["D"], ["E"], ["F"]])
        let first = IRVEngine.calculateWinner(candidates: ["A", "B", "C", "D", "E", "F"], ballots: input)
        for _ in 0..<50 {
            #expect(IRVEngine.calculateWinner(candidates: ["A", "B", "C", "D", "E", "F"], ballots: input) == first)
        }
        #expect(first.last?.winner == "A")
    }

    @Test func noRoundLimit() {
        // Candidate k gets k first-choice votes, 15 candidates -> 14 rounds.
        let names = (1...15).map { "C\($0)" }
        let rankings = names.enumerated().flatMap { index, name in repeated([name], index + 1) }
        let rounds = IRVEngine.calculateWinner(candidates: names, ballots: ballots(rankings))
        #expect(rounds.count == 14)
        #expect(rounds.last?.winner == "C15")
        #expect(rounds.dropLast().compactMap(\.eliminatedCandidate) == Array(names.prefix(13)))
    }

    @Test func finalTieLevelInEveryRound() {
        // A 2, B 2, C 1 and C's ballot has no next choice; then A 2 v B 2 tie,
        // level in round 1 too, so B (added later) goes out and A is left.
        let rounds = IRVEngine.calculateWinner(
            candidates: ["A", "B", "C"],
            ballots: ballots(repeated(["A"], 2) + repeated(["B"], 2) + [["C"]])
        )
        #expect(rounds[1].tieBreak?.method == .candidateOrder)
        #expect(rounds.last?.winner == "A")
        #expect(rounds.last?.wonByMajority == true)
    }

    @Test func candidateWithNoVotesIsCountedAsZero() {
        let rounds = IRVEngine.calculateWinner(candidates: ["A", "B", "C"], ballots: ballots([["A"], ["A"], ["B"]]))
        #expect(rounds[0].voteCounts["C"] == 0)
        #expect(rounds[0].winner == "A")
    }

    @Test func standingsOrderIsStable() {
        let rounds = IRVEngine.calculateWinner(candidates: ["B", "A", "C"], ballots: ballots([["A"], ["B"], ["C"], ["C"]]))
        let order = rounds[0].standings(candidateOrder: ["B", "A", "C"]).map(\.candidate)
        #expect(order == ["C", "B", "A"])
    }
}

// MARK: - Saving

struct ElectionStoreTests {

    private func tempURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("election.json")
    }

    @Test func savesAndReloads() {
        let url = tempURL()
        let store = ElectionStore(fileURL: url)
        store.addCandidate("Alice")
        store.addCandidate("Bob")
        store.addBallot(["Bob", "Alice"])
        store.addBallot(["Alice"])

        let reopened = ElectionStore(fileURL: url)
        #expect(reopened.candidates == ["Alice", "Bob"])
        #expect(reopened.ballots == store.ballots)
    }

    @Test func editAndDeleteBallots() {
        let url = tempURL()
        let store = ElectionStore(fileURL: url)
        store.addCandidate("Alice")
        store.addCandidate("Bob")
        store.addBallot(["Alice"])
        store.addBallot(["Bob"])
        let first = store.ballots[0].id

        store.updateBallot(id: first, ranking: ["Bob", "Alice"])
        #expect(ElectionStore(fileURL: url).ballots[0].rankedCandidates == ["Bob", "Alice"])
        #expect(ElectionStore(fileURL: url).ballots[0].id == first)

        store.deleteBallots(ids: [first])
        #expect(ElectionStore(fileURL: url).ballots.map(\.rankedCandidates) == [["Bob"]])

        store.clearBallots()
        #expect(ElectionStore(fileURL: url).ballots.isEmpty)
    }

    @Test func rejectsDuplicateAndEmptyNames() {
        let store = ElectionStore(fileURL: nil)
        #expect(store.addCandidate("  Alice ") == .added)
        #expect(store.addCandidate("alice") == .duplicate)
        #expect(store.addCandidate("   ") == .empty)
        #expect(store.candidates == ["Alice"])
    }

    @Test func removingCandidateUpdatesBallots() {
        let store = ElectionStore(fileURL: nil)
        ["A", "B", "C"].forEach { store.addCandidate($0) }
        store.addBallot(["A", "B"])
        store.addBallot(["B"])
        store.addBallot(["C"])

        let impact = store.impactOfRemoving("B")
        #expect(impact.onBallots == 2)
        #expect(impact.emptied == 1)

        store.removeCandidate("B")
        #expect(store.candidates == ["A", "C"])
        #expect(store.ballots.map(\.rankedCandidates) == [["A"], ["C"]])
    }

    @Test func unreadableFileIsKeptAside() throws {
        let url = tempURL()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)

        let store = ElectionStore(fileURL: url)
        #expect(store.ballots.isEmpty)
        let backup = url.deletingPathExtension().appendingPathExtension("unreadable.json")
        #expect(FileManager.default.fileExists(atPath: backup.path))
    }
}

// MARK: - Language

struct LocalizationTests {
    @Test func detectsChinese() {
        #expect(AppLanguage.isChinese("zh-Hans-CN"))
        #expect(AppLanguage.isChinese("zh-Hant"))
        #expect(!AppLanguage.isChinese("en-US"))
        #expect(!AppLanguage.isChinese(nil))
    }
}
