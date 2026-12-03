import SwiftUI

/// The crisis card shown by SOS and the evening check-in: the country line, a call button only when
/// the line has a number, and the findahelpline.com link for every other country.
struct CrisisCardView: View {
    let line: CrisisLine
    /// `tel:` link; nil when the line has no number.
    let callURL: URL?
    let helplineURL: URL
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("You are not alone")
                .font(.headline)
            Text(line.name)
            if let callURL {
                Button { openURL(callURL) } label: {
                    Label(line.phone, systemImage: "phone.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else {
                Text(line.phone)
            }
            Link(destination: helplineURL) {
                Text("Find a helpline in your country")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.thinMaterial, in: .rect(cornerRadius: 20))
        .accessibilityElement(children: .contain)
    }
}
