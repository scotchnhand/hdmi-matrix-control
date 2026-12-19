import Foundation
import MatrixKit
import Observation

/// Owns the current state, polls the device, and runs user actions --
/// the native equivalent of the web app's `app.js`.
@MainActor
@Observable
final class MatrixStore {
    typealias Connection = ConnectionTracker.Connection

    static let pollInterval: Duration = .seconds(3)

    private(set) var state: MatrixState?
    /// Number of user actions in flight. Polls stand down while any are
    /// pending, since the actions' own results are fresher.
    private(set) var pendingActions = 0
    var errorMessage: String?
    /// A non-error heads-up, e.g. "the matrix is restarting".
    var notice: String?

    /// Reachability rules live in MatrixKit; the store feeds it results.
    private var tracker = ConnectionTracker()
    private var service: (any MatrixService)?
    private var pollTask: Task<Void, Never>?
    /// Bumped on every connect, so results from a previous service (still in
    /// flight when the user switched hosts) are dropped instead of applied.
    private var generation = 0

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
        return store
    }

    func connect(using settings: ConnectionSettings) {
        connect(to: settings.makeService(), checksNetwork: !settings.demoMode)
    }

    func connect(to service: any MatrixService, checksNetwork: Bool = false) {
        pollTask?.cancel()
        generation += 1
        state = nil
        tracker.reset()
        self.checksNetwork = checksNetwork
        if checksNetwork, let latestSnapshot {
            tracker.setPathIssue(latestSnapshot.issue)
        } else {
            tracker.setPathIssue(nil)
        }
        self.service = service
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.refresh()
                try? await Task.sleep(for: Self.pollInterval)
            }
        }
    }

    /// Applies a path change from the network monitor. Ignored in demo mode.
    /// When the problem clears, polls again right away instead of waiting out the interval.
    func updateNetwork(_ snapshot: NetworkPathSnapshot) {
        latestSnapshot = snapshot
        guard checksNetwork else { return }
        let wasBlocked = !tracker.shouldPoll
        tracker.setPathIssue(snapshot.issue)
        if wasBlocked, tracker.shouldPoll {
            Task { await refresh() }
        }
    }

    func refresh() async {
        guard let service, !isBusy, tracker.shouldPoll else { return }
        let generation = generation
        do {
            let next = try await service.state()
            guard generation == self.generation, !isBusy else { return }
            state = next
            tracker.recordSuccess()
        } catch {
            guard generation == self.generation else { return }
            // Failures are counted in the tracker; the last known state stays
            // on screen until the connection is reported lost.
            tracker.recordFailure(error, now: .now)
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
    ///   - onSuccess: runs on the main actor after the command succeeds.
    func perform(
        optimistic: ((inout MatrixState) -> Void)? = nil,
        expectOffline: Duration? = nil,
        onSuccess: (() -> Void)? = nil,
        _ action: @escaping (any MatrixService) async throws -> Void
    ) {
        guard let service else { return }
        let generation = generation
        let snapshot = state
        if let optimistic, state != nil { optimistic(&state!) }

        Task {
            pendingActions += 1
            defer { pendingActions -= 1 }
            do {
                try await action(service)
                guard generation == self.generation else { return }
                onSuccess?()
                if let expectOffline {
                    tracker.expectOffline(for: expectOffline, now: .now)
                    return
                }
                // Mirror the web API, where every POST returns fresh state --
                // but only from the last action in flight, so an earlier
                // action's read can't clobber a later optimistic update.
                if pendingActions == 1 {
                    state = try await service.state()
                    tracker.recordSuccess()
                }
            } catch {
                guard generation == self.generation else { return }
                errorMessage = error.localizedDescription
                if pendingActions == 1 { state = snapshot }
                tracker.actionFailed(error)
            }
        }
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
        }) {
            try await $0.reboot()
        }
    }

    func factoryReset() {
        perform(expectOffline: .seconds(30), onSuccess: { [weak self] in
            self?.notice = "The matrix is resetting to factory defaults. If it doesn't reconnect, its IP address may have changed."
        }) {
            try await $0.factoryReset()
        }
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
