import SwiftUI

struct PrivacyTermsEditor: View {
    let title: String
    let prompt: String
    let terms: [String]
    let add: (String) -> Bool
    let remove: (String) -> Void
    @State private var newTerm = ""
    @State private var message = ""

    var body: some View {
        DisclosureGroup("\(title) (\(terms.count))") {
            ForEach(terms, id: \.self) { term in
                HStack {
                    Text(verbatim: term)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer()
                    Button("Remove", systemImage: "minus.circle") { remove(term) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove \(term)")
                }
            }
            HStack {
                TextField(prompt, text: $newTerm)
                    .onSubmit { submit() }
                Button("Add") { submit() }
                    .disabled(newTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if !message.isEmpty {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
    }

    private func submit() {
        if add(newTerm) {
            newTerm = ""
            message = ""
        } else {
            message = "Enter a term that is not in the list yet (up to 80 characters)."
        }
    }
}
