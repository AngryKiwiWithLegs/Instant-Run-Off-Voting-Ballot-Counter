//
//  IRVEngine.swift
//  Instant Run-Off Ballot Counter
//
//  The counting rules. Foundation only (no SwiftUI), so the same file
//  can be compiled and tested anywhere.
//

import Foundation

// MARK: - Ballot

struct Ballot: Identifiable, Codable, Hashable {
    var id: UUID
    /// Candidate names, most preferred first. A ballot may rank only some candidates.
    var rankedCandidates: [String]

    init(id: UUID = UUID(), rankedCandidates: [String]) {
        self.id = id
        self.rankedCandidates = rankedCandidates
    }
}

// MARK: - Round results

/// How a tie for last place was broken.
enum TieBreakMethod: Equatable {
    /// The tied candidates' counts in an earlier round decided it:
    /// whoever had fewer votes in that round is eliminated.
    case earlierRound(Int)
    /// The candidates were tied in every round so far, so the one
    /// added to the candidate list last is eliminated.
    case candidateOrder
}

struct TieBreak: Equatable {
    /// Every candidate tied for fewest votes this round, in candidate-list order.
    let tiedCandidates: [String]
    let method: TieBreakMethod
}

/// Where the eliminated candidate's ballots went.
struct VoteTransfer: Equatable {
    let from: String
    /// Ballots that were counting for `from` when it was eliminated.
    let ballotCount: Int
    /// Ballots moved to each remaining candidate (only candidates that received any).
    let received: [String: Int]
    /// Ballots with no remaining candidate ranked; they stop counting.
    let exhausted: Int
}

struct IRVRound: Equatable {
    let roundNumber: Int
    /// Votes for every candidate still in the race this round.
    let voteCounts: [String: Int]
    /// Ballots counting for someone this round.
    let totalVotes: Int
    /// Ballots that no longer count (all their ranked candidates are out).
    let exhaustedBallots: Int
    /// Votes needed to win this round: more than half of `totalVotes`.
    let majorityThreshold: Int
    let eliminatedCandidate: String?
    let tieBreak: TieBreak?
    let transfer: VoteTransfer?
    let winner: String?
    /// True when the winner passed the majority threshold; false when they
    /// won by being the last candidate left.
    let wonByMajority: Bool

    /// Candidates ordered by votes (most first), ties in candidate-list order.
    func standings(candidateOrder: [String]) -> [(candidate: String, votes: Int)] {
        let position = Dictionary(uniqueKeysWithValues: candidateOrder.enumerated().map { ($1, $0) })
        return voteCounts
            .map { (candidate: $0.key, votes: $0.value) }
            .sorted {
                if $0.votes != $1.votes { return $0.votes > $1.votes }
                return (position[$0.candidate] ?? .max) < (position[$1.candidate] ?? .max)
            }
    }
}

// MARK: - Engine

enum IRVEngine {
    /// Runs instant-runoff counting until one candidate has a majority of the
    /// ballots still counting, or only one candidate is left.
    ///
    /// Tie for last place: look back at earlier rounds, most recent first,
    /// and eliminate whoever had fewer votes there. If they were level in every
    /// round, eliminate the one added to the candidate list last. The result is
    /// the same every time for the same input.
    static func calculateWinner(candidates: [String], ballots: [Ballot]) -> [IRVRound] {
        let order = uniqueInOrder(candidates)
        guard !order.isEmpty else { return [] }

        var rounds: [IRVRound] = []
        var active = order
        var roundNumber = 1

        while true {
            let activeSet = Set(active)
            let counts = countVotes(ballots: ballots, active: activeSet)
            let total = counts.values.reduce(0, +)
            let exhausted = ballots.count - total
            let threshold = total / 2 + 1

            if active.count == 1 {
                rounds.append(IRVRound(
                    roundNumber: roundNumber, voteCounts: counts, totalVotes: total,
                    exhaustedBallots: exhausted, majorityThreshold: threshold,
                    eliminatedCandidate: nil, tieBreak: nil, transfer: nil,
                    winner: active[0], wonByMajority: total > 0 && (counts[active[0]] ?? 0) >= threshold
                ))
                break
            }

            if total > 0, let winner = active.first(where: { (counts[$0] ?? 0) >= threshold }) {
                rounds.append(IRVRound(
                    roundNumber: roundNumber, voteCounts: counts, totalVotes: total,
                    exhaustedBallots: exhausted, majorityThreshold: threshold,
                    eliminatedCandidate: nil, tieBreak: nil, transfer: nil,
                    winner: winner, wonByMajority: true
                ))
                break
            }

            let (loser, tieBreak) = pickElimination(active: active, counts: counts, earlierRounds: rounds)
            let transfer = transferOf(loser, ballots: ballots, active: activeSet)

            rounds.append(IRVRound(
                roundNumber: roundNumber, voteCounts: counts, totalVotes: total,
                exhaustedBallots: exhausted, majorityThreshold: threshold,
                eliminatedCandidate: loser, tieBreak: tieBreak, transfer: transfer,
                winner: nil, wonByMajority: false
            ))

            active.removeAll { $0 == loser }
            roundNumber += 1
        }

        return rounds
    }

    // MARK: Helpers

    /// The candidate a ballot currently counts for, if any.
    static func currentChoice(of ballot: Ballot, active: Set<String>) -> String? {
        ballot.rankedCandidates.first(where: active.contains)
    }

    static func countVotes(ballots: [Ballot], active: Set<String>) -> [String: Int] {
        var counts = Dictionary(uniqueKeysWithValues: active.map { ($0, 0) })
        for ballot in ballots {
            if let choice = currentChoice(of: ballot, active: active) {
                counts[choice, default: 0] += 1
            }
        }
        return counts
    }

    /// Chooses who is eliminated this round and, if it took a tie-break, how.
    static func pickElimination(
        active: [String],
        counts: [String: Int],
        earlierRounds: [IRVRound]
    ) -> (String, TieBreak?) {
        let fewest = active.map { counts[$0] ?? 0 }.min() ?? 0
        let tied = active.filter { (counts[$0] ?? 0) == fewest }
        if tied.count == 1 { return (tied[0], nil) }

        // Look back, most recent round first.
        var remaining = tied
        for round in earlierRounds.reversed() {
            let earlierFewest = remaining.map { round.voteCounts[$0] ?? 0 }.min() ?? 0
            remaining = remaining.filter { (round.voteCounts[$0] ?? 0) == earlierFewest }
            if remaining.count == 1 {
                return (remaining[0], TieBreak(tiedCandidates: tied, method: .earlierRound(round.roundNumber)))
            }
        }

        // Level in every round: the one added last goes out.
        return (remaining.last!, TieBreak(tiedCandidates: tied, method: .candidateOrder))
    }

    static func transferOf(_ eliminated: String, ballots: [Ballot], active: Set<String>) -> VoteTransfer {
        var remaining = active
        remaining.remove(eliminated)
        var received: [String: Int] = [:]
        var moved = 0
        var exhausted = 0
        for ballot in ballots where currentChoice(of: ballot, active: active) == eliminated {
            moved += 1
            if let next = currentChoice(of: ballot, active: remaining) {
                received[next, default: 0] += 1
            } else {
                exhausted += 1
            }
        }
        return VoteTransfer(from: eliminated, ballotCount: moved, received: received, exhausted: exhausted)
    }

    private static func uniqueInOrder(_ names: [String]) -> [String] {
        var seen = Set<String>()
        return names.filter { seen.insert($0).inserted }
    }
}
