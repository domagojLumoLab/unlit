import StoreKit
import SwiftUI

// The pages behind the rows of the Settings list. They share the Settings view model.

/// The moments the person usually wants a cigarette; the morning tips are about these.
struct TriggersSettingsView: View {
    let viewModel: SettingsViewModel

    var body: some View {
        Form {
            Section {
                ForEach(SettingsViewModel.offeredTriggers, id: \.self) { trigger in
                    let picked = viewModel.triggers.contains(trigger)
                    Button {
                        Task { await viewModel.toggleTrigger(trigger) }
                    } label: {
                        HStack {
                            Text(trigger.title).foregroundStyle(Theme.Colors.textPrimary)
                            Spacer()
                            if picked {
                                Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityHidden(true)
                            }
                        }
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .accessibilityAddTraits(picked ? .isSelected : [])
                }
            } header: {
                SectionLabel(String(localized: "When do you usually want a cigarette?"))
            } footer: {
                Text("Your morning tips are about these moments.")
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .warmListRow()
        }
        .warmScreenBackground()
        .navigationTitle(Text("Your triggers"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Starting again from a new quit date.
struct QuitDateSettingsView: View {
    let viewModel: SettingsViewModel
    @State private var newQuitDate = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    @State private var confirming = false

    var body: some View {
        Form {
            Section {
                DatePicker(selection: $newQuitDate, in: viewModel.quitDateRange, displayedComponents: .date) {
                    Text("New quit date")
                }
                Button { confirming = true } label: {
                    Text("Set a new quit date")
                        .frame(minHeight: 44, alignment: .leading)
                }
            } footer: {
                Text("Your savings so far are kept. Your smoke-free time starts again on the new date.")
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .warmListRow()
        }
        .warmScreenBackground()
        .navigationTitle(Text("Quit date"))
        .navigationBarTitleDisplayMode(.inline)
        .alert(Text("Set a new quit date?"), isPresented: $confirming) {
            Button("Set new date") { Task { await viewModel.setNewQuitDate(newQuitDate) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your savings so far are kept. Your smoke-free time starts again on the new date.")
        }
    }
}

/// Unlit Pro: the offer or the active plan, restoring purchases, and the coach model.
struct ProSettingsView: View {
    let viewModel: SettingsViewModel
    @State private var managingSubscription = false
    @State private var paywall: PaywallViewModel?
    @State private var confirmingDelete = false

    var body: some View {
        Form {
            Group {
                subscriptionSection
                // The model is the AI coach (Pro); one already on the phone can still be deleted.
                if viewModel.isSubscribed || viewModel.canDeleteModel { modelSection }
            }
            .warmListRow()
        }
        .warmScreenBackground()
        .navigationTitle(Text("Unlit Pro"))
        .navigationBarTitleDisplayMode(.inline)
        .manageSubscriptionsSheet(isPresented: $managingSubscription)
        .sheet(item: $paywall) { paywall in
            NavigationStack { PaywallView(viewModel: paywall) }
        }
        .alert(Text("Delete the coach model?"), isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) { viewModel.deleteModel() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This frees about 3.5 GB on your phone. The app keeps working with short tips, and you can download the model again on Wi-Fi.")
        }
    }

    private var subscriptionSection: some View {
        Section {
            if viewModel.isSubscribed {
                Label("Unlit Pro is active.", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(Theme.Colors.primary)
                    .frame(minHeight: 44, alignment: .leading)
                Button { managingSubscription = true } label: {
                    Text("Manage subscription")
                        .frame(minHeight: 44, alignment: .leading)
                }
            }
            if viewModel.showsProOffer {
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    Text("Add the AI coach: talk a craving through in SOS, and get a personal reply to your check-ins. Everything else stays free.")
                        .font(.subheadline)
                    Button {
                        paywall = viewModel.makePaywall { paywall = nil }
                    } label: {
                        Text("Get Unlit Pro")
                    }
                    .buttonStyle(WarmPrimaryButtonStyle())
                }
                .padding(.vertical, Theme.Spacing.xs)
            }
            Button { Task { await viewModel.restorePurchases() } } label: {
                Text("Restore purchases")
                    .frame(minHeight: 44, alignment: .leading)
            }
            if viewModel.restoreFoundNothing {
                Text("No active subscription was found for this Apple ID.")
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        } footer: {
            if viewModel.isSubscribed {
                Text("Cancel or change your plan in your Apple ID settings. Deleting the app does not cancel it.")
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
    }

    private var modelSection: some View {
        Section {
            Text(viewModel.modelStatusText)
                .font(.footnote)
            #if DEBUG
            if case .downloading = viewModel.modelState, let debug = viewModel.downloadDebugText {
                Text(verbatim: debug)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            #endif
            if viewModel.canDeleteModel {
                Button(role: .destructive) { confirmingDelete = true } label: {
                    Text("Delete the model")
                        .frame(minHeight: 44, alignment: .leading)
                }
            }
            if viewModel.canDownloadModel {
                Button { viewModel.downloadModel() } label: {
                    Text("Download again (Wi-Fi only)")
                        .frame(minHeight: 44, alignment: .leading)
                }
            }
            if viewModel.appleIntelligence == .turnedOff {
                Text("Or turn on Apple Intelligence in Settings, and you won't need this download.")
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            if viewModel.deleteFailed {
                Text("The model could not be deleted. Please try again.")
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        } header: {
            SectionLabel(String(localized: "Coach model"))
        }
    }
}

/// What stays on the phone, and the privacy policy.
struct PrivacySettingsView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            Section {
                Label {
                    Text("Everything stays on this iPhone")
                } icon: {
                    Image(systemName: "lock.shield").foregroundStyle(Theme.Colors.primary)
                }
                .frame(minHeight: 44, alignment: .leading)
                Text("Your progress and check-ins are saved only on this iPhone, and the coach runs on it too, so what you tell it never leaves your phone and isn't kept after you close SOS. Unlit has no account, no tracking and no server of its own.")
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
                Button { openURL(AppLinks.privacyPolicy) } label: {
                    Text("Privacy Policy")
                        .frame(minHeight: 44, alignment: .leading)
                }
            }
            .warmListRow()
        }
        .warmScreenBackground()
        .navigationTitle(Text("Your privacy"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Feedback and feature ideas by email.
struct FeedbackSettingsView: View {
    @State private var noMailApp = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            Section {
                Button { compose(.feedback) } label: {
                    Label("Send feedback", systemImage: "bubble.left")
                        .frame(minHeight: 44, alignment: .leading)
                }
                Button { compose(.idea) } label: {
                    Label("Suggest a feature", systemImage: "lightbulb")
                        .frame(minHeight: 44, alignment: .leading)
                }
                if noMailApp {
                    Text("No mail app is set up. Write to us at \(AppLinks.supportEmail).")
                        .font(.footnote)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .textSelection(.enabled)
                }
            } footer: {
                Text("Opens your mail app with a short draft. Nothing is sent until you tap Send. We read every message.")
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .warmListRow()
        }
        .warmScreenBackground()
        .navigationTitle(Text("Help make Unlit better"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func compose(_ kind: AppLinks.MailKind) {
        openURL(AppLinks.feedbackMail(kind)) { opened in noMailApp = !opened }
    }
}
