import BethCore
import SwiftUI

struct SectionAlertsSettingsView: View {
    let alerts: SectionAlertSettings

    var body: some View {
        Section {
            ForEach(AlertArea.allCases, id: \.self) { area in
                AlertLevelPicker(title: area.title, area: area, alerts: alerts)
            }
            HStack {
                Button("Dead silent everywhere") { alerts.setAll(.hidden) }
                Button("Turn everything on") { alerts.setAll(.on) }
            }
        } header: {
            Text("Silence")
        } footer: {
            Text("Dead silent also hides the section from the menu bar popup. Remote connector approval requests always notify.")
        }
    }
}

private struct AlertLevelPicker: View {
    let title: String
    let area: AlertArea
    let alerts: SectionAlertSettings

    var body: some View {
        Picker(title, selection: Binding(get: { alerts.level(for: area) }, set: { alerts.setLevel($0, for: area) })) {
            ForEach(AlertLevel.allCases, id: \.self) { level in
                Text(level.title).tag(level)
            }
        }
    }
}

struct SectionAlertMenu: ViewModifier {
    let section: SidebarSection
    let alerts: SectionAlertSettings

    func body(content: Content) -> some View {
        if let area = section.alertArea {
            content.contextMenu {
                AlertLevelPicker(title: "\(area.title) alerts", area: area, alerts: alerts)
                    .pickerStyle(.inline)
            }
        } else {
            content
        }
    }
}

extension SidebarSection {
    var alertArea: AlertArea? {
        switch self {
        case .inbox: .inbox
        case .agents: .agents
        case .tasks: .tasks
        case .slack: .slack
        case .calendar: .calendar
        case .mcp: .mcp
        case .projects, .plugins, .time, .insights, .settings: nil
        }
    }
}
