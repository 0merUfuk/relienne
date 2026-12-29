import BoardCore
import BoardImport
import Foundation

extension AppModel {
    /// "Needs You" holds what sessions ask for, and new decisions waiting to be looked at.
    var needsCount: Int { needs.count + (newDecisions == nil ? 0 : 1) }

    /// Looks at the game folders and brings in what's new. Safe to ask for at any time.
    func sync() {
        guard options.syncs, let ws = workspace, case .ready = stage else { return }
        if syncClock == nil {
            // New session copies of a game appear in new places, which nothing is watching yet.
            syncClock = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(120))
                    if Task.isCancelled { return }
                    self?.sync()
                }
            }
        }
        guard !syncing else { syncAgain = true; return }
        syncing = true
        Task {
            let result = await Task.detached(priority: .utility) { Result { try Sync.run(ws) } }.value
            syncing = false
            guard case .ready = stage else { return }
            guard ws.url == workspace?.url else { return sync() }
            if case .success(let report) = result {
                lastSyncStatus = Sync.status(ws)
                newDecisions = report.review.decisions.isEmpty ? nil : report.review
                attention()
                watch(report.folders)
                if report.waiting > 0 || report.modelsLeft > 0 {
                    // Models are drawn a few at a time; carry on shortly.
                    let pause = report.modelsLeft > 0 ? 1 : 5
                    Task { try? await Task.sleep(for: .seconds(pause)); sync() }
                }
            }
            if syncAgain { syncAgain = false; sync() }
        }
    }

    private func watch(_ folders: [URL]) {
        guard folders != watchedFolders else { return }
        watchedFolders = folders
        folderWatcher?.stop()
        folderWatcher = folders.isEmpty ? nil : BoardWatcher(folders, latency: 2) { [weak self] in self?.sync() }
    }

    func stopSyncing() {
        syncClock?.cancel(); syncClock = nil
        folderWatcher?.stop(); folderWatcher = nil
        watchedFolders = []; newDecisions = nil; reviewingDecisions = false; oldDecisions = nil
    }

    /// Records the ticked decisions, as yours. The others aren't offered again.
    func decide(_ review: ImportPlan, ticked: [String: Status]) {
        guard let ws = workspace else { return }
        reviewingDecisions = false
        oldDecisions = nil
        newDecisions = nil
        do {
            let report = try Sync.decide(review, ticked: ticked, in: ws)
            if !report.problems.isEmpty { errorMessage = report.problems.prefix(6).joined(separator: "\n") }
        } catch { errorMessage = "\(error)" }
        lastSyncStatus = Sync.status(ws)
        reload()
        sync()
    }

    /// Confirms or dismisses one group of decisions, leaving the remaining groups open to review next.
    func decideGroup(_ group: DecisionGroup, in review: ImportPlan, ticked: [String: Status], old: Bool) {
        guard let ws = workspace else { return }
        let groupIDs = Set(group.decisions.map(\.id))
        let groupTicked = ticked.filter { groupIDs.contains($0.key) }
        do {
            let report = try Sync.decide(group.decisions, ticked: groupTicked, in: ws)
            if !report.problems.isEmpty { errorMessage = report.problems.prefix(6).joined(separator: "\n") }
        } catch { errorMessage = "\(error)"; return }
        var remaining = review
        remaining.decisions.removeAll { groupIDs.contains($0.id) }
        if old {
            oldDecisions = remaining.decisions.isEmpty ? nil : remaining
        } else {
            newDecisions = remaining.decisions.isEmpty ? nil : remaining
            if remaining.decisions.isEmpty { reviewingDecisions = false }
        }
        lastSyncStatus = Sync.status(ws)
        reload()
    }
}
