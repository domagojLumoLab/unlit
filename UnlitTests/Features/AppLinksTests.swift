import Testing
import Foundation
@testable import Unlit

struct AppLinksTests {
    @Test func feedbackMail_goesToSupport_withSubjectAndVersions() throws {
        let url = AppLinks.feedbackMail(.idea, appVersion: "1.0 (7)", systemVersion: "26.1")
        let parts = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(parts.scheme == "mailto")
        #expect(parts.path == AppLinks.supportEmail)
        let query = Dictionary(uniqueKeysWithValues: (parts.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(query["subject"] == "Unlit: idea")
        #expect(query["body"]?.contains("Unlit 1.0 (7), iOS 26.1") == true)
    }

    @Test func feedbackMail_feedbackKind_hasItsOwnSubject() throws {
        let url = AppLinks.feedbackMail(.feedback, appVersion: "1.0", systemVersion: "26.1")
        let parts = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(parts.queryItems?.first { $0.name == "subject" }?.value == "Unlit: feedback")
    }

    @Test func publicPages_areOnTheProjectSite() {
        #expect(AppLinks.privacyPolicy.absoluteString == "https://domagojlumolab.github.io/unlit/privacy.html")
        #expect(AppLinks.support.absoluteString == "https://domagojlumolab.github.io/unlit/support.html")
    }
}
