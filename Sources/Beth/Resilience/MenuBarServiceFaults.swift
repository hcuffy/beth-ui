import BethCore
import SwiftUI

struct MenuBarServiceFaults: View {
    let appModel: AppModel
    @Environment(FeatureSupervisor.self) private var supervisor
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let faults = ServiceFaults(supervisor: supervisor, appModel: appModel, openMainWindow: { openWindow(id: "main") })
        ForEach(faults.faultedFeatures, id: \.self) { feature in
            if let report = supervisor.health(of: feature).faultReport {
                MenuBarFaultRow(report: report, actions: faults.actions(for: feature))
            }
        }
    }
}
