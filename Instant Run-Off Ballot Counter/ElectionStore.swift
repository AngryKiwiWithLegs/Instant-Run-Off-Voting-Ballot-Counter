//
//  ElectionStore.swift
//  Instant Run-Off Ballot Counter
//
//  Keeps candidates and ballots on the device, so closing the app
//  does not lose them. Everything is saved to one JSON file after each change.
//

import Foundation
import Observation

struct SavedElection: Codable, Equatable {
    var version = 1
    var candidates: [String] = []
    var ballots: [Ballot] = []
}

@Observable
final class ElectionStore {
    private(set) var candidates: [String]
    private(set) var ballots: [Ballot]

    @ObservationIgnored private let fileURL: URL?

    /// - Parameter fileURL: where to save. `nil` keeps everything in memory (previews).
    init(fileURL: URL? = ElectionStore.defaultFileURL) {
        self.fileURL = fileURL
        let saved = ElectionStore.load(from: fileURL)
        candidates = saved.candidates
        ballots = saved.ballots
    }

    static var defaultFileURL: URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return dir.appendingPathComponent("election.json")
    }

    // MARK: Candidates

    enum AddCandidateResult: Equatable { case added, empty, duplicate }

    @discardableResult
    func addCandidate(_ rawName: String) -> AddCandidateResult {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return .empty }
        if candidates.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            return .duplicate
        }
        candidates.append(name)
        save()
        return .added
    }

    /// How many ballots rank this candidate, and how many would be left empty
    /// (and therefore deleted) if the candidate were removed.
    func impactOfRemoving(_ candidate: String) -> (onBallots: Int, emptied: Int) {
        let affected = ballots.filter { $0.rankedCandidates.contains(candidate) }
        let emptied = affected.filter { $0.rankedCandidates.allSatisfy { $0 == candidate } }
        return (affected.count, emptied.count)
    }

    /// Removes the candidate and takes them off every ballot.
    /// Ballots that ranked no one else are deleted.
    func removeCandidate(_ candidate: String) {
        candidates.removeAll { $0 == candidate }
        ballots = ballots.compactMap { ballot in
            var ballot = ballot
            ballot.rankedCandidates.removeAll { $0 == candidate }
            return ballot.rankedCandidates.isEmpty ? nil : ballot
        }
        save()
    }

    // MARK: Ballots

    func addBallot(_ ranking: [String]) {
        guard !ranking.isEmpty else { return }
        ballots.append(Ballot(rankedCandidates: ranking))
        save()
    }

    /// Replaces a saved ballot's ranking. An empty ranking deletes the ballot.
    func updateBallot(id: UUID, ranking: [String]) {
        guard let index = ballots.firstIndex(where: { $0.id == id }) else { return }
        if ranking.isEmpty {
            ballots.remove(at: index)
        } else {
            ballots[index].rankedCandidates = ranking
        }
        save()
    }

    func deleteBallots(ids: Set<UUID>) {
        ballots.removeAll { ids.contains($0.id) }
        save()
    }

    func clearBallots() {
        ballots.removeAll()
        save()
    }

    // MARK: Saving

    private func save() {
        guard let fileURL else { return }
        let snapshot = SavedElection(candidates: candidates, ballots: ballots)
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            print("ElectionStore: could not save: \(error)")
        }
    }

    private static func load(from fileURL: URL?) -> SavedElection {
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else { return SavedElection() }
        do {
            return try JSONDecoder().decode(SavedElection.self, from: data)
        } catch {
            // Keep the unreadable file instead of overwriting it on the next save.
            let backup = fileURL.deletingPathExtension().appendingPathExtension("unreadable.json")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.moveItem(at: fileURL, to: backup)
            print("ElectionStore: could not read saved data, moved it to \(backup.lastPathComponent): \(error)")
            return SavedElection()
        }
    }
}
