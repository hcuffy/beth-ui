import BethCore
import SwiftUI

struct ConflictWholeFileView: View {
    let model: ConflictResolverModel
    let document: ConflictDocument
    @ScaledMetric(relativeTo: .largeTitle) private var symbolSize: CGFloat = 40

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: symbol)
                .font(.system(size: symbolSize))
                .foregroundStyle(.secondary)
            Text(message)
                .font(.title3)
                .multilineTextAlignment(.center)
            HStack {
                switch document.kind {
                case .deletedByUs:
                    action("Keep file (right side)", .useTheirs)
                    action("Delete file", .delete)
                case .deletedByThem:
                    action("Keep file (left side)", .useOurs)
                    action("Delete file", .delete)
                case .unreadable:
                    EmptyView()
                default:
                    action("Use ours: \(model.labels.ours)", .useOurs)
                    action("Use theirs: \(model.labels.theirs)", .useTheirs)
                }
            }
            .disabled(model.isWorking || model.isSelectedResolved)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func action(_ title: String, _ choice: ConflictFileChoice) -> some View {
        Button(title) { Task { await model.resolveWholeFile(choice) } }
            .buttonStyle(.borderedProminent)
            .tint(choice == .delete ? .red : .accentColor)
    }

    private var symbol: String {
        document.kind == .binary ? "doc.zipper" : "doc.badge.ellipsis"
    }

    private var message: String {
        switch document.kind {
        case .binary: "\(document.path) is a binary file. Pick one side for the whole file."
        case .oversized: "\(document.path) is larger than 2 MB. Pick one side for the whole file."
        case .deletedByUs: "\(document.path) was deleted on the left side and changed on the right side."
        case .deletedByThem: "\(document.path) was changed on the left side and deleted on the right side."
        case .symbolicLink: "\(document.path) is a symbolic link. Pick one side for the whole link."
        case .submodule: "\(document.path) is a submodule. Pick one side. The submodule folder itself is not changed."
        case .unreadable: "Beth could not read \(document.path) from git. Nothing was changed. Close this window and open it again."
        case .text: ""
        }
    }
}
