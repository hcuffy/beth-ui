import BethCore
import SwiftUI

struct McpPinnedSection: View {
    let widgets: McpWidgetsStore
    let appModel: AppModel
    @State private var isExpanded = true
    @State private var editing: McpWidget?

    var body: some View {
        let pinned = widgets.widgets(placedIn: .inbox)
        if !pinned.isEmpty {
            DisclosureGroup("Pinned", isExpanded: $isExpanded) {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(pinned) { widget in
                            McpWidgetCardView(
                                widget: widget, widgets: widgets, onEdit: { editing = widget },
                                onConfirmConnection: { appModel.mcpSheet = McpSheetTarget(serverId: widget.serverId, toolName: nil) })
                        }
                    }
                }
                .frame(maxHeight: 280)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 6)
            .sheet(item: $editing) { widget in
                McpWidgetSheet(widgets: widgets, tool: nil, draft: widget, isNew: false)
            }
        }
    }
}
