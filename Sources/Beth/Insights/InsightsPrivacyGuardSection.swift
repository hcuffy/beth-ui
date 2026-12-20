import BethCore
import SwiftUI

struct InsightsPrivacyGuardSection: View {
    @Bindable var settings: InsightsSettings

    var body: some View {
        Section("Privacy Guard") {
            Text(
                "Before Beth keeps a label or example, it swaps personal data for placeholders such as <EMAIL_ADDRESS_1>. The same value gets the same placeholder. This runs on this Mac only, and secrets are always hidden."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            Toggle("Mask personal data", isOn: $settings.redactsPersonalData)
            Text("Email addresses, phone numbers, payment cards, IBANs, US Social Security numbers and IP addresses.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Toggle("Mask names of people and places", isOn: $settings.redactsNames)
            Text("Uses Apple's on-device language model. Nothing is downloaded or sent.")
                .font(.callout)
                .foregroundStyle(.secondary)
            PrivacyTermsEditor(
                title: "Always mask these terms", prompt: "Term to always mask", terms: settings.denyTerms, add: settings.addDenyTerm,
                remove: settings.removeDenyTerm)
            PrivacyTermsEditor(
                title: "Never mask these terms", prompt: "Term to keep visible", terms: settings.allowTerms, add: settings.addAllowTerm,
                remove: settings.removeAllowTerm)
            Text("An always-mask term wins over a never-mask term. Never-mask terms do not change how secrets are hidden.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .onChange(of: settings.privacyConfiguration, initial: true) { _, configuration in
            InsightPrivacyGuard.apply(configuration)
        }
    }
}
