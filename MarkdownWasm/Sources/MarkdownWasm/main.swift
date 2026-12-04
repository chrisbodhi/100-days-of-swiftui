// Embedded Swift bridge between JavaScript and GMSetzer.
//
// The module is built as a WebAssembly "reactor": main() never runs, and
// JavaScript calls the exported functions below. Strings cross the boundary
// as UTF-8 bytes in linear memory:
//
//   1. JS calls gms_alloc(n), copies n bytes of Markdown into the returned pointer.
//   2. JS calls gms_render(ptr, n, flags). Swift frees the input and returns a
//      pointer to a result block: [UInt32 length][UInt32 status][length bytes].
//      status 0 = HTML, 1 = error message.
//   3. JS reads the block and calls gms_free(result).

#if arch(wasm32)
import MarkdownRender

/// Packs a status and UTF-8 payload into one heap block owned by the caller.
private func makeResult(status: UInt32, _ text: String) -> UnsafeMutableRawPointer {
    var text = text
    return text.withUTF8 { utf8 in
        let header = 8
        let block = UnsafeMutableRawPointer.allocate(byteCount: header + utf8.count, alignment: 4)
        block.storeBytes(of: UInt32(utf8.count).littleEndian, toByteOffset: 0, as: UInt32.self)
        block.storeBytes(of: status.littleEndian, toByteOffset: 4, as: UInt32.self)
        if let source = utf8.baseAddress {
            (block + header).copyMemory(from: source, byteCount: utf8.count)
        }
        return block
    }
}

@_expose(wasm, "gms_alloc")
@_cdecl("gms_alloc")
func gmsAlloc(_ count: Int32) -> UnsafeMutableRawPointer {
    UnsafeMutableRawPointer.allocate(byteCount: Int(max(count, 1)), alignment: 4)
}

@_expose(wasm, "gms_free")
@_cdecl("gms_free")
func gmsFree(_ pointer: UnsafeMutableRawPointer?) {
    pointer?.deallocate()
}

@_expose(wasm, "gms_render")
@_cdecl("gms_render")
func gmsRender(_ input: UnsafeMutableRawPointer?, _ count: Int32, _ flags: Int32) -> UnsafeMutableRawPointer {
    defer { input?.deallocate() }
    let bytes: [UInt8]
    if let input, count > 0 {
        bytes = Array(UnsafeRawBufferPointer(start: input, count: Int(count)))
    } else {
        bytes = []
    }
    do {
        let html = try renderHTML(bytes: bytes, flags: flags)
        return makeResult(status: 0, html)
    } catch {
        // Embedded Swift has no reflection, so errors cannot be described generically.
        return makeResult(status: 1, "GMSetzer rejected the parser configuration.")
    }
}

/// Test aid for the specification corpora; see renderSpecExample.
@_expose(wasm, "gms_render_spec")
@_cdecl("gms_render_spec")
func gmsRenderSpec(_ input: UnsafeMutableRawPointer?, _ count: Int32, _ extensionMask: Int32) -> UnsafeMutableRawPointer {
    defer { input?.deallocate() }
    let bytes = input.map { Array(UnsafeRawBufferPointer(start: $0, count: Int(count))) } ?? []
    return makeResult(status: 0, renderSpecExample(bytes: bytes, extensionMask: extensionMask))
}
#endif
