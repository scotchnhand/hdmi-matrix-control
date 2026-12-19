import Foundation
import MatrixKit
import Observation

protocol StateCaching: Actor {
    func load(key: String) async -> MatrixState?
    func save(_ state: MatrixState, key: String) async
}

extension DiskStateCache: StateCaching {}

/// Owns the current state, polls the device, and runs user actions --
/// the native equivalent of the web app's `app.js`.
@MainActor
@Observable
final class MatrixStore {
    typealias Connection = ConnectionTracker.Connection

    static let pollInterval: Duration = .seconds(3)

    private(set) var state: MatrixState?
    /// True while `state` is the last saved copy, not live data. The UI dims it
    /// and disables changes until the first live read replaces it.
    private(set) var isShowingCachedState = false
    private let cache: (any StateCaching)?
    @ObservationIgnored private(set) var cacheTask: Task<Void, Never>?

    /// Actor jobs alone need not run FIFO. Keep a single chain across
    /// reconnects so a mismatched load cannot delete a newer write.
    private func enqueue(_ operation: @escaping @MainActor () async -> Void) {
        cacheTask = Task { [previous = cacheTask] in
            await previous?.value
            await operation()
        }
    }

    /// Which host (or demo mode) the current state belongs to; keys the cache file.
    private var cacheKey: String?

    init(cache: (any StateCaching)? = nil) {
        self.cache = cache
    }
    /// Number of user actions in flight. Polls stand down while any are
    /// pending, since the actions' own results are fresher.
    var pendingActions: Int { actions.count }
    private var actions: [UUID: Task<Void, Never>] = [:]
    private var actionRevision = 0
    private var read: Task<MatrixState, Error>?
    var errorMessage: String?
    /// A non-error heads-up, e.g. "the matrix is restarting".
    var notice: String?

    /// Reachability rules live in MatrixKit; the store feeds it results.
    private var tracker = ConnectionTracker()
    private var service: (any MatrixService)?
    private var pollTask: Task<Void, Never>?
    private(set) var recoveryTask: Task<Void, Never>?
    private var pollRevision = 0
    /// Bumped on every connect, so results from a previous service (still in
    /// flight when the user switched hosts) are dropped instead of applied.
    private(set) var generation = 0

    var connection: Connection { tracker.connection }
    /// Failed polls in a row; the UI shows the retry count from this.
    var consecutiveFailures: Int { tracker.consecutiveFailures }
    /// The most recent poll error while still retrying, so the connecting
    /// screen can explain the delay. Cleared by a successful read.
    var lastError: String? { tracker.lastError }
    /// The network problem to explain on screen (no Wi-Fi, Local Network denied), if any.
    var networkIssue: NetworkIssue? { tracker.networkIssue }

    /// Whether the path monitor applies: off in demo mode, which never contacts a device.
    private var checksNetwork = false
    /// The last path snapshot, kept so a connect can apply it even if it arrived first.
    private var latestSnapshot: NetworkPathSnapshot?

    var isBusy: Bool { pendingActions > 0 }

    /// A store already running against the demo matrix, for previews.
    static func preview() -> MatrixStore {
        let store = MatrixStore()
        store.connect(to: MockMatrixClient(latency: .zero))
        Task { await store.refresh() }
        return store
    }

    /// `cacheKey` names the host (or demo mode) this service talks to. If the cache
    /// has a matching copy, it shows at once, dimmed, until live data arrives.
    func connect(to service: any MatrixService, cacheKey: String? = nil, checksNetwork: Bool = false) {
        stopPolling()
        read?.cancel()
        read = nil
        for action in actions.values { action.cancel() }
        actions.removeAll()
        errorMessage = nil
        notice = nil
        generation += 1
        self.cacheKey = cacheKey
        state = nil
        isShowingCachedState = false
        if let cache, let cacheKey {
            enqueue { [weak self, generation] in
                guard self?.generation == generation,
                      let cached = await cache.load(key: cacheKey),
                      let self, self.generation == generation, self.state == nil else { return }
                self.state = cached
                self.isShowingCachedState = true
            }
        }
        tracker.reset()
        self.checksNetwork = checksNetwork
        if checksNetwork, let latestSnapshot {
            tracker.setPathIssue(latestSnapshot.issue)
        } else {
            tracker.setPathIssue(nil)
        }
        self.service = service
    }

    func stopPolling() {
        pollRevision += 1
        pollTask?.cancel()
        pollTask = nil
        recoveryTask?.cancel()
        recoveryTask = nil
    }

