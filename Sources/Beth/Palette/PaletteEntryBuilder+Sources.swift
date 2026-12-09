import BethCore

extension PaletteEntryBuilder {
    func agents() -> [PaletteEntry] {
        context.coordinator.sessionsStore.liveSessions.map { snapshot in
            let title = Self.clean(snapshot.title)
            let item = PaletteItem(id: "agent:\(snapshot.id)", title: "Jump to \(title)", group: .agent)
                .adding(subtitle: Self.clean(snapshot.projectName), keywords: ["agent", "session", "claude"])
            return PaletteEntry(item: item) { context.coordinator.activate(snapshot) }
        }
    }

    func tasks() -> [PaletteEntry] {
        guard context.services.hasTaskSource else { return [] }
        return context.tasksCoordinator.store.orderedItems.flatMap { work in
            let identifier = Self.clean(work.identifier)
            let title = Self.clean(work.title)
            let subtitle = Self.clean(work.source.displayName + " · " + work.state)
            var entries = [
                PaletteEntry(
                    item: PaletteItem(id: "task-open:\(work.id)", title: "Open \(identifier) \(title)", group: .task)
                        .adding(subtitle: subtitle, keywords: ["browser", "issue"])
                ) { context.tasksCoordinator.openInBrowser(work) }
            ]
            if work.kind == .issue {
                entries.insert(
                    PaletteEntry(
                        item: PaletteItem(id: "task-start:\(work.id)", title: "Start \(identifier) \(title)", group: .task)
                            .adding(subtitle: subtitle, keywords: ["begin", "work", "issue"])
                    ) { context.tasksCoordinator.beginStart(work) }, at: 0)
            }
            return entries
        }
    }

    func projects() -> [PaletteEntry] {
        let modelId = context.settings.modelId(for: .session)
        return context.projectsStore.repositories.flatMap { repository in
            let name = Self.clean(repository.name)
            let path = repository.path
            return [
                PaletteEntry(
                    item: PaletteItem(id: "project-terminal:\(path)", title: "Open terminal in \(name)", group: .project)
                        .adding(subtitle: Self.clean(repository.currentBranch), keywords: ["shell", "repository", "folder"])
                ) { context.opener.open(in: path) },
                PaletteEntry(
                    item: PaletteItem(id: "project-claude:\(path)", title: "Claude in \(name)", group: .project)
                        .adding(subtitle: Self.clean(repository.currentBranch), keywords: ["agent", "repository", "folder"])
                ) { context.opener.openClaude(in: path, modelId: modelId) },
            ]
        }
    }

    func mcpTools() -> [PaletteEntry] {
        guard context.services.hasMcpServers else { return [] }
        return McpPaletteEntries.entries(servers: context.mcpStore, widgets: context.mcpWidgets).map { entry in
            PaletteEntry(item: entry.item) { run(entry.action) }
        }
    }

    func plugins() -> [PaletteEntry] {
        PluginPaletteEntries.entries(context.pluginsStore.runnables).map { entry in
            PaletteEntry(item: entry.item) { context.appModel.pluginRun = entry.runnable }
        }
    }

    private func run(_ action: McpPaletteAction) {
        switch action {
        case .runTool(let serverId, let toolName): context.appModel.mcpSheet = McpSheetTarget(serverId: serverId, toolName: toolName)
        case .connect(let serverId): context.appModel.mcpSheet = McpSheetTarget(serverId: serverId, toolName: nil)
        case .needsLogin: context.appModel.selection = .mcp
        case .refreshWidget(let id): Task { await context.mcpWidgets.refresh(id: id) }
        }
    }
}
