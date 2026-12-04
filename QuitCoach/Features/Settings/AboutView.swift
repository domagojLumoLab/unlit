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
                        .font(.title2.weight(.semibold))
                    Text("Version \(content.versionText)")
                        .foregroundStyle(.secondary)
                }
                Text(AboutContent.attribution)
                Text(AboutContent.medicalNote)
                Button(action: onOpenLicenses) {
                    HStack {
                        Text("Open-source licenses")
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .foregroundStyle(.primary)
                Text(content.licenseText)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(Text("About"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
