// Draws web pages with WebKit and saves them as PNGs, 1240×740 points at 2x (MAC_CAPTURE in frames.mjs):
//   swift page-capture.swift <url> <light|dark> <out.png> [<url> <light|dark> <out.png> …]
// The view is twice that size and zoomed to 200 %, so the result is the same on a display that isn't Retina.
import AppKit
import WebKit

struct Failure: Error, CustomStringConvertible {
    let description: String
}

@MainActor
func capture(_ url: URL, dark: Bool, to file: URL) async throws {
    let size = NSSize(width: 2480, height: 1480)
    let frame = NSRect(origin: .zero, size: size)
    let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    let view = WKWebView(frame: frame)
    view.pageZoom = 2
    window.contentView = view
    view.load(URLRequest(url: url))

    // The page is ready when it shows the open save's text.
    let ready = "document.querySelector('.reader .page')?.shadowRoot?.querySelector('p') != null"
    var tries = 0
    while (try? await view.evaluateJavaScript(ready)) as? Bool != true {
        tries += 1
        guard tries < 100 else { throw Failure(description: "\(url) didn't show a save") }
        try await Task.sleep(for: .milliseconds(100))
    }
    try await Task.sleep(for: .milliseconds(500))

    let configuration = WKSnapshotConfiguration()
    configuration.afterScreenUpdates = true
    let image = try await view.takeSnapshot(configuration: configuration)
    guard
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
            bitsPerPixel: 0),
        let context = NSGraphicsContext(bitmapImageRep: bitmap)
    else { throw Failure(description: "couldn't make a bitmap") }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    image.draw(in: frame)
    NSGraphicsContext.restoreGraphicsState()
    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        throw Failure(description: "couldn't make a PNG")
    }
    try png.write(to: file)
    print("  \(file.lastPathComponent)")
}

NSApplication.shared.setActivationPolicy(.prohibited)
let arguments = Array(CommandLine.arguments.dropFirst())
Task { @MainActor in
    do {
        guard !arguments.isEmpty, arguments.count.isMultiple(of: 3) else {
            throw Failure(description: "usage: page-capture.swift <url> <light|dark> <out.png> …")
        }
        for start in stride(from: 0, to: arguments.count, by: 3) {
            guard let url = URL(string: arguments[start]) else {
                throw Failure(description: "not a URL: \(arguments[start])")
            }
            try await capture(url, dark: arguments[start + 1] == "dark", to: URL(filePath: arguments[start + 2]))
        }
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("error: \(error)\n".utf8))
        exit(1)
    }
}
NSApplication.shared.run()
