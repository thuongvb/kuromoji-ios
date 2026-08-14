// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Kuromoji",
    platforms: [
        .iOS(.v13),
        .macOS(.v10_15),
        .tvOS(.v13),
        .watchOS(.v6),
        .macCatalyst(.v13)
    ],
    products: [
        // Runtime only -- what you embed in an iOS app.
        // Declared static so that `xcodebuild archive` emits a linkable
        // library, which scripts/build-xcframework.sh packages up.
        .library(name: "Kuromoji", type: .static, targets: ["Kuromoji"]),
        .library(name: "KuromojiIPADIC", type: .static, targets: ["KuromojiIPADIC"]),

        // Build-time tooling: compiles MeCab source dictionaries into the
        // binary format the runtime reads. Not linked into the app.
        .executable(name: "kuromoji-build", targets: ["kuromoji-build"])
    ],
    targets: [
        .target(
            name: "Kuromoji",
            path: "Sources/Kuromoji"
        ),
        .target(
            name: "KuromojiIPADIC",
            dependencies: ["Kuromoji"],
            path: "Sources/KuromojiIPADIC",
            // Not named "Resources": a directory by that name inside a
            // shallow iOS bundle confuses codesign.
            resources: [.copy("IPADICDictionary")]
        ),
        .target(
            name: "KuromojiDictionaryCompiler",
            dependencies: ["Kuromoji"],
            path: "Sources/KuromojiDictionaryCompiler"
        ),
        .executableTarget(
            name: "kuromoji-build",
            dependencies: ["Kuromoji", "KuromojiDictionaryCompiler"],
            path: "Sources/kuromoji-build"
        ),
        .testTarget(
            name: "KuromojiTests",
            dependencies: ["Kuromoji", "KuromojiIPADIC", "KuromojiDictionaryCompiler"],
            path: "Tests/KuromojiTests"
        )
    ]
)
