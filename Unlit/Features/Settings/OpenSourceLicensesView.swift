import SwiftUI

/// "Open-source licenses": each third-party package with its license type; tapping one shows the full
/// license text, which stays in English as published.
struct OpenSourceLicensesView: View {
    let packages: [OpenSourcePackage]
    var bundle: Bundle = .main

    var body: some View {
        List {
            Section {
                ForEach(packages) { package in
                    DisclosureGroup {
                        if let text = OpenSourceLicenses.text(for: package, bundle: bundle) {
                            Text(verbatim: text)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(Theme.Colors.textSecondary)
                                .textSelection(.enabled)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: package.name).foregroundStyle(Theme.Colors.textPrimary)
                            Text(verbatim: package.license)
                                .font(.footnote)
                                .foregroundStyle(Theme.Colors.textSecondary)
                            if let parent = package.partOf {
                                Text("Part of \(parent)")
                                    .font(.footnote)
                                    .foregroundStyle(Theme.Colors.textSecondary)
                            }
                        }
                        .frame(minHeight: 44, alignment: .leading)
                    }
                }
            } header: {
                // A full sentence, so not a capitalized SectionLabel.
                Text("This app includes the following open-source software.")
                    .textCase(nil)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .warmListRow()
        }
        .warmScreenBackground()
        .tint(Theme.Colors.primary)
        .navigationTitle(Text("Open-source licenses"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
