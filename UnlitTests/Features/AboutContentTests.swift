import Testing
import Foundation
@testable import Unlit

struct AboutContentTests {
    /// The built app carries a version and a build number (About showed "Version ?", and App Store
    /// Connect refuses a build without them). Tests run inside the app, so `Bundle.main` is Unlit.app.
    @Test func builtApp_hasAVersionAndBuild() {
        let info = Bundle.main.infoDictionary
        #expect((info?["CFBundleShortVersionString"] as? String)?.isEmpty == false)
        #expect((info?["CFBundleVersion"] as? String)?.isEmpty == false)
        #expect(AboutContent.load().versionText != "?")
    }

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

    // MARK: - Open-source licenses (M-8)

    @Test func openSourceList_coversEveryLinkedPackage() {
        let names = OpenSourceLicenses.packages.map(\.name)
        #expect(Set(names).count == names.count)
        // Direct packages from project.yml plus the transitive ones that are linked (Package.resolved).
        for package in ["mlx-swift", "mlx-swift-lm", "swift-transformers", "swift-huggingface", "swift-jinja",
                        "swift-crypto", "swift-collections", "swift-numerics", "EventSource", "yyjson"] {
            #expect(names.contains(package), "\(package) is missing")
        }
    }

    @Test func everyPackage_hasItsFullLicenseTextBundled() throws {
        for package in OpenSourceLicenses.packages {
            let text = try #require(OpenSourceLicenses.text(for: package), "\(package.name) has no bundled text")
            if package.license.hasPrefix("MIT") {
                #expect(text.contains("Permission is hereby granted, free of charge"), "\(package.name)")
                #expect(text.contains("THE SOFTWARE IS PROVIDED \"AS IS\""), "\(package.name)")
            } else if package.license.hasPrefix("BSD") {
                #expect(text.contains("Redistribution and use in source and binary forms"), "\(package.name)")
                #expect(text.contains("Redistributions in binary form must reproduce the above"), "\(package.name)")
            } else if package.license.hasPrefix("zlib") {
                #expect(text.contains("This notice may not be removed or altered"), "\(package.name)")
            } else {
                #expect(package.license.hasPrefix("Apache License 2.0"), "\(package.name)")
                #expect(text.contains("Version 2.0, January 2004"), "\(package.name)")
                #expect(text.contains("END OF TERMS AND CONDITIONS"), "\(package.name)")
            }
            if package.license.contains("Runtime Library Exception") {
                #expect(text.contains("Runtime Library Exception to the Apache 2.0 License"), "\(package.name)")
            }
        }
    }

    /// Fix round 1, I-1: third-party code whose license sits in an MLX source header ships in Cmlx.
    @Test func mlxHeaderNotices_areListedWithTheirCopyrightLines() throws {
        let expected: [(String, String)] = [
            ("PocketFFT", "Copyright (C) 2010-2022 Max-Planck-Society"),
            ("V8 small_vector", "Copyright © 2018 the V8 project authors."),
            ("expm1f (Norbert Juffa)", "Copyright (c) 2015-2023 Norbert Juffa"),
            ("thrust cexpf", "Copyright © 2008-2013 NVIDIA Corporation"),
            ("ThreadPool", "Copyright (c) 2012 Jakob Progsch, Václav Zeman"),
        ]
        for (name, line) in expected {
            let package = try #require(OpenSourceLicenses.packages.first { $0.name == name }, "\(name) missing")
            #expect(package.partOf == "mlx-swift")
            let text = try #require(OpenSourceLicenses.text(for: package), "\(name) has no text")
            #expect(text.contains(line), "\(name)")
        }
        let thrust = try #require(OpenSourceLicenses.packages.first { $0.name == "thrust cexpf" })
        #expect(OpenSourceLicenses.text(for: thrust)?.contains("END OF TERMS AND CONDITIONS") == true)
    }

    @Test func swiftCrypto_includesItsNoticeFile() throws {
        let crypto = try #require(OpenSourceLicenses.packages.first { $0.name == "swift-crypto" })
        let text = try #require(OpenSourceLicenses.text(for: crypto))
        #expect(text.contains("The SwiftCrypto Project"))
        #expect(text.contains("END OF TERMS AND CONDITIONS"))
    }

    @Test func missingLicenseResource_givesNoText() {
        let package = OpenSourcePackage("x", license: "MIT License", resources: ["does-not-exist"])
        #expect(OpenSourceLicenses.text(for: package) == nil)
    }

    private final class BundleToken {}
}
