import SwiftUI
import UIKit

extension View {
    /// A "Done" bar above the keyboard that puts it away. Needed for the number pad (no return key)
    /// and multi-line fields (return adds a line). Apply once per screen, not per field.
    ///
    /// Drawn by the app rather than with `ToolbarItemGroup(placement: .keyboard)`: the system
    /// keyboard toolbar did not appear inside the tab view or the SOS full-screen cover.
    func keyboardDoneButton() -> some View {
        modifier(KeyboardDoneBar())
    }
}

private struct KeyboardDoneBar: ViewModifier {
    @State private var keyboardShown = false

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if keyboardShown {
                    HStack {
                        Spacer()
                        Button {
                            UIApplication.shared.sendAction(
                                #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil
                            )
                        } label: {
                            Text("Done").bold()
                        }
                        .tint(Theme.Colors.primary)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .background(Theme.Colors.card)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                keyboardShown = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                keyboardShown = false
            }
    }
}
