import SwiftUI
import UIKit

extension View {
    /// A "Done" button above the keyboard that puts it away. Needed for the number pad (no return
    /// key) and multi-line fields (return adds a line). Apply once per screen, not per field: each
    /// application adds its own button.
    func keyboardDoneButton() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                } label: {
                    Text("Done").bold()
                }
            }
        }
    }
}
