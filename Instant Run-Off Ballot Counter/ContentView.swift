//
//  ContentView.swift
//  Instant Run-Off Ballot Counter
//

import SwiftUI

// MARK: - Main Content View

struct ContentView: View {
    @State private var store: ElectionStore
    @State private var newCandidateName = ""
    @State private var duplicateName: String?
    @State private var showingBallotEntry = false
    @State private var showingResults = false
    @State private var irvResults: [IRVRound] = []
    @State private var candidatePendingRemoval: String?
    @State private var confirmingClearAll = false

    init(store: ElectionStore) {
        _store = State(initialValue: store)
    }

    private var trimmedName: String {
        newCandidateName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text(tr("IRV 计票器", "IRV Counter"))
                    .font(.largeTitle)
                    .fontWeight(.bold)

                // CANDIDATES SECTION
                VStack(alignment: .leading, spacing: 10) {
                    Text(tr("第 1 步：添加候选人", "Step 1: Add Candidates"))
                        .font(.headline)

                    HStack {
                        TextField(tr("候选人姓名", "Candidate name"), text: $newCandidateName)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .onSubmit(addCandidate)
                            .onChange(of: newCandidateName) { duplicateName = nil }

                        Button(tr("添加", "Add"), action: addCandidate)
                            .disabled(trimmedName.isEmpty)
                    }

                    if let duplicateName {
                        Text(tr("「\(duplicateName)」已经在名单里了", "\"\(duplicateName)\" is already on the list"))
                            .font(.caption)
                            .foregroundColor(.red)
                    }

                    if !store.candidates.isEmpty {
                        ScrollView(.horizontal) {
                            HStack {
                                ForEach(store.candidates, id: \.self) { candidate in
                                    HStack {
                                        Text(candidate)
                                            .padding(.horizontal, 8)
                                        Button("×") {
                                            requestRemoval(of: candidate)
                                        }
                                        .foregroundColor(.red)
                                        .accessibilityLabel(tr("移除 \(candidate)", "Remove \(candidate)"))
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
                        Text(tr("第 2 步：录入选票", "Step 2: Enter Ballots"))
                            .font(.headline)
                        Spacer()
                        Text(ballotCountText(store.ballots.count))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Button(tr("新增一张选票", "Add New Ballot")) {
                        showingBallotEntry = true
                    }
                    .disabled(store.candidates.count < 2)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(store.candidates.count >= 2 ? Color.blue : Color.gray)
                    .foregroundColor(.white)
                    .cornerRadius(8)

                    if store.candidates.count < 2 {
                        Text(tr("至少要有 2 位候选人才能开始投票", "Need at least 2 candidates to start voting"))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    if !store.ballots.isEmpty {
                        HStack {
                            NavigationLink(tr("查看和修改选票", "Review & Edit Ballots")) {
                                BallotListView(store: store)
                            }
                            Spacer()
                            Button(tr("清空所有选票", "Clear All Ballots")) {
                                confirmingClearAll = true
                            }
                            .foregroundColor(.red)
                        }
                    }
                }
                .padding(.horizontal)

                Spacer()

                // CALCULATE SECTION
                VStack {
                    Button(tr("计算 IRV 胜者", "Calculate IRV Winner")) {
                        calculateResults()
                    }
                    .disabled(store.ballots.isEmpty || store.candidates.count < 2)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background((!store.ballots.isEmpty && store.candidates.count >= 2) ? Color.green : Color.gray)
                    .foregroundColor(.white)
                    .cornerRadius(8)
                    .font(.title2)

                    if store.ballots.isEmpty && store.candidates.count >= 2 {
                        Text(tr("先录入几张选票", "Enter some ballots first"))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding()
            }
            .navigationTitle(tr("IRV 计票器", "IRV Counter"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheet(isPresented: $showingBallotEntry) {
            BallotEntryView(
                title: tr("新选票", "New Ballot"),
                candidates: store.candidates
            ) { ranking in
                store.addBallot(ranking)
            }
        }
        .sheet(isPresented: $showingResults) {
            ResultsView(rounds: irvResults, candidateOrder: store.candidates)
        }
        .alert(
            tr("移除候选人？", "Remove candidate?"),
            isPresented: Binding(
                get: { candidatePendingRemoval != nil },
                set: { if !$0 { candidatePendingRemoval = nil } }
            ),
            presenting: candidatePendingRemoval
        ) { candidate in
            Button(tr("移除", "Remove"), role: .destructive) {
                store.removeCandidate(candidate)
            }
            Button(tr("取消", "Cancel"), role: .cancel) {}
        } message: { candidate in
            Text(removalMessage(for: candidate))
        }
        .confirmationDialog(
            tr("清空所有选票？", "Clear all ballots?"),
            isPresented: $confirmingClearAll,
            titleVisibility: .visible
        ) {
            Button(tr("清空 \(store.ballots.count) 张选票", "Delete \(ballotCountText(store.ballots.count))"), role: .destructive) {
                store.clearBallots()
            }
            Button(tr("取消", "Cancel"), role: .cancel) {}
        } message: {
            Text(tr("删除后无法恢复。", "This can't be undone."))
        }
    }

    private func addCandidate() {
        switch store.addCandidate(newCandidateName) {
        case .added:
            newCandidateName = ""
            duplicateName = nil
        case .duplicate:
            duplicateName = trimmedName
        case .empty:
            break
        }
    }

    private func requestRemoval(of candidate: String) {
        if store.impactOfRemoving(candidate).onBallots == 0 {
            store.removeCandidate(candidate)
        } else {
            candidatePendingRemoval = candidate
        }
    }

    private func removalMessage(for candidate: String) -> String {
        let impact = store.impactOfRemoving(candidate)
        var text = tr(
            "\(impact.onBallots) 张选票上排了 \(candidate)，移除后会从这些选票上划掉。",
            "\(candidate) is ranked on \(ballotCountText(impact.onBallots)). Removing them takes them off those ballots."
        )
        if impact.emptied > 0 {
            text += tr(
                "其中 \(impact.emptied) 张只排了 \(candidate)，会被删除。",
                " \(ballotCountText(impact.emptied)) ranked only \(candidate) and will be deleted."
            )
        }
        return text
    }

    private func calculateResults() {
        irvResults = IRVEngine.calculateWinner(candidates: store.candidates, ballots: store.ballots)
        showingResults = true
    }
}

// MARK: - Ballot List View

struct BallotListView: View {
    let store: ElectionStore
    @State private var editingBallot: Ballot?

    var body: some View {
        List {
            Section {
                ForEach(Array(store.ballots.enumerated()), id: \.element.id) { index, ballot in
                    Button {
                        editingBallot = ballot
                    } label: {
                        HStack(alignment: .firstTextBaseline) {
                            Text("#\(index + 1)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .frame(width: 36, alignment: .leading)
                            Text(ballot.rankedCandidates.joined(separator: "  ›  "))
                                .foregroundColor(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .swipeActions {
                        Button(tr("删除", "Delete"), role: .destructive) {
                            store.deleteBallots(ids: [ballot.id])
                        }
                    }
                }
            } footer: {
                Text(tr("点一张选票修改排序，向左滑删除。", "Tap a ballot to change its ranking. Swipe left to delete."))
            }
        }
        .overlay {
            if store.ballots.isEmpty {
                Text(tr("还没有选票", "No ballots yet"))
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle(tr("选票（\(store.ballots.count)）", "Ballots (\(store.ballots.count))"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingBallot) { ballot in
            BallotEntryView(
                title: tr("修改选票", "Edit Ballot"),
                candidates: store.candidates,
                initialRanking: ballot.rankedCandidates,
                onDelete: { store.deleteBallots(ids: [ballot.id]) }
            ) { ranking in
                store.updateBallot(id: ballot.id, ranking: ranking)
            }
        }
    }
}

// MARK: - Ballot Entry View

struct BallotEntryView: View {
    let title: String
    let candidates: [String]
    var initialRanking: [String] = []
    /// Shown as a Delete button when editing an existing ballot.
    var onDelete: (() -> Void)? = nil
    let onSave: ([String]) -> Void

    @State private var rankedCandidates: [String] = []
    @State private var loaded = false
    @Environment(\.dismiss) private var dismiss

    var availableCandidates: [String] {
        candidates.filter { !rankedCandidates.contains($0) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text(tr("给候选人排序", "Rank Candidates"))
                    .font(.title2)
                    .fontWeight(.bold)

                Text(tr("按喜欢的顺序依次点候选人", "Tap candidates in order of preference"))
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                // Current ranking
                if !rankedCandidates.isEmpty {
                    VStack(alignment: .leading) {
                        Text(tr("当前排序：", "Current Ballot Ranking:"))
                            .font(.headline)

                        ForEach(Array(rankedCandidates.enumerated()), id: \.element) { index, candidate in
                            HStack {
                                Text("\(index + 1).")
                                    .font(.caption)
                                    .frame(width: 25)
                                Text(candidate)
                                Spacer()
                                Button(tr("移除", "Remove")) {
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
                        Text(tr("可选候选人：", "Available Candidates:"))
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

                if let onDelete {
                    Button(tr("删除这张选票", "Delete This Ballot"), role: .destructive) {
                        onDelete()
                        dismiss()
                    }
                }

                // Action buttons
                HStack(spacing: 20) {
                    Button(tr("取消", "Cancel")) {
                        dismiss()
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(8)

                    Button(tr("保存选票", "Save Ballot")) {
                        onSave(rankedCandidates)
                        dismiss()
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
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                guard !loaded else { return }
                loaded = true
                // Keep only candidates that are still on the list.
                rankedCandidates = initialRanking.filter(candidates.contains)
            }
        }
    }
}

// MARK: - Results View

struct ResultsView: View {
    let rounds: [IRVRound]
    let candidateOrder: [String]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {

                    // Winner announcement
                    if let last = rounds.last, let winner = last.winner {
                        VStack(spacing: 6) {
                            Text(tr("🏆 胜者 🏆", "🏆 WINNER 🏆"))
                                .font(.title)
                                .fontWeight(.bold)
                                .foregroundColor(.green)

                            Text(winner)
                                .font(.title2)
                                .fontWeight(.bold)

                            Text(winnerSummary(last))
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.green.opacity(0.1))
                        .cornerRadius(12)
                    }

                    // Round by round
                    Text(tr("逐轮结果", "Round-by-Round Results"))
                        .font(.headline)

                    ForEach(rounds, id: \.roundNumber) { round in
                        RoundCard(round: round, candidateOrder: candidateOrder)
                    }

                    Text(rulesText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding()
            }
            .navigationTitle(tr("IRV 结果", "IRV Results"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("完成", "Done")) { dismiss() }
                }
            }
        }
    }

    private func winnerSummary(_ round: IRVRound) -> String {
        let votes = round.voteCounts[round.winner ?? ""] ?? 0
        if round.wonByMajority {
            return tr(
                "第 \(round.roundNumber) 轮获得 \(votes) / \(round.totalVotes) 票，过半当选",
                "Won a majority in round \(round.roundNumber) with \(votes) of \(voteCountText(round.totalVotes))"
            )
        }
        return tr(
            "其他候选人都已淘汰，第 \(round.roundNumber) 轮剩下的唯一候选人",
            "Last candidate left after round \(round.roundNumber - 1)"
        )
    }

    private var rulesText: String {
        tr(
            "计票规则：每轮只数每张选票上还在场的第一选择。有人超过半数即当选；否则淘汰票数最少的人，他的选票转给票面上下一个还在场的人。最少票并列时，从上一轮起往前逐轮比较，谁当时票少就淘汰谁；如果每一轮都一样，淘汰候选人名单里排在后面的那位。同样的选票每次都算出同样的结果。",
            "How counting works: each round counts each ballot for its highest-ranked candidate still in the race. A candidate with more than half the votes wins; otherwise the candidate with the fewest votes is eliminated and their ballots move to the next candidate still in the race. If several are tied for fewest, earlier rounds are compared, most recent first, and whoever had fewer votes there is eliminated; if they were level in every round, the one added to the candidate list later is eliminated. The same ballots always give the same result."
        )
    }
}

struct RoundCard: View {
    let round: IRVRound
    let candidateOrder: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(tr("第 \(round.roundNumber) 轮", "Round \(round.roundNumber)"))
                    .font(.headline)
                Spacer()
                Text(tr("共 \(round.totalVotes) 票 · 过半需 \(round.majorityThreshold) 票",
                        "\(voteCountText(round.totalVotes)) · \(round.majorityThreshold) to win"))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            // Vote counts
            ForEach(round.standings(candidateOrder: candidateOrder), id: \.candidate) { row in
                HStack {
                    Text(row.candidate)
                        .strikethrough(round.eliminatedCandidate == row.candidate, color: .red)
                    Spacer()
                    Text(voteCountText(row.votes))
                        .fontWeight(.medium)

                    if round.winner == row.candidate {
                        Text(tr("当选！", "WINNER!"))
                            .font(.caption)
                            .foregroundColor(.green)
                            .fontWeight(.bold)
                    }
                }
            }

            if round.exhaustedBallots > 0 {
                Text(tr("\(round.exhaustedBallots) 张选票已无在场的选择，不再计入",
                        "\(ballotCountText(round.exhaustedBallots)) no longer count (no remaining choices)"))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            if let eliminated = round.eliminatedCandidate {
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("淘汰：\(eliminated)", "Eliminated: \(eliminated)"))
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundColor(.red)

                    if let tieBreak = round.tieBreak {
                        Text(tieBreakText(tieBreak, eliminated: eliminated))
                            .font(.caption)
                            .foregroundColor(.orange)
                    }

                    if let transfer = round.transfer {
                        Text(transferText(transfer))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(8)
    }

    private func tieBreakText(_ tieBreak: TieBreak, eliminated: String) -> String {
        let names = joinedNames(tieBreak.tiedCandidates)
        let fewest = voteCountText(round.voteCounts[eliminated] ?? 0)
        let opening = tr("平局：\(names) 都是最少的 \(fewest)。", "Tie: \(names) all have the fewest votes (\(fewest)). ")
        switch tieBreak.method {
        case .earlierRound(let n):
            return opening + tr(
                "回看第 \(n) 轮，\(eliminated) 当时票更少，所以淘汰 \(eliminated)。",
                "Looking back to round \(n), \(eliminated) had fewer votes then, so \(eliminated) is eliminated."
            )
        case .candidateOrder:
            let reason = round.roundNumber == 1
                ? tr("这是第 1 轮，没有更早的票数可比，", "This is round 1, so there is no earlier count to compare. ")
                : tr("之前每一轮也一样多，", "They were level in every earlier round too. ")
            return opening + reason + tr(
                "按固定规则淘汰候选人名单里排在后面的 \(eliminated)。",
                "By the fixed rule, \(eliminated), added to the candidate list later, is eliminated."
            )
        }
    }

    private func transferText(_ transfer: VoteTransfer) -> String {
        guard transfer.ballotCount > 0 else {
            return tr("\(transfer.from) 没有选票可以转移。", "\(transfer.from) had no ballots to transfer.")
        }
        let order = Dictionary(uniqueKeysWithValues: candidateOrder.enumerated().map { ($1, $0) })
        let parts = transfer.received
            .sorted { $0.value != $1.value ? $0.value > $1.value : (order[$0.key] ?? .max) < (order[$1.key] ?? .max) }
            .map { "\($0.key) +\($0.value)" }
        var text = tr("\(transfer.from) 的 \(transfer.ballotCount) 票转给：", "\(transfer.from)'s \(voteCountText(transfer.ballotCount)) moved to: ")
        if parts.isEmpty {
            text += tr("没有人", "no one")
        } else {
            text += parts.joined(separator: tr("，", ", "))
        }
        if transfer.exhausted > 0 {
            text += tr(
                "；\(transfer.exhausted) 张没有下一个选择，不再计入",
                "; \(ballotCountText(transfer.exhausted)) had no next choice and stop counting"
            )
        }
        return text + tr("。", ".")
    }
}

// MARK: - Preview

#Preview {
    let store = ElectionStore(fileURL: nil)
    for name in ["Alice", "Bob", "Carol"] { store.addCandidate(name) }
    store.addBallot(["Alice", "Bob"])
    store.addBallot(["Bob", "Carol"])
    store.addBallot(["Carol"])
    return ContentView(store: store)
}
