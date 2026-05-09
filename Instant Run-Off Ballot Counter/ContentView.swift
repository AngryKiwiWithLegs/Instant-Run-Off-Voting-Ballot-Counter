
//
//  ContentView.swift
//  Instant Run-Off Ballot Counter
//
//  ENHANCED VERSION - Adding IRV functionality to working base
//

import SwiftUI

// MARK: - Data Models (Simple versions)

struct Candidate: Identifiable, Hashable {
    let id = UUID()
    let name: String
}

struct Ballot: Identifiable {
    let id = UUID()
    let rankedCandidates: [String] // Using strings to keep it simple
}

struct IRVRound {
    let roundNumber: Int
    let voteCounts: [String: Int]
    let eliminatedCandidate: String?
    let winner: String?
    let totalVotes: Int
}

// MARK: - IRV Engine (Simplified)

class IRVEngine: ObservableObject {
    func calculateWinner(candidates: [String], ballots: [Ballot]) -> [IRVRound] {
        var rounds: [IRVRound] = []
        var activeCandidates = Set(candidates)
        var roundNumber = 1

        while activeCandidates.count > 1 {
            // Count first preferences
            let voteCounts = countVotes(ballots: ballots, activeCandidates: activeCandidates)
            let totalVotes = voteCounts.values.reduce(0, +)
            let majorityThreshold = totalVotes / 2 + 1

            // Check for winner
            if let winner = voteCounts.first(where: { $0.value >= majorityThreshold })?.key {
                rounds.append(IRVRound(
                    roundNumber: roundNumber,
                    voteCounts: voteCounts,
                    eliminatedCandidate: nil,
                    winner: winner,
                    totalVotes: totalVotes
                ))
                break
            }

            // Find candidate with least votes
            let minVotes = voteCounts.values.min() ?? 0
            let toEliminate = voteCounts.first(where: { $0.value == minVotes })?.key ?? ""

            rounds.append(IRVRound(
                roundNumber: roundNumber,
                voteCounts: voteCounts,
                eliminatedCandidate: toEliminate,
                winner: nil,
                totalVotes: totalVotes
            ))

            // Remove eliminated candidate
            activeCandidates.remove(toEliminate)
            roundNumber += 1

            // Safety check
            if roundNumber > 10 { break }
        }

        // Final winner if only one left
        if activeCandidates.count == 1 && rounds.last?.winner == nil {
            let winner = activeCandidates.first!
            let voteCounts = countVotes(ballots: ballots, activeCandidates: activeCandidates)
            rounds.append(IRVRound(
                roundNumber: roundNumber,
                voteCounts: voteCounts,
                eliminatedCandidate: nil,
                winner: winner,
                totalVotes: voteCounts.values.reduce(0, +)
            ))
        }

        return rounds
    }

    private func countVotes(ballots: [Ballot], activeCandidates: Set<String>) -> [String: Int] {
        var counts: [String: Int] = [:]

        // Initialize counts
        for candidate in activeCandidates {
            counts[candidate] = 0
        }

        // Count first preferences among active candidates
        for ballot in ballots {
            for rankedCandidate in ballot.rankedCandidates {
                if activeCandidates.contains(rankedCandidate) {
                    counts[rankedCandidate, default: 0] += 1
                    break // Count only first active preference
                }
            }
        }

        return counts
    }
}

// MARK: - Main Content View

struct ContentView: View {
    @State private var candidates: [String] = []
    @State private var newCandidateName = ""
    @State private var ballots: [Ballot] = []
    @State private var showingBallotEntry = false
    @State private var showingResults = false
    @State private var irvResults: [IRVRound] = []
    @StateObject private var irvEngine = IRVEngine()

    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                Text("IRV Counter")
                    .font(.largeTitle)
                    .fontWeight(.bold)

