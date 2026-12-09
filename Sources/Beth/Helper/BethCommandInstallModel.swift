import BethCore
import SwiftUI

@MainActor
@Observable
final class BethCommandInstallModel {
    private static let askedKey = "hasAskedToInstallBethCommand"

    var plan: HelperInstallPlan?
    var profilePlan: ShellProfilePathPlan?
    var isOffering = false
    var isConfirmingLink = false
    var isConfirmingProfile = false
    var message = ""
    var pathNote = ""

    func prepare() {
        message = ""
        guard let binary = HelperInstaller.bundledBinary(bundlePath: Bundle.main.bundlePath) else {
            message = "The `beth` command is only inside the built app. Run make app first."
            return
        }
        plan = HelperInstaller.plan(binary: binary, linkPath: HelperInstaller.defaultLinkPath())
        isConfirmingLink = true
    }

    func offerOnFirstLaunch() {
        guard !UserDefaults.standard.bool(forKey: Self.askedKey) else { return }
        guard let binary = HelperInstaller.bundledBinary(bundlePath: Bundle.main.bundlePath) else {
            UserDefaults.standard.set(true, forKey: Self.askedKey)
            return
        }
        let proposed = HelperInstaller.plan(binary: binary, linkPath: HelperInstaller.defaultLinkPath())
        guard proposed.canApply else {
            UserDefaults.standard.set(true, forKey: Self.askedKey)
            return
        }
        plan = proposed
        isOffering = true
    }

    func acceptOffer() {
        answerOffer()
        isConfirmingLink = plan != nil
    }

    func declineOffer() {
        answerOffer()
    }

    private func answerOffer() {
        UserDefaults.standard.set(true, forKey: Self.askedKey)
        isOffering = false
    }

    func applyLink(_ plan: HelperInstallPlan) {
        do {
            try HelperInstaller.apply(plan)
            message = "Installed \(plan.linkPath)."
            Task { await checkPath(plan) }
        } catch {
            message = error.message
        }
    }

    func applyProfile(_ plan: ShellProfilePathPlan) {
        do {
            try ShellProfilePath.apply(plan)
            message = "Added the PATH line to \(plan.profilePath). Open a new terminal window to use `beth`."
            pathNote = ""
        } catch {
            message = error.message
        }
    }

    private func checkPath(_ plan: HelperInstallPlan) async {
        let directory = (plan.linkPath as NSString).deletingLastPathComponent
        let searched = await ExecutableSearchPath.shared.directories()
        guard !HelperInstaller.isOnPath(directory: directory, searchDirectories: searched) else {
            pathNote = ""
            return
        }
        let proposed = ShellProfilePath.plan(ShellProfilePathRequest(directory: directory))
        pathNote = "\(directory) is not on your login shell PATH, so `which beth` fails in a new terminal until it is."
        guard proposed.canApply else { return }
        profilePlan = proposed
        isConfirmingProfile = true
    }
}

struct BethCommandInstallAlerts: ViewModifier {
    @Bindable var model: BethCommandInstallModel

    func body(content: Content) -> some View {
        content
            .alert("Install the `beth` command?", isPresented: $model.isConfirmingLink, presenting: model.plan) { plan in
                if plan.canApply {
                    Button("Install") { model.applyLink(plan) }
                    Button("Cancel", role: .cancel) {}
                } else {
                    Button("OK", role: .cancel) {}
                }
            } message: { plan in
                Text(verbatim: plan.summary.joined(separator: "\n\n"))
            }
            .alert("Add `beth` to your PATH?", isPresented: $model.isConfirmingProfile, presenting: model.profilePlan) { plan in
                Button("Add line") { model.applyProfile(plan) }
                Button("Not now", role: .cancel) {}
            } message: { plan in
                Text(verbatim: plan.summary.joined(separator: "\n\n"))
            }
    }
}

extension View {
    func bethCommandInstallAlerts(_ model: BethCommandInstallModel) -> some View {
        modifier(BethCommandInstallAlerts(model: model))
    }
}
