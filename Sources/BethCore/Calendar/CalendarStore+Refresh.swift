import Foundation

extension CalendarStore {
    public func refresh() async {
        let previous = fetchTail
        let next = Task { [weak self] in
            await previous?.value
            await self?.performRefresh()
        }
        fetchTail = next
        await next.value
    }

    private func performRefresh() async {
        guard isRunning else { return }
        accessState = dependencies.source.authorizationState()
        currentDate = dependencies.now()
        refreshGeneration += 1
        let generation = refreshGeneration
        guard accessState == .granted else {
            fetchedEvents = []
            calendars = []
            return
        }
        ticksSinceRefresh = 0
        let source = dependencies.source
        let interval = fetchInterval(now: currentDate)
        let snapshot = await source.snapshot(in: interval)
        guard generation == refreshGeneration else { return }
        calendars = snapshot.calendars
        fetchedEvents = snapshot.events
    }

    func scheduleRefresh() {
        refreshTask = Task { [weak self] in
            guard let self else { return }
            await self.refresh()
            self.evaluateReminders()
        }
    }

    func handleChange() {
        debounceTask?.cancel()
        debounceTask = Task { [weak self, pause = dependencies.changeDebounce] in
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled, let self else { return }
            await self.refresh()
            self.evaluateReminders()
        }
    }

    func settle() async {
        await refreshTask?.value
        await debounceTask?.value
    }

    private func fetchInterval(now: Date) -> DateInterval {
        let calendar = dependencies.calendar
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 2, to: start) ?? start.addingTimeInterval(2 * 86400)
        return DateInterval(start: start, end: end)
    }
}
