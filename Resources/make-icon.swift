// Gera Resources/AppIcon.icns a partir de AppIcon.svg e, nos tamanhos em que o detalhe some, de AppIconSmall.svg.
// Uso: swift Resources/make-icon.swift
import AppKit

let resources = URL(filePath: #filePath).deletingLastPathComponent()
let output = resources.appending(path: "AppIcon.icns")
let largestSmallSide = 32
let iconset = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).iconset")

func drawing(_ name: String) -> NSImage {
    let file = resources.appending(path: name)
    guard let image = NSImage(contentsOf: file) else { fatalError("Não consegui abrir \(file.path)") }
    return image
}

func png(_ image: NSImage, side: Int) -> Data? {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ) else { return nil }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
    return bitmap.representation(using: .png, properties: [:])
}

let regular = drawing("AppIcon.svg"), small = drawing("AppIconSmall.svg")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }
for points in [16, 32, 128, 256, 512] {
    for (scale, suffix) in [(1, ""), (2, "@2x")] {
        let side = points * scale
        let image = side <= largestSmallSide ? small : regular
        try png(image, side: side)?.write(to: iconset.appending(path: "icon_\(points)x\(points)\(suffix).png"))
    }
}
let iconutil = try Process.run(URL(filePath: "/usr/bin/iconutil"), arguments: ["-c", "icns", "-o", output.path, iconset.path])
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
