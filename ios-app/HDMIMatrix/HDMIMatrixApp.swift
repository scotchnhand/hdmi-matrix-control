import MatrixKit
import SwiftUI

@main
struct HDMIMatrixApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var settings = ConnectionSettings.forLaunch()
    @State private var appearance = AppearanceSettings.forLaunch()
    @State private var store = MatrixStore(cache: DiskStateCache { MatrixStateCache.forLaunch() })
    @State private var network = NetworkMonitor()

    var body: some Scene {
        WindowGroup {
            let holidayColors = appearance.holiday.flatMap(HolidayColors.init)
            ZStack {
                if settings.ready {
                    ContentView()
                } else if let error = settings.errorMessage {
                    VStack {
                        Text(error)
                        Button("Retry") { Task { await settings.load() } }
                    }
                    .padding()
                } else {
                    ProgressView("Loading connection…")
                }
            }
                .task { await settings.load() }
                .environment(settings)
                .environment(appearance)
                .environment(store)
                .environment(\.holidayColors, holidayColors)
                // nil keeps the asset catalog's accent color.
                .tint(holidayColors?.accent)
                .onChange(of: settings.ready ? settings.revision : nil, initial: true) {
                    if settings.ready { store.connect(using: settings) }
                }
                .task(id: scenePhase == .active ? store.generation : nil) {
                    guard scenePhase == .active else { return }
                    await store.poll()
                }
                .task {
                    // UI tests feed a fixed path instead of the real one (see NetworkPathSnapshot.forLaunch).
                    if let fixed = NetworkPathSnapshot.forLaunch() {
                        store.updateNetwork(fixed)
                        return
                    }
                    for await snapshot in network.snapshots {
                        store.updateNetwork(snapshot)
                    }
                }
                // "Auto" follows the calendar: recheck the day whenever the
                // app comes forward or midnight passes while it's open.
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { appearance.refreshDay() }
                }
                .onReceive(
                    NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)
                ) { _ in
                    appearance.refreshDay()
                }
        }
    }
}

extension MatrixStore {
    func connect(using settings: ConnectionSettings) {
        connect(
            to: settings.makeService(),
            cacheKey: MatrixStateCache.key(host: settings.host, demoMode: settings.demoMode),
            checksNetwork: !settings.demoMode
        )
    }
}
