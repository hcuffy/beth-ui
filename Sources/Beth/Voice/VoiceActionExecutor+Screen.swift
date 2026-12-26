import BethCore

extension VoiceActionExecutor {
    func scroll(_ scroll: VoiceScroll) {
        guard !VoiceScroller.scroll(scroll, prefersTopmost: context.appModel.isPaletteVisible) else { return }
        VoiceCoordinator.shared.announce(VoiceScroller.nothingToScroll)
    }

    func selectRow(_ number: Int) {
        let isInbox = liveState.section == .inbox
        let ids =
            isInbox
            ? InboxSummary.sections(context.inbox.filteredList.entries).flatMap(\.entries).map(\.id)
            : context.tasksCoordinator.listedSections(context.appModel).flatMap(\.items).map(\.id)
        guard let id = VoiceRows.id(at: number, in: ids) else {
            VoiceCoordinator.shared.announce("There is no item \(number).")
            return
        }
        if isInbox {
            context.appModel.selectedInboxId = id
        } else {
            context.appModel.selectedTaskId = id
        }
    }

    func type(_ text: String) {
        let isBlocked = VoiceCoordinator.shared.confirmations.isPending || VoiceControlCoordinator.shared.surroundings.isModalOpen
        let wasActive = VoiceCoordinator.shared.wasActiveAtPress
        if let problem = VoiceTyping.type(text, isBlocked: isBlocked, wasActive: wasActive) { VoiceCoordinator.shared.announce(problem) }
    }
}
