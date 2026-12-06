#!/usr/bin/env swift
import AppKit
import SwiftUI

/// Rounded-corner play triangle with optical centering (Apple SF Symbols / Swiss geometric style).
struct OpticalPlayTriangle: Shape {
    var cornerRadiusRatio: CGFloat = 0.14

    func path(in rect: CGRect) -> Path {
        // Equilateral-ish play triangle shifted slightly right for optical balance
        let w = rect.width
        let h = rect.height
        let p1 = CGPoint(x: rect.minX + w * 0.14, y: rect.minY + h * 0.08)
        let p2 = CGPoint(x: rect.minX + w * 0.14, y: rect.maxY - h * 0.08)
        let p3 = CGPoint(x: rect.maxX - w * 0.06, y: rect.midY)

        let points = [p1, p2, p3]
        let radius = min(w, h) * cornerRadiusRatio

        var path = Path()
        for i in 0..<3 {
            let prev = points[(i + 2) % 3]
            let curr = points[i]
            let next = points[(i + 1) % 3]

            let v1 = CGVector(dx: prev.x - curr.x, dy: prev.y - curr.y)
            let v2 = CGVector(dx: next.x - curr.x, dy: next.y - curr.y)
            let l1 = hypot(v1.dx, v1.dy)
            let l2 = hypot(v2.dx, v2.dy)

            let start = CGPoint(x: curr.x + v1.dx / l1 * radius, y: curr.y + v1.dy / l1 * radius)
            let end = CGPoint(x: curr.x + v2.dx / l2 * radius, y: curr.y + v2.dy / l2 * radius)

            if i == 0 {
                path.move(to: start)
            } else {
                path.addLine(to: start)
            }
            path.addQuadCurve(to: end, control: curr)
        }
        path.closeSubpath()
        return path
    }
}

/// Programmatic macOS App Icon following Apple HIG metrics (824/1024 continuous squircle,
/// subtle specular top rim, Swiss minimalist Claude/Codex aesthetic).
struct VideoRefBoardIconView: View {
    let canvasSize: CGFloat

    var body: some View {
        let s = canvasSize / 1024.0
        let iconBox = 824.0 * s
        let outerRadius = iconBox * 0.2237 // Apple HIG continuous squircle ratio

        let glyphW = 472.0 * s
        let gap = 28.0 * s
        let mainH = 266.0 * s
        let subH = 148.0 * s
        let subW = (glyphW - gap) / 2.0
        let cardRadius = 38.0 * s
        let subRadius = 32.0 * s

        ZStack {
            Color.clear

            // Main Apple Continuous Squircle body
            ZStack {
                // Subtle matte obsidian vertical gradient (Claude / Codex calm neutrality)
                RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.145, green: 0.145, blue: 0.155),
                                Color(red: 0.082, green: 0.082, blue: 0.088)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                // Ultra-subtle ambient top radial sheen (Apple HIG surface depth)
                RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.white.opacity(0.055),
                                Color.clear
                            ],
                            center: UnitPoint(x: 0.5, y: 0.12),
                            startRadius: 10 * s,
                            endRadius: 520 * s
                        )
                    )

                // Minimalist 3-frame Bento Reference Board Glyph
                VStack(spacing: gap) {
                    // Top hero video frame with negative-space optical play symbol
                    ZStack {
                        RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.972, green: 0.964, blue: 0.948),
                                        Color(red: 0.935, green: 0.925, blue: 0.905)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )

                        OpticalPlayTriangle(cornerRadiusRatio: 0.16)
                            .fill(Color(red: 0.105, green: 0.105, blue: 0.112))
                            .frame(width: 112 * s, height: 112 * s)
                            .offset(x: 6 * s) // Optical centering
                    }
                    .frame(width: glyphW, height: mainH)

                    // Bottom pair of reference comparison tiles (layered opacity for quiet hierarchy)
                    HStack(spacing: gap) {
                        RoundedRectangle(cornerRadius: subRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.955, green: 0.946, blue: 0.930),
                                        Color(red: 0.915, green: 0.905, blue: 0.885)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: subW, height: subH)

                        RoundedRectangle(cornerRadius: subRadius, style: .continuous)
                            .fill(Color(red: 0.955, green: 0.946, blue: 0.930).opacity(0.36))
                            .overlay(
                                RoundedRectangle(cornerRadius: subRadius, style: .continuous)
                                    .stroke(Color(red: 0.955, green: 0.946, blue: 0.930).opacity(0.28), lineWidth: max(1.0, 4.0 * s))
                            )
                            .frame(width: subW, height: subH)
                    }
                }
                .shadow(color: Color.black.opacity(0.28), radius: 14 * s, x: 0, y: 8 * s)

                // Apple HIG crisp 1px specular rim highlight along squircle edge
                RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.26),
                                Color.white.opacity(0.08),
                                Color.white.opacity(0.03)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: max(1.0, 2.5 * s)
                    )
            }
            .frame(width: iconBox, height: iconBox)
            .shadow(color: Color.black.opacity(0.36), radius: 22 * s, x: 0, y: 12 * s)
        }
        .frame(width: canvasSize, height: canvasSize)
    }
}

@MainActor
func generateAllIcons() throws {
    let scriptDir = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent().path
    let outDir = "\(scriptDir)/assets"
    let iconsetDir = "\(outDir)/AppIcon.iconset"
    let fm = FileManager.default
    try? fm.createDirectory(atPath: outDir, withIntermediateDirectories: true)
    try? fm.removeItem(atPath: iconsetDir)
    try fm.createDirectory(atPath: iconsetDir, withIntermediateDirectories: true)

    let specs: [(String, Int)] = [
        ("icon_16x16.png", 16),
        ("icon_16x16@2x.png", 32),
        ("icon_32x32.png", 32),
        ("icon_32x32@2x.png", 64),
        ("icon_128x128.png", 128),
        ("icon_128x128@2x.png", 256),
        ("icon_256x256.png", 256),
        ("icon_256x256@2x.png", 512),
        ("icon_512x512.png", 512),
        ("icon_512x512@2x.png", 1024)
    ]

    for (filename, px) in specs {
        let view = VideoRefBoardIconView(canvasSize: CGFloat(px))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1.0
        guard let cgImg = renderer.cgImage else {
            fputs("Failed to render \(filename)\n", stderr)
            exit(1)
        }
        let rep = NSBitmapImageRep(cgImage: cgImg)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            fputs("Failed to encode PNG for \(filename)\n", stderr)
            exit(1)
        }
        try data.write(to: URL(fileURLWithPath: "\(iconsetDir)/\(filename)"))
        if px == 1024 {
            try data.write(to: URL(fileURLWithPath: "\(outDir)/AppIcon.png"))
        }
    }
    print("Pure-SwiftUI Apple HIG vector iconset generated at \(iconsetDir)")
}

// Bootstrap minimal NSApplication so SwiftUI ImageRenderer works cleanly in CLI script
let _ = NSApplication.shared
try MainActor.assumeIsolated {
    try generateAllIcons()
}
