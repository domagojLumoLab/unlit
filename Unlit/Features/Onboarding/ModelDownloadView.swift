import SwiftUI

struct ModelDownloadView: View {
    let viewModel: OnboardingViewModel

    var body: some View {
        OnboardingPage(title: title, subtitle: subtitle) {
            switch viewModel.appleIntelligence {
            case .ready:
                Label(String(localized: "Your coach is ready."), systemImage: "checkmark.circle")
                    .foregroundStyle(Theme.Colors.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .warmCard()
            case .preparing:
                EmptyView()
            case .turnedOff, .unsupported:
                VStack(alignment: .leading, spacing: 12) {
                    progress
                    if viewModel.appleIntelligence == .turnedOff {
                        HintText(String(localized: "Or turn on Apple Intelligence in Settings, and you won't need this download."))
                    }
                }
                .warmCard()
            }
        } footer: {
            if viewModel.finishState == .failed {
                // Next to the action, so it is visible at any text size, and announced.
                VStack(spacing: 8) {
                    Label {
                        Text(String(localized: "We couldn't save your details. Please try again."))
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                    }
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.Colors.urgent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button(String(localized: "Try saving again")) { viewModel.startFinish() }
                        .buttonStyle(WarmSecondaryButtonStyle())
                }
                .accessibilityElement(children: .contain)
            }
            // Never disabled: the download carries on in the background.
            PrimaryButton(
                title: continueTitle,
                enabled: viewModel.finishState != .saving
            ) { viewModel.startFinish() }
        }
        .onChange(of: viewModel.finishState) { _, state in
            if state == .failed {
                AccessibilityNotification.Announcement(
                    String(localized: "We couldn't save your details. Please try again.")
                ).post()
            }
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
                ProgressTrack(fraction: fraction)
                HintText(fraction.formatted(.percent.precision(.fractionLength(0))))
                #if DEBUG
                if let debug = viewModel.downloadDebugText {
                    Text(verbatim: debug)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                #endif
            }
        case .failed(let reason):
            VStack(alignment: .leading, spacing: 8) {
                Label(reason.message, systemImage: "arrow.clockwise")
                Button(String(localized: "Retry download")) { viewModel.retryDownload() }
                    .buttonStyle(WarmSecondaryButtonStyle())
            }
        case .ready:
            Label(String(localized: "Your coach is ready."), systemImage: "checkmark.circle")
                .foregroundStyle(Theme.Colors.primary)
        }
    }

    private var title: String {
        viewModel.appleIntelligence == .ready
            ? String(localized: "Your coach is ready") : String(localized: "Getting your coach ready")
    }

    private var subtitle: String {
        switch viewModel.appleIntelligence {
        case .ready:
            String(localized: "Your coach uses Apple Intelligence, which is already on your iPhone. Nothing to download, and everything stays on your phone.")
        case .preparing:
            String(localized: "Apple Intelligence is still getting ready on your iPhone. Until then your coach uses short ready-made messages. Open Unlit again once it's done.")
        case .turnedOff, .unsupported:
            String(localized: "Your coach runs entirely on your iPhone, so it needs a one-time download of about 3.5 GB over Wi-Fi. Until it's ready, everything else works: your progress, savings, breathing exercise and ready-made support messages.")
        }
    }

    private var continueTitle: String {
        if !viewModel.appleIntelligence.offersGemmaDownload { return String(localized: "Continue") }
        if case .ready = viewModel.downloadState { return String(localized: "Continue") }
        return String(localized: "Continue without waiting")
    }
}
