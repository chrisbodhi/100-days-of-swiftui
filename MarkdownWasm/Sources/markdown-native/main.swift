// Native reference renderer: the same MarkdownRender code compiled with the
// full Swift runtime. Used to check the Wasm build output byte for byte.
//
//   swift run markdown-native [flags] < input.md
import Foundation
import MarkdownRender

//   swift run markdown-native --spec <extensionMask> < input.md
let arguments = Array(CommandLine.arguments.dropFirst())
let input = [UInt8](FileHandle.standardInput.readDataToEndOfFile())
if arguments.first == "--spec" {
    let mask = arguments.count > 1 ? Int32(arguments[1]) ?? 0 : 0
    FileHandle.standardOutput.write(Data(renderSpecExample(bytes: input, extensionMask: mask).utf8))
    exit(0)
}
let flags = arguments.first.flatMap { Int32($0) } ?? RenderFlag.gfm
do {
    FileHandle.standardOutput.write(Data(try renderHTML(bytes: input, flags: flags).utf8))
} catch {
    FileHandle.standardError.write(Data("error: \(error)\n".utf8))
    exit(1)
}
