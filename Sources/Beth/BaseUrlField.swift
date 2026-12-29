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
            draft = source == .github ? settings.githubBaseUrl : settings.gitlabBaseUrl
            problem = AppSettings.storedBaseUrlProblem(draft)
        }
        .onChange(of: isFocused) { _, focused in
            if !focused { save() }
        }
        .onDisappear(perform: save)
    }

    private func save() {
        let text = draft
        guard text != (source == .github ? settings.githubBaseUrl : settings.gitlabBaseUrl) else { return }
        Task { problem = await tokenRefresher.saveBaseUrl(text, for: source, in: settings) }
    }
}
