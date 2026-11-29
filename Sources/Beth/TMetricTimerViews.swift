import BethCore
import SwiftUI

struct TMetricMenuBarLine: View {
    let store: TMetricStore

    var body: some View {
        if let timer = store.timer {
            HStack(spacing: 8) {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    Label(timer.menuBarLine(now: context.date), systemImage: Integration.tmetric.symbolName)
                        .font(.callout)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                TMetricTimerControls(store: store, isCompact: true)
            }
        } else if store.hasLoadedTimer {
            HStack(spacing: 8) {
                Label("No timer running", systemImage: Integration.tmetric.symbolName)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                TMetricTimerControls(store: store, isCompact: true)
            }
        }
    }
}

struct TimeSectionView: View {
    let store: TMetricStore

    var body: some View {
        Group {
            if let timer = store.timer {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    ContentUnavailableView {
                        Label(timer.taskName, systemImage: Integration.tmetric.symbolName)
                    } description: {
                        Text(details(of: timer, now: context.date))
                    } actions: {
                        TMetricTimerControls(store: store)
                    }
                }
            } else if store.hasLoadedTimer {
                ContentUnavailableView {
                    Label("No timer running", systemImage: Integration.tmetric.symbolName)
                } description: {
                    failureText
                } actions: {
                    TMetricTimerControls(store: store)
                }
            } else {
                ContentUnavailableView {
                    Label("Time", systemImage: Integration.tmetric.symbolName)
                } description: {
                    Text(placeholder)
                }
            }
        }
        .navigationTitle("Time")
    }

    @ViewBuilder
    private var failureText: some View {
        if case .failed(let message) = store.state {
            Text(message).foregroundStyle(.red)
        }
    }

    private func details(of timer: TMetricTimer, now: Date) -> String {
        [timer.projectName, timer.elapsedText(now: now)].compactMap { $0 }.joined(separator: " · ")
    }

    private var placeholder: String {
        switch store.state {
        case .notLinked: "Connect TMetric in Settings → Accounts to see your timer."
        case .needsConfirmation: "Confirm the TMetric server in Settings → Accounts."
        case .failed(let message): message
        default: "Looking for your timer…"
        }
    }
}
