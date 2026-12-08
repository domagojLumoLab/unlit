import Foundation
import Testing
@testable import Unlit

struct MLXCoachModelTests {
    /// Locking the app (no subscription) unloads the coach before any model was loaded. That must not
    /// touch MLX: on the simulator it has no Metal device yet and aborts the whole app.
    @Test func unload_beforeLoad_doesNotTouchMLX() async {
        let model = MLXCoachModel(modelID: "none", modelDirectory: FileManager.default.temporaryDirectory)
        await model.unload()
    }
}
