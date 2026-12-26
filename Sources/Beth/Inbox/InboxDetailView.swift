import BethCore
import SwiftUI

struct InboxDetailView: View {
    let entry: InboxEntry
    let context: InboxContext

    var body: some View {
        switch entry.content {
        case .agent(let snapshot): AgentDetailView(snapshot: snapshot, coordinator: context.agents)
        case .workItem(let item): TaskDetailView(item: item, coordinator: context.tasks, marksSeenOnAppear: false).id(item.id)
        case .slack(let item): SlackDetailView(item: item, coordinator: context.slack, marksSeenOnAppear: false)
        case .focusPending(let pending): FocusPendingDetailView(entry: pending, coordinator: context.focus)
        case .localTask(let task): LocalTaskDetailView(task: task) { context.markDone(entry) }
        }
    }
}
