import SwiftUI
import StoreKit

/// Settings: relapse mode, triggers, reminder times, a new quit date, the coach model, About.
struct SettingsView: View {
    let viewModel: SettingsViewModel
    @State private var newQuitDate = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    @State private var confirmingQuitDate = false
    @State private var confirmingDelete = false
    @State private var managingSubscription = false
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Form {
            Group {
                relapseSection
                triggersSection
                remindersSection
                quitDateSection
                modelSection
                subscriptionSection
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
            }
            Button { managingSubscription = true } label: {
                Text("Manage subscription")
                    .frame(minHeight: 44, alignment: .leading)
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
            Text("Cancel or change your plan in your Apple ID settings. Deleting the app does not cancel it.")
                .foregroundStyle(Theme.Colors.textSecondary)
        }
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
