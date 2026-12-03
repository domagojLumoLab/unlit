import SwiftUI

struct ModelDownloadView: View {
    let viewModel: OnboardingViewModel

    var body: some View {
        OnboardingPage(
            title: String(localized: "Getting your coach ready"),
            subtitle: String(localized: "Your coach runs on your device, so it needs a one-time download of about 2 GB. It only downloads over Wi-Fi, and the app works fine without it.")
        ) {
            VStack(alignment: .leading, spacing: 12) {
                progress
                if viewModel.finishState == .failed {
                    Label {
                        Text(String(localized: "We couldn't save your details. Please try again."))
                    } icon: {
                        Image(systemName: "exclamationmark.circle")
                    }
                    .foregroundStyle(.secondary)
                    Button(String(localized: "Try again")) { viewModel.startFinish() }
                        .buttonStyle(.bordered)
                }
            }
        } footer: {
            // Never disabled: the download carries on in the background.
            PrimaryButton(
                title: continueTitle,
                enabled: viewModel.finishState != .saving
            ) { viewModel.startFinish() }
        }
    }

    @ViewBuilder
    private var progress: some View {
        switch viewModel.downloadState {
        case .notDownloaded:
            ProgressView().frame(maxWidth: .infinity)
        case .waitingForWiFi:
            VStack(alignment: .leading, spacing: 8) {
                Label(String(localized: "Waiting for Wi-Fi"), systemImage: "wifi")
                HintText(String(localized: "The download starts as soon as you're connected. You don't need to wait."))
            }
        case .downloading(let fraction):
            VStack(alignment: .leading, spacing: 8) {
                ProgressView(value: fraction)
                HintText(fraction.formatted(.percent.precision(.fractionLength(0))))
            }
        case .failed:
            VStack(alignment: .leading, spacing: 8) {
                Label(String(localized: "The download didn't finish."), systemImage: "arrow.clockwise")
                Button(String(localized: "Try again")) { viewModel.retryDownload() }
                    .buttonStyle(.bordered)
            }
        case .ready:
            Label(String(localized: "Your coach is ready."), systemImage: "checkmark.circle")
        }
    }

    private var continueTitle: String {
        if case .ready = viewModel.downloadState { String(localized: "Continue") }
        else { String(localized: "Continue without waiting") }
    }
}
