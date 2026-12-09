// Draws the app icon and writes Resources/AppIcon.icns.
// Run: source scripts/env.sh && swift scripts/make-icon.swift
import AppKit
import SwiftUI

struct Icon: View {
    var body: some View {
        ZStack {
            // macOS icon body: 824 pt rounded square inside a 1024 canvas, with a soft shadow.
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(red: 0.62, green: 0.53, blue: 1.0), Color(red: 0.33, green: 0.22, blue: 0.78)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .strokeBorder(.white.opacity(0.18), lineWidth: 4))
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.28), radius: 24, y: 14)

            // A ring chart: three slices of white at different strengths.
            ZStack {
                arc(from: 0.0, to: 0.56, opacity: 1.0)
                arc(from: 0.585, to: 0.80, opacity: 0.7)
                arc(from: 0.825, to: 0.975, opacity: 0.42)
            }
            .frame(width: 450, height: 450)
            .offset(x: -10, y: 22)

            // A sparkle: "cleaned up".
            Image(systemName: "sparkle")
                .font(.system(size: 170, weight: .semibold))
                .foregroundStyle(.white)
                .offset(x: 250, y: -250)
        }
        .frame(width: 1024, height: 1024)
    }

    func arc(from start: Double, to end: Double, opacity: Double) -> some View {
        Circle()
            .trim(from: start, to: end)
            .stroke(.white.opacity(opacity), style: StrokeStyle(lineWidth: 104, lineCap: .butt))
            .rotationEffect(.degrees(-90))
    }
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent("build/AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

MainActor.assumeIsolated {
    for (points, scales) in [(16, [1, 2]), (32, [1, 2]), (128, [1, 2]), (256, [1, 2]), (512, [1, 2])] {
        for scale in scales {
            let pixels = points * scale
            let renderer = ImageRenderer(content: Icon())
            renderer.scale = CGFloat(pixels) / 1024
            guard let cg = renderer.cgImage else { continue }
            let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!
            let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
            try! png.write(to: iconset.appendingPathComponent(name))
        }
    }
}

let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try task.run()
task.waitUntilExit()
print(task.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns" : "iconutil failed")
