// swift-tools-version: 6.2
import PackageDescription

// Markdown -> HTML in the browser, written in Embedded Swift and compiled to
// WebAssembly. Run scripts/fetch-gmsetzer.sh first, then scripts/build.sh.
let package = Package(
    name: "MarkdownWasm",
    dependencies: [
        // Pinned GMSetzer 1.0.0 plus patches/gmsetzer-1.0.0-embedded.patch.
        .package(path: "Vendor/GMSetzer"),
    ],
    targets: [
        // Shared rendering code (profiles, extensions, HTML policy).
        .target(
            name: "MarkdownRender",
            dependencies: [.product(name: "GMSetzer", package: "GMSetzer")]
        ),
        // The browser module. Build with the wasm-embedded Swift SDK.
        .executableTarget(
            name: "MarkdownWasm",
            dependencies: ["MarkdownRender"],
            linkerSettings: [
                // GMSetzer uses String/Character Unicode operations (normalisation,
                // grapheme breaking). Embedded Swift keeps their tables in a
                // separate archive that the Wasm SDK does not link by default.
                .linkedLibrary("swiftUnicodeDataTables", .when(platforms: [.wasi])),
                // A "reactor" module: no main() run, JavaScript calls the exports.
                .unsafeFlags(["-Xclang-linker", "-mexec-model=reactor"], .when(platforms: [.wasi])),
            ]
        ),
        // Native reference renderer for differential tests (full Swift runtime).
        .executableTarget(
            name: "markdown-native",
            dependencies: ["MarkdownRender"]
        ),
    ]
)
