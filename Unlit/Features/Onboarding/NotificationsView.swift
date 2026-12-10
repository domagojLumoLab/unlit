import SwiftUI

struct NotificationsView: View {
    let viewModel: OnboardingViewModel

    var body: some View {
        OnboardingPage(
            title: String(localized: "A short note each morning"),
            subtitle: String(localized: "A few kind words to start the day, written on your device. You can turn them off any time.")
        ) {
            if !viewModel.notificationsDenied {
                NotificationPreview()
                    .padding(.top, Theme.Spacing.s)
            }
            if viewModel.notificationsDenied {
                Label {
                    Text(String(localized: "That's okay. Your morning messages will still be waiting for you in the app."))
                } icon: {
                    Image(systemName: "sun.max")
                }
                .foregroundStyle(Theme.Colors.textSecondary)
                .warmCard()
            }
        } footer: {
            if viewModel.notificationsDenied {
                PrimaryButton(title: String(localized: "Continue")) { viewModel.next(from: .notifications) }
            } else {
                PrimaryButton(title: String(localized: "Allow notifications")) {
                    Task { await viewModel.allowNotifications() }
                }
                Button(String(localized: "Not now")) { viewModel.next(from: .notifications) }
                    .buttonStyle(WarmSecondaryButtonStyle())
            }
        }
    }
}
