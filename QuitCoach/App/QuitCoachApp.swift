import SwiftUI

@main
struct QuitCoachApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            // Temporary root screen for the gate; moves into DEBUG settings in Task 16.
            ModelLabView(viewModel: ModelLabViewModel(model: Self.makeCoachModel()))
            #else
            Text("Quit Coach")
            #endif
        }
    }

    private static func makeCoachModel() -> any CoachModel {
        let modelDirectory = URL.applicationSupportDirectory.appending(path: "Models")
        return MLXCoachModel(
            modelID: "mlx-community/gemma-4-e2b-it-4bit",
            modelDirectory: modelDirectory
        )
    }
}
