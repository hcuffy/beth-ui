import BethCore
import SwiftUI

struct PaletteView: View {
    @State private var model: PaletteModel
    @FocusState private var isSearchFocused: Bool
    private let modelId: String?

    init(context: PaletteContext, dismiss: @escaping @MainActor (_ afterwards: (@MainActor () -> Void)?) -> Void) {
        _model = State(initialValue: PaletteModel(context: context, dismiss: dismiss))
        modelId = context.settings.modelId(for: .session)
    }

    var body: some View {
        VStack(spacing: 0) {
            if let pending = model.pendingAsk {
                PaletteAskConfirmView(
                    pending: pending, modelId: modelId, confirm: { model.confirmAsk() }, cancel: { model.cancelAsk() })
            } else {
                searchField
                Divider()
                resultList
            }
        }
        .frame(width: 560, height: model.pendingAsk == nil ? 380 : 260)
        .onExitCommand { model.handleExit() }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Type a command, task, agent or question", text: $model.query)
                .textFieldStyle(.plain)
                .font(.title3)
                .focused($isSearchFocused)
                .onAppear { isSearchFocused = true }
                .onSubmit { model.submit() }
                .onKeyPress(.upArrow) {
                    model.move(by: -1)
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    model.move(by: 1)
                    return .handled
                }
                .onKeyPress(keys: ["n", "p"]) { press in
                    guard press.modifiers == .control else { return .ignored }
                    model.move(by: press.key == "n" ? 1 : -1)
                    return .handled
                }
            Button {
                model.handleExit()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .tooltip("Close (Esc)")
            .accessibilityLabel("Close command palette")
        }
        .padding(12)
    }

    private var resultList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(model.results.enumerated()), id: \.element.item.id) { index, entry in
                        Button {
                            model.select(index: index)
                            model.submit()
                        } label: {
                            PaletteRowView(item: entry.item, isSelected: index == model.selectedIndex)
                        }
                        .buttonStyle(.plain)
                        .focusable(false)
                        .id(entry.item.id)
                        .accessibilityAddTraits(index == model.selectedIndex ? .isSelected : [])
                    }
                }
                .padding(6)
            }
            .onChange(of: model.selectedIndex) {
                guard let id = model.selectedEntry?.item.id else { return }
                proxy.scrollTo(id)
            }
        }
    }
}
