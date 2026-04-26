#!/usr/bin/env swift
import AppKit

let size: CGFloat = 1024

// Cream background (#F7F2E8) + deep forest icon (#02442E)
let backgroundColor = NSColor(srgbRed: 247/255, green: 242/255, blue: 232/255, alpha: 1.0)
let symbolColor = NSColor(srgbRed: 2/255, green: 68/255, blue: 46/255, alpha: 1.0)

guard CommandLine.arguments.count > 1 else {
    print("Usage: generate-icon.swift <output.png>")
    exit(1)
}
let outputPath = CommandLine.arguments[1]

let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()

// Rounded square background — macOS 11+ icons use ~22.5% corner radius
let cornerRadius = size * 0.2237
let bgPath = NSBezierPath(
    roundedRect: NSRect(x: 0, y: 0, width: size, height: size),
    xRadius: cornerRadius,
    yRadius: cornerRadius
)
backgroundColor.setFill()
bgPath.fill()

// Centered "waveform" SF Symbol
let symbolPointSize = size * 0.55
let config = NSImage.SymbolConfiguration(pointSize: symbolPointSize, weight: .semibold)

guard let baseSymbol = NSImage(systemSymbolName: "waveform", accessibilityDescription: nil),
      let configuredSymbol = baseSymbol.withSymbolConfiguration(config) else {
    print("Failed to create SF Symbol")
    exit(1)
}

// Tint the symbol via destinationIn composite trick: fill the bounds with the
// target color, then keep only the alpha of the glyph.
let tinted = NSImage(size: configuredSymbol.size)
tinted.lockFocus()
symbolColor.set()
NSRect(origin: .zero, size: configuredSymbol.size).fill()
configuredSymbol.draw(at: .zero, from: .zero, operation: .destinationIn, fraction: 1.0)
tinted.unlockFocus()

let drawRect = NSRect(
    x: (size - tinted.size.width) / 2,
    y: (size - tinted.size.height) / 2,
    width: tinted.size.width,
    height: tinted.size.height
)
tinted.draw(in: drawRect)

image.unlockFocus()

// Encode as PNG
guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let pngData = bitmap.representation(using: .png, properties: [:]) else {
    print("Failed to encode PNG")
    exit(1)
}

try pngData.write(to: URL(fileURLWithPath: outputPath))
print("Wrote \(outputPath)")
