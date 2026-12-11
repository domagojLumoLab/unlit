import SwiftUI

/// Settings: a short list. Reminders and the slip mode are set here; triggers, the quit date, Unlit Pro
/// (with the coach model), privacy and feedback open their own pages (`SettingsPages.swift`).
struct SettingsView: View {
    let viewModel: SettingsViewModel
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    #if DEBUG
    @State private var testNotificationSent: Bool?
    #endif

    var body: some View {
        Form {
            Group {
                remindersSection
                planSection
                if viewModel.showsProRow { proSection }
                moreSection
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

    private var planSection: some View {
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
            .pickerStyle(.menu)
            .frame(minHeight: 44)
            if viewModel.saveFailed {
                Text("Something could not be saved. Please try again.")
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            SettingsRow(title: String(localized: "Your triggers"), value: String(localized: "\(viewModel.triggers.count) chosen")) {
                viewModel.open(.settingsTriggers)
            }
            SettingsRow(title: String(localized: "Quit date")) { viewModel.open(.settingsQuitDate) }
        } header: {
            SectionLabel(String(localized: "Your plan"))
        }
    }

    private var proSection: some View {
        Section {
            SettingsRow(
                title: String(localized: "Unlit Pro"),
                value: viewModel.isSubscribed ? String(localized: "Active") : String(localized: "Free")
            ) {
                viewModel.open(.settingsPro)
            }
        }
    }

    #if DEBUG
    /// DEBUG only, so English and not in the string catalog.
    private static func testNotificationNote(sent: Bool) -> String {
        sent ? "Leave the app now: it arrives in 10 seconds." : "Notifications are not allowed for Unlit."
    }
    #endif

    private var moreSection: some View {
        Section {
            SettingsRow(title: String(localized: "Your privacy")) { viewModel.open(.settingsPrivacy) }
            SettingsRow(title: String(localized: "Help make Unlit better")) { viewModel.open(.settingsFeedback) }
            SettingsRow(title: String(localized: "Your milestones")) { viewModel.openMilestones() }
            SettingsRow(title: String(localized: "About")) { viewModel.openAbout() }
            #if DEBUG
            Button { viewModel.openModelLab() } label: {
                Text(verbatim: "Model Lab")
                    .frame(minHeight: 44, alignment: .leading)
            }
            Button {
                Task { testNotificationSent = await viewModel.sendTestNotification() }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Send test notification")
                    if let sent = testNotificationSent {
                        Text(verbatim: Self.testNotificationNote(sent: sent))
                            .font(.footnote)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                }
                .frame(minHeight: 44, alignment: .leading)
            }
            #endif
        }
    }
}

/// A row that opens a page: title, an optional value, and a chevron.
struct SettingsRow: View {
    let title: String
    var value: String?
    let action: () -> Void

    init(title: String, value: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.value = value
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(Theme.Colors.textPrimary)
                Spacer()
                if let value {
                    Text(value).foregroundStyle(Theme.Colors.textSecondary)
                }
                Image(systemName: "chevron.right")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .accessibilityAddTraits(.isButton)
    }
}
