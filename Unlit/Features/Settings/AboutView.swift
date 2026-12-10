import SwiftUI

/// About: version, the model attribution with the full license text, the medical note, and the way
/// to the open-source licenses (the coordinator navigates; the view only reports the tap).
struct AboutView: View {
    let content: AboutContent
    let onOpenLicenses: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: "Unlit")
                        .font(.serifNumber(.title))
                        .foregroundStyle(Theme.Colors.primary)
                    Text("Version \(content.versionText)")
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                Text(AboutContent.attribution).foregroundStyle(Theme.Colors.textPrimary)
                Text(AboutContent.medicalNote).foregroundStyle(Theme.Colors.textPrimary)
                VStack(alignment: .leading, spacing: 0) {
                    Link(destination: AppLinks.support) { linkRow(String(localized: "Website and support")) }
                    Divider()
                    Link(destination: AppLinks.privacyPolicy) { linkRow(String(localized: "Privacy Policy")) }
                }
                .foregroundStyle(Theme.Colors.primary)
                .padding(.horizontal, Theme.Spacing.l)
                .background(Theme.Colors.card, in: .rect(cornerRadius: Theme.Radius.mini))
                Button(action: onOpenLicenses) {
                    HStack {
                        Text("Open-source licenses")
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .foregroundStyle(Theme.Colors.primary)
                .padding(.horizontal, Theme.Spacing.l)
                .background(Theme.Colors.card, in: .rect(cornerRadius: Theme.Radius.mini))
                Text(content.licenseText)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .warmScreenBackground()
        .navigationTitle(Text("About"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func linkRow(_ title: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Image(systemName: "arrow.up.right").font(.footnote).foregroundStyle(.tertiary)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}
