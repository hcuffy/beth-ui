import BethCore
import SwiftUI

struct BaseUrlField: View {
    let title: String
    let source: TaskSource
    let settings: AppSettings
    let tokenRefresher: TokenRefresher
    @State private var draft = ""
    @State private var problem: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField(title, text: $draft)
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .onSubmit(save)
            if let problem {
                Text(verbatim: problem)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
        .onAppear {
            draft = settings.baseUrl(for: source)
            problem = AppSettings.storedBaseUrlProblem(draft)
        }
        .onChange(of: isFocused) { _, focused in
            if !focused { save() }
        }
        .onDisappear(perform: save)
    }

    private func save() {
        let commit = settings.commitBaseUrl(draft, for: source)
        problem = commit.problem
        guard commit.needsRefresh else { return }
        Task { await tokenRefresher.tokenChanged(for: source.integration) }
    }
}
