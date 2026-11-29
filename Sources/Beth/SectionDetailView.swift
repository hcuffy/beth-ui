import SwiftUI

struct SectionDetailView: View {
    let section: SidebarSection

    var body: some View {
        ContentUnavailableView {
            Label(section.emptyTitle, systemImage: section.symbolName)
        } description: {
            Text(section.emptyDescription)
        }
        .navigationTitle(section.title)
    }
}