    /// SwiftUI owns the lifetime. A replacement can start before the old
    /// task finishes unwinding, so only the current loop can clear its slot.
    func poll() async {
        guard !Task.isCancelled, service != nil else { return }
        stopPolling()
        let revision = pollRevision
        let loop = Task {
            while !Task.isCancelled {
                await refresh()
                if Task.isCancelled { break }
                try? await Task.sleep(for: Self.pollInterval)
            }
        }
        pollTask = loop
        await withTaskCancellationHandler {
            await loop.value
        } onCancel: {
            loop.cancel()
            Task { @MainActor [weak self] in
                guard let self, revision == self.pollRevision else { return }
                self.stopPolling()
            }
        }
        if revision == pollRevision { stopPolling() }
    }

    /// Stores live data as the current state, and saves it when it's new or replaces a
    /// cached copy. The save is what lets a relaunch show this matrix's last state.
    private func applyLive(_ next: MatrixState) {
        let changed = next != state || isShowingCachedState
        state = next
        isShowingCachedState = false
        if changed, let cache, let cacheKey {
            enqueue { await cache.save(next, key: cacheKey) }
        }
    }

    /// Applies a path change from the network monitor. Ignored in demo mode.
    /// When the problem clears, polls again right away instead of waiting out the interval.
    func updateNetwork(_ snapshot: NetworkPathSnapshot) {
        latestSnapshot = snapshot
        guard checksNetwork else { return }
        let wasBlocked = !tracker.shouldPoll
        tracker.setPathIssue(snapshot.issue)
        if wasBlocked, tracker.shouldPoll, let loop = pollTask, !loop.isCancelled {
            let revision = pollRevision
            recoveryTask?.cancel()
            recoveryTask = Task {
                guard revision == pollRevision, !loop.isCancelled else { return }
                await refresh(recoveringFor: loop)
            }
        }
    }

    func refresh() async {
        await refresh(recoveringFor: nil)
    }

    private func refresh(recoveringFor loop: Task<Void, Never>?) async {
        guard !Task.isCancelled, let service, !isBusy, tracker.shouldPoll,
              read == nil || read?.isCancelled == true else { return }
        let generation = generation
        let revision = actionRevision
        let task = Task {
            try Task.checkCancellation()
            guard loop?.isCancelled != true else { throw CancellationError() }
            return try await service.state()
        }
        read = task
        let result = await withTaskCancellationHandler {
            await task.result
        } onCancel: {
            task.cancel()
        }
        guard generation == self.generation, read == task else { return }
        read = nil
        guard !Task.isCancelled, !task.isCancelled, loop?.isCancelled != true, revision == actionRevision else { return }
        switch result {
        case .success(let next):
            applyLive(next)
            tracker.recordSuccess()
        case .failure(let error):
            if !(error is CancellationError) { tracker.recordFailure(error, now: .now) }
        }
    }

    /// Run a command against the device.
    ///
    /// - Parameters:
    ///   - optimistic: applied to `state` immediately so taps feel instant,
    ///     and rolled back if the command fails.
    ///   - expectOffline: the command takes the device offline (reboot, IP
    ///     change); skip the follow-up read and treat failed polls for this
    ///     long as "Connecting…".
    ///   - onSuccess: return false to skip follow-up work against this service.
    ///   - onFinish: releases any reservation even if the task was cancelled.
    @discardableResult
    func perform(
        optimistic: ((inout MatrixState) -> Void)? = nil,
        expectOffline: Duration? = nil,
        onSuccess: (@MainActor () async -> Bool)? = nil,
        onFinish: (@MainActor () -> Void)? = nil,
        _ action: @escaping (any MatrixService) async throws -> Void
    ) -> Task<Void, Never>? {
        // Backstop for the disabled controls: nothing changes while the state is cached.
        guard let service, !isShowingCachedState else { return nil }
        let generation = generation
        let snapshot = state
        if let optimistic, state != nil { optimistic(&state!) }

        actionRevision += 1
        let id = UUID()
        let task = Task {
            defer {
                if generation == self.generation { actions[id] = nil }
                onFinish?()
            }
            guard !Task.isCancelled else { return }
            var followUpRevision: Int?
            do {
                try await action(service)
                guard !Task.isCancelled, generation == self.generation else { return }
                if let onSuccess, await !onSuccess() { return }
                guard generation == self.generation else { return }
                if let expectOffline {
                    tracker.expectOffline(for: expectOffline, now: .now)
                    return
                }
                // Mirror the web API, where every POST returns fresh state --
                // but only from the last action in flight, so an earlier
                // action's read can't clobber a later optimistic update.
                if pendingActions == 1 {
                    followUpRevision = actionRevision
                    let next = try await service.state()
                    guard !Task.isCancelled, generation == self.generation,
                          followUpRevision == actionRevision else { return }
                    applyLive(next)
                    tracker.recordSuccess()
                }
            } catch {
                guard !Task.isCancelled, generation == self.generation else { return }
                if let followUpRevision, followUpRevision != actionRevision { return }
                errorMessage = error.localizedDescription
                if pendingActions == 1 { state = snapshot }
                tracker.actionFailed(error)
            }
        }
        actions[id] = task
        return task
    }