                // CANDIDATES SECTION
                VStack(alignment: .leading, spacing: 10) {
                    Text("Step 1: Add Candidates")
                        .font(.headline)

                    HStack {
                        TextField("Candidate name", text: $newCandidateName)
                            .textFieldStyle(RoundedBorderTextFieldStyle())

                        Button("Add") {
                            if !newCandidateName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                candidates.append(newCandidateName.trimmingCharacters(in: .whitespacesAndNewlines))
                                newCandidateName = ""
                            }
                        }
                        .disabled(newCandidateName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    if !candidates.isEmpty {
                        ScrollView(.horizontal) {
                            HStack {
                                ForEach(candidates, id: \.self) { candidate in
                                    HStack {
                                        Text(candidate)
                                            .padding(.horizontal, 8)
                                        Button("×") {
                                            removeCandidate(candidate)
                                        }
                                        .foregroundColor(.red)
                                    }
                                    .padding(8)
                                    .background(Color.blue.opacity(0.1))
                                    .cornerRadius(8)
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                }
                .padding(.horizontal)

                Divider()

                // BALLOTS SECTION
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Step 2: Enter Ballots")
                            .font(.headline)
                        Spacer()
                        Text("\(ballots.count) ballots")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Button("Add New Ballot") {
                        showingBallotEntry = true
                    }
                    .disabled(candidates.count < 2)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(candidates.count >= 2 ? Color.blue : Color.gray)
                    .foregroundColor(.white)
                    .cornerRadius(8)

                    if candidates.count < 2 {
                        Text("Need at least 2 candidates to start voting")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    if !ballots.isEmpty {
                        Button("Clear All Ballots") {
                            ballots.removeAll()
                        }
                        .foregroundColor(.red)
                    }
                }
                .padding(.horizontal)

                Spacer()

                // CALCULATE SECTION
                VStack {
                    Button("Calculate IRV Winner") {
                        calculateResults()
                    }
                    .disabled(ballots.isEmpty || candidates.count < 2)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background((!ballots.isEmpty && candidates.count >= 2) ? Color.green : Color.gray)
                    .foregroundColor(.white)
                    .cornerRadius(8)
                    .font(.title2)

                    if ballots.isEmpty && candidates.count >= 2 {
                        Text("Enter some ballots first")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding()
            }
            .navigationTitle("IRV Counter")
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheet(isPresented: $showingBallotEntry) {
            BallotEntryView(candidates: candidates) { ballot in
                ballots.append(ballot)
            }
        }
        .sheet(isPresented: $showingResults) {
            ResultsView(rounds: irvResults)
        }
    }

    private func removeCandidate(_ candidate: String) {
        candidates.removeAll { $0 == candidate }
        // Remove ballots that reference this candidate
        ballots = ballots.compactMap { ballot in
            let newRanking = ballot.rankedCandidates.filter { $0 != candidate }
            return newRanking.isEmpty ? nil : Ballot(rankedCandidates: newRanking)
        }
    }

    private func calculateResults() {
        irvResults = irvEngine.calculateWinner(candidates: candidates, ballots: ballots)
        showingResults = true
    }
}

// MARK: - Ballot Entry View

struct BallotEntryView: View {
    let candidates: [String]
    let onComplete: (Ballot) -> Void

    @State private var rankedCandidates: [String] = []
    @Environment(\.presentationMode) var presentationMode

    var availableCandidates: [String] {
        candidates.filter { !rankedCandidates.contains($0) }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                Text("Rank Candidates")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("Tap candidates in order of preference")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                // Current ranking
                if !rankedCandidates.isEmpty {
                    VStack(alignment: .leading) {
                        Text("Current Ballot Ranking:")
                            .font(.headline)

                        ForEach(Array(rankedCandidates.enumerated()), id: \.element) { index, candidate in
                            HStack {
                                Text("\(index + 1).")
                                    .font(.caption)
                                    .frame(width: 25)
                                Text(candidate)
                                Spacer()
                                Button("Remove") {
                                    rankedCandidates.removeAll { $0 == candidate }
                                }
                                .font(.caption)
                                .foregroundColor(.red)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(8)
                }

                // Available candidates
                if !availableCandidates.isEmpty {
                    VStack(alignment: .leading) {
                        Text("Available Candidates:")
                            .font(.headline)

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120))], spacing: 10) {
                            ForEach(availableCandidates, id: \.self) { candidate in
                                Button(candidate) {
                                    rankedCandidates.append(candidate)
                                }
                                .padding()
                                .frame(maxWidth: .infinity)
                                .background(Color.blue.opacity(0.1))
                                .cornerRadius(8)
                            }
                        }
                    }
                }

                Spacer()

                // Action buttons
                HStack(spacing: 20) {
                    Button("Cancel") {
                        presentationMode.wrappedValue.dismiss()
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(8)

                    Button("Save Ballot") {
                        let ballot = Ballot(rankedCandidates: rankedCandidates)
                        onComplete(ballot)
                        presentationMode.wrappedValue.dismiss()
                    }
                    .disabled(rankedCandidates.isEmpty)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(rankedCandidates.isEmpty ? Color.gray : Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(8)
                }
            }
            .padding()
            .navigationTitle("New Ballot")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Results View

struct ResultsView: View {
    let rounds: [IRVRound]
    @Environment(\.presentationMode) var presentationMode

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {

                    // Winner announcement
                    if let winner = rounds.last?.winner {
                        VStack {
                            Text("🏆 WINNER 🏆")
                                .font(.title)
                                .fontWeight(.bold)
                                .foregroundColor(.green)

                            Text(winner)
                                .font(.title2)
                                .fontWeight(.bold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.green.opacity(0.1))
                        .cornerRadius(12)
                    }

                    // Round by round
                    Text("Round-by-Round Results")
                        .font(.headline)

                    ForEach(rounds.indices, id: \.self) { index in
                        let round = rounds[index]

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Round \(round.roundNumber)")
                                    .font(.headline)
                                Spacer()
                                Text("\(round.totalVotes) total votes")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            // Vote counts
                            ForEach(round.voteCounts.sorted(by: { $0.value > $1.value }), id: \.key) { candidate, votes in
                                HStack {
                                    Text(candidate)
                                    Spacer()
                                    Text("\(votes) votes")
                                        .fontWeight(.medium)

                                    if round.winner == candidate {
                                        Text("WINNER!")
                                            .font(.caption)
                                            .foregroundColor(.green)
                                            .fontWeight(.bold)
                                    }
                                }
                            }

                            if let eliminated = round.eliminatedCandidate {
                                Text("Eliminated: \(eliminated)")
                                    .font(.caption)
                                    .foregroundColor(.red)
                                    .italic()
                            }
                        }
                        .padding()
                        .background(Color(.systemGray6))
                        .cornerRadius(8)
                    }
                }
                .padding()
            }
            .navigationTitle("IRV Results")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button("Done") {
                presentationMode.wrappedValue.dismiss()
            })
        }
    }
}

// MARK: - Preview

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}

