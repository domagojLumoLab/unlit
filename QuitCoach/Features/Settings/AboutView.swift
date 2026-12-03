import SwiftUI

/// About: version, the model attribution with the full license text, and the medical note.
struct AboutView: View {
    let content: AboutContent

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
