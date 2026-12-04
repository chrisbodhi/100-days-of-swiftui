// Shared rendering core: compiled into the Embedded Swift Wasm module and into
// the native `markdown-native` reference tool, so both run identical code.

public import GMSetzer

/// Bit flags accepted by gms_render.
public enum RenderFlag {
    public static let gfm: Int32 = 1 << 0
    /// Footnotes, alerts, callouts, math and front matter (front matter is hidden).
    public static let extras: Int32 = 1 << 1
    /// Pass raw HTML through. Only for trusted Markdown.
    public static let rawHTML: Int32 = 1 << 2
}

private let extraImplementations = [
    FrontMatter.implementation, Footnotes.implementation, Math.implementation,
    Alert.implementation, Callout.implementation,
]

private func makeParser(_ flags: Int32) -> MarkdownParser {
    let gfm = flags & RenderFlag.gfm != 0
    guard flags & RenderFlag.extras != 0 else {
        return MarkdownParser(profile: gfm ? .gfm : .commonMark)
    }
    let base = gfm ? Profile.gfm.extensions : []
    let profile = Profile(
        name: gfm ? "gfm-with-extras" : "commonmark-with-extras",
        extensions: base + extraImplementations.map { ExtensionConfiguration($0.identifier) }
    )
    return MarkdownParser(profile: profile, extensions: extraImplementations)
}

private func makeRenderer(_ flags: Int32) -> HTMLRenderer {
    let hooks: [NodeKind: HTMLRendererHook] = flags & RenderFlag.extras != 0
        ? [FrontMatter.kind: { _, _ in .replace("") }]
        : [:]
    return HTMLRenderer(allowRawHTML: flags & RenderFlag.rawHTML != 0, hooks: hooks)
}

/// Renders Markdown bytes to an HTML fragment with the selected flags.
public func renderHTML(bytes: [UInt8], flags: Int32) throws -> String {
    try MarkdownHTML.render(bytes: bytes, parser: makeParser(flags), renderer: makeRenderer(flags))
}

/// Test aid: renders exactly as GMSetzer's own specification suite does, with the
/// conformance renderer (raw HTML, comments and all URLs kept) and the GFM
/// extensions chosen by `extensionMask`, one bit per `BuiltinExtension.allCases`
/// entry. A mask of 0 is strict CommonMark. Never use this for untrusted input.
public func renderSpecExample(bytes: [UInt8], extensionMask: Int32) -> String {
    var selected: [ExtensionConfiguration] = []
    for (bit, item) in BuiltinExtension.allCases.enumerated() where extensionMask & (1 << Int32(bit)) != 0 {
        selected.append(ExtensionConfiguration(item.rawValue))
    }
    let profile = selected.isEmpty ? Profile.commonMark : Profile(name: "gfm", extensions: selected)
    return HTMLRenderer.conformance.render(MarkdownParser(profile: profile).parse(bytes: bytes))
}
