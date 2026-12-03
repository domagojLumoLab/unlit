import Testing
import Foundation
@testable import QuitCoach

struct AboutContentTests {
    @Test func version_isShortVersionPlusBuild() {
        let content = AboutContent(
            info: ["CFBundleShortVersionString": "1.2", "CFBundleVersion": "34"], licenseText: "text")
        #expect(content.versionText == "1.2 (34)")
    }

    @Test func version_withMissingKeys_isStillReadable() {
        #expect(AboutContent(info: [:], licenseText: "x").versionText == "?")
        #expect(AboutContent(info: ["CFBundleShortVersionString": "1.2"], licenseText: "x").versionText == "1.2")
    }

    @Test func attribution_isTheExactSentence() {
        #expect(AboutContent.attribution == "This app uses the Gemma model by Google, licensed under Apache 2.0")
    }

    @Test func bundledLicense_isTheFullApache2Text() {
        let content = AboutContent.load()
        #expect(content.licenseText.contains("Apache License"))
        #expect(content.licenseText.contains("Version 2.0, January 2004"))
        #expect(content.licenseText.contains("END OF TERMS AND CONDITIONS"))
        #expect(content.licenseText.contains("limitations under the License."))
        #expect(content.licenseText.count > 10_000)
    }

    @Test func missingLicenseFile_degradesToAPointer() {
        let content = AboutContent.load(bundle: Bundle(for: BundleToken.self), resource: "does-not-exist")
        #expect(content.licenseText.contains("apache.org/licenses/LICENSE-2.0"))
    }

    @Test func medicalNote_saysNotMedicalAdvice() {
        #expect(AboutContent.medicalNote.contains("not medical advice"))
    }

    private final class BundleToken {}
}
