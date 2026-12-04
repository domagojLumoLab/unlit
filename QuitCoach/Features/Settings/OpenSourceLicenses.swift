import Foundation

/// One piece of third-party code compiled into the app, with its license files (bundled verbatim from
/// the package checkout in `Resources/Licenses`).
struct OpenSourcePackage: Identifiable, Equatable {
    /// The package (or vendored library) name, as its authors spell it.
    let name: String
    /// The license's own name; shown as is in every language, like the license text.
    let license: String
    /// The Swift package that vendors this library, when it is not a package of its own.
    let partOf: String?
    /// Bundled `.txt` resources, in display order (LICENSE first, then NOTICE).
    let resources: [String]

    var id: String { name }

    init(_ name: String, license: String, partOf: String? = nil, resources: [String]) {
        self.name = name
        self.license = license
        self.partOf = partOf
        self.resources = resources
    }
}

/// The "Open-source licenses" list. Every Swift package that is linked into the app, the transitive
/// ones included, plus the libraries mlx-swift vendors into its Cmlx target.
///
/// Build-time only, so not listed: swift-syntax (the MLXLMCommon macro plug-in) and swift-asn1 (used
/// only by swift-crypto's _CryptoExtras, which the app does not link). The Gemma model's Apache 2.0
/// attribution lives on the About screen itself.
enum OpenSourceLicenses {
    private static let mit = "MIT License"
    private static let apache = "Apache License 2.0"
    private static let apacheRLE = "Apache License 2.0 with Runtime Library Exception"

    static let packages: [OpenSourcePackage] = [
        OpenSourcePackage("mlx-swift", license: mit, resources: ["mlx-swift-LICENSE"]),
        OpenSourcePackage("MLX", license: mit, partOf: "mlx-swift", resources: ["mlx-LICENSE"]),
        OpenSourcePackage("mlx-c", license: mit, partOf: "mlx-swift", resources: ["mlx-c-LICENSE"]),
        OpenSourcePackage("{fmt}", license: mit, partOf: "mlx-swift", resources: ["fmt-LICENSE"]),
        OpenSourcePackage("JSON for Modern C++", license: mit, partOf: "mlx-swift", resources: ["nlohmann-json-LICENSE"]),
        OpenSourcePackage("metal-cpp", license: apache, partOf: "mlx-swift", resources: ["metal-cpp-LICENSE"]),
        OpenSourcePackage("mlx-swift-lm", license: mit, resources: ["mlx-swift-lm-LICENSE"]),
        OpenSourcePackage("swift-transformers", license: apache, resources: ["swift-transformers-LICENSE"]),
        OpenSourcePackage("swift-huggingface", license: apache, resources: ["swift-huggingface-LICENSE"]),
        OpenSourcePackage("swift-jinja", license: apache, resources: ["swift-jinja-LICENSE"]),
        OpenSourcePackage("swift-crypto", license: apache, resources: ["swift-crypto-LICENSE", "swift-crypto-NOTICE"]),
        OpenSourcePackage("swift-collections", license: apacheRLE, resources: ["swift-collections-LICENSE"]),
        OpenSourcePackage("swift-numerics", license: apacheRLE, resources: ["swift-numerics-LICENSE"]),
        OpenSourcePackage("EventSource", license: mit, resources: ["EventSource-LICENSE"]),
        OpenSourcePackage("yyjson", license: mit, resources: ["yyjson-LICENSE"]),
    ]

    /// The package's bundled license files joined in order, or nil when one is missing.
    static func text(for package: OpenSourcePackage, bundle: Bundle = .main) -> String? {
        var parts: [String] = []
        for resource in package.resources {
            guard let url = bundle.url(forResource: resource, withExtension: "txt"),
                  let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
            parts.append(text)
        }
        return parts.isEmpty ? nil : parts.joined(separator: "\n\n")
    }
}
