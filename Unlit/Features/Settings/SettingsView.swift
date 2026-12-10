import SwiftUI
import StoreKit

/// Settings: relapse mode, triggers, reminder times, a new quit date, the coach model, privacy,
/// feedback, About.
struct SettingsView: View {
    let viewModel: SettingsViewModel
    @State private var newQuitDate = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    @State private var confirmingQuitDate = false
    @State private var confirmingDelete = false
    @State private var managingSubscription = false
    @State private var paywall: PaywallViewModel?
    @State private var noMailApp = false
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Form {
            Group {
                relapseSection
                triggersSection
                remindersSection
                quitDateSection
                subscriptionSection
                // The model is the AI coach (Pro); one already on the phone can still be deleted.
                if viewModel.isSubscribed || viewModel.canDeleteModel { modelSection }
                privacySection
                feedbackSection
                aboutSection
            }
            .warmListRow()
        }
        .warmScreenBackground()
        .navigationTitle(Text("Settings"))
        .task { await viewModel.load() }
        // Back from iOS Settings: the permission may have changed.
        .onChange(of: scenePhase) {
            if scenePhase == .active { Task { await viewModel.refreshNotificationPermission() } }
        }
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
        .alert(Text("Set a new quit date?"), isPresented: $confirmingQuitDate) {
            Button("Set new date") { Task { await viewModel.setNewQuitDate(newQuitDate) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your savings so far are kept. Your smoke-free time starts again on the new date.")
        }
    }

    private var relapseSection: some View {
        Section {
            Picker(selection: Binding(
                get: { viewModel.relapseMode },
                set: { mode in Task { await viewModel.setRelapseMode(mode) } }
            )) {
                Text("Start the count again").tag(RelapseMode.restart)
                Text("Keep counting and log it").tag(RelapseMode.continueAndLog)
            } label: {
                Text("After a slip")
            }
            .pickerStyle(.inline)
            if viewModel.saveFailed {
                Text("Something could not be saved. Please try again.")
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        } header: {
            SectionLabel(String(localized: "If you smoke"))
        } footer: {
            Text("A slip is part of quitting. This only decides how your counter reacts.")
                .foregroundStyle(Theme.Colors.textSecondary)
        }
    }

    private var triggersSection: some View {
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
    }

    private var remindersSection: some View {
        Section {
            DatePicker(
                selection: Binding(
                    get: { viewModel.morningDate },
                    set: { date in Task { await viewModel.setMorningTime(from: date) } }
                ), displayedComponents: .hourAndMinute
            ) {
                Text("Morning message")
            }
            DatePicker(
                selection: Binding(
                    get: { viewModel.eveningDate },
                    set: { date in Task { await viewModel.setEveningTime(from: date) } }
                ), displayedComponents: .hourAndMinute
            ) {
                Text("Evening check-in reminder")
            }
            Toggle(isOn: Binding(
                get: { viewModel.milestonesOn },
                set: { on in Task { await viewModel.setMilestonesOn(on) } }
            )) {
                Text("Milestone notifications")
            }
            .tint(Theme.Colors.primary)
            if viewModel.notificationsDenied {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Notifications are turned off for this app, so you will not get the reminders.")
                        .font(.footnote)
                    Button { openURL(viewModel.iosSettingsURL) } label: {
                        Text("Open iOS Settings")
                            .frame(minHeight: 44)
                    }
                }
            }
        } header: {
            SectionLabel(String(localized: "Reminders"))
        }
    }

    private var quitDateSection: some View {
        Section {
            DatePicker(selection: $newQuitDate, in: viewModel.quitDateRange, displayedComponents: .date) {
                Text("New quit date")
            }
            Button { confirmingQuitDate = true } label: {
                Text("Set a new quit date")
                    .frame(minHeight: 44, alignment: .leading)
            }
        } header: {
            SectionLabel(String(localized: "Quit date"))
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
        } header: {
            SectionLabel(String(localized: "Unlit Pro"))
        } footer: {
            if viewModel.isSubscribed {
                Text("Cancel or change your plan in your Apple ID settings. Deleting the app does not cancel it.")
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
    }

    private var privacySection: some View {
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
        } header: {
            SectionLabel(String(localized: "Your privacy"))
        }
    }

    private var feedbackSection: some View {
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
        } header: {
            SectionLabel(String(localized: "Help make Unlit better"))
        } footer: {
            Text("Opens your mail app with a short draft. Nothing is sent until you tap Send. We read every message.")
                .foregroundStyle(Theme.Colors.textSecondary)
        }
    }

    private func compose(_ kind: AppLinks.MailKind) {
        openURL(AppLinks.feedbackMail(kind)) { opened in noMailApp = !opened }
    }

    private var aboutSection: some View {
        Section {
            Button { viewModel.openMilestones() } label: {
                HStack {
                    Text("Your milestones")
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                }
                .frame(minHeight: 44)
            }
            .foregroundStyle(Theme.Colors.textPrimary)
            Button { viewModel.openAbout() } label: {
                HStack {
                    Text("About")
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                }
                .frame(minHeight: 44)
            }
            .foregroundStyle(Theme.Colors.textPrimary)
            #if DEBUG
            Button { viewModel.openModelLab() } label: {
                Text(verbatim: "Model Lab")
                    .frame(minHeight: 44, alignment: .leading)
            }
            #endif
        }
    }
}