    // MARK: - Actions

    func route(output: Int, to input: Int) {
        perform(optimistic: { $0.updateOutput(output) { $0.inputIndex = input } }) {
            try await $0.setRoute(output: output, input: input)
        }
    }

    func setPower(output: Int, on: Bool) {
        perform(optimistic: { $0.updateOutput(output) { $0.power = on } }) {
            try await $0.setOutputPower(output: output, on: on)
        }
    }

    func setAudio(_ mode: AudioMode, _ source: AudioSource) {
        perform(optimistic: { state in
            switch mode {
            case .arc: state.arc = source
            case .extraction: state.extraction = source
            }
        }) {
            try await $0.setAudio(mode, source: source)
        }
    }

    func setEDID(input: Int, preset: Int) {
        // Skip no-ops: the device's web server is fragile, so don't send it
        // commands that change nothing.
        guard state?.input(input)?.edidPreset != preset else { return }
        perform(optimistic: { state in
            if let i = state.inputs.firstIndex(where: { $0.index == input }) {
                state.inputs[i].edidPreset = preset
            }
        }) {
            try await $0.setEDID(input: input, preset: preset)
        }
    }

    func rename(_ kind: PortKind, index: Int, to name: String) {
        perform { try await $0.rename(kind, index: index, name: name) }
    }

    func reboot() {
        perform(expectOffline: .seconds(30), onSuccess: { [weak self] in
            self?.notice = "The matrix is restarting. It'll reconnect in about 15 seconds."
            return true
        }) {
            try await $0.reboot()
        }
    }

    func factoryReset() {
        perform(expectOffline: .seconds(30), onSuccess: { [weak self] in
            self?.notice = "The matrix is resetting to factory defaults. If it doesn't reconnect, its IP address may have changed."
            return true
        }) {
            try await $0.factoryReset()
        }
    }
}

extension MatrixStateCache {
    /// The app's cache file. UI tests use a throwaway file in the temp directory, cleared
    /// at launch, and seeded with a cached state when `-ui-testing-cached-state` is passed.
    static func forLaunch() -> MatrixStateCache {
        guard CommandLine.arguments.contains("-ui-testing") else {
            let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            return MatrixStateCache(fileURL: caches.appendingPathComponent("HDMIMatrix/last-state.json"))
        }
        let cache = MatrixStateCache(
            fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("HDMIMatrix.UITests.last-state.json")
        )
        cache.clear()
        if CommandLine.arguments.contains("-ui-testing-cached-state") {
            var seeded = MockMatrixClient.initialState()
            seeded.outputs[0].name = "Cached_TV"
            cache.save(seeded, key: MatrixStateCache.key(host: "", demoMode: true))
        }
        return cache
    }
}

extension NetworkPathSnapshot {
    /// A fixed path for UI tests (`-ui-testing-network-issue cellular|offline`), so the
    /// simulator's real network doesn't decide the outcome. Nil in normal launches.
    static func forLaunch() -> NetworkPathSnapshot? {
        let args = CommandLine.arguments
        guard args.contains("-ui-testing"), let index = args.firstIndex(of: "-ui-testing-network-issue"),
              index + 1 < args.count
        else { return nil }
        switch args[index + 1] {
        case "cellular": return NetworkPathSnapshot(isSatisfied: true, usesCellular: true)
        case "offline": return NetworkPathSnapshot(isSatisfied: false)
        default: return nil
        }
    }
}

private extension MatrixState {
    mutating func updateOutput(_ index: Int, _ change: (inout Output) -> Void) {
        if let i = outputs.firstIndex(where: { $0.index == index }) {
            change(&outputs[i])
        }
    }
}
