// Renders the SleepiTalk app icon (1024×1024 PNGs).
// Usage: swift tools/render_icon.swift <output-dir>
import AppKit
import SwiftUI

struct Bubble: Shape {
    func path(in r: CGRect) -> Path {
        let body = Path(roundedRect: CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height * 0.8),
                     cornerRadius: r.height * 0.28)
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.22, y: r.minY + r.height * 0.75))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.12, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.42, y: r.minY + r.height * 0.75))
        p.closeSubpath()
        return body.union(p)
    }
}

struct IconView: View {
    let dark: Bool

    var body: some View {
        ZStack {
            if !dark {
                LinearGradient(colors: [Color(red: 47 / 255, green: 56 / 255, blue: 82 / 255),
                                        Color(red: 17 / 255, green: 19 / 255, blue: 28 / 255)],
                               startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [Color(red: 159 / 255, green: 176 / 255, blue: 204 / 255).opacity(0.16), .clear],
                               center: UnitPoint(x: 0.62, y: 0.32), startRadius: 0, endRadius: 520)
            }

            // Stars
            ForEach(Array(stars.enumerated()), id: \.offset) { _, s in
                Image(systemName: "sparkle")
                    .font(.system(size: s.2, weight: .bold))
                    .foregroundStyle(Color(red: 159 / 255, green: 176 / 255, blue: 204 / 255).opacity(0.7))
                    .position(x: s.0, y: s.1)
            }

            // Crescent moon
            Circle()
                .fill(LinearGradient(colors: [Color(red: 223 / 255, green: 227 / 255, blue: 238 / 255),
                                              Color(red: 169 / 255, green: 181 / 255, blue: 205 / 255)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 560, height: 560)
                .mask {
                    ZStack {
                        Rectangle()
                        Circle().frame(width: 470, height: 470).offset(x: 150, y: -110)
                            .blendMode(.destinationOut)
                    }
                    .compositingGroup()
                }
                .shadow(color: Color(red: 159 / 255, green: 176 / 255, blue: 204 / 255).opacity(0.25), radius: 40)
                .position(x: 430, y: 520)

            // Speech bubble with waveform
            ZStack {
                Bubble()
                    .fill(LinearGradient(colors: [Color(red: 93 / 255, green: 108 / 255, blue: 148 / 255),
                                                  Color(red: 67 / 255, green: 79 / 255, blue: 112 / 255)],
                                         startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
                HStack(spacing: 22) {
                    ForEach([0.35, 0.7, 1.0, 0.6, 0.3], id: \.self) { h in
                        Capsule()
                            .fill(Color(red: 230 / 255, green: 232 / 255, blue: 242 / 255))
                            .frame(width: 30, height: 170 * h)
                    }
                }
                .offset(y: -32)
            }
            .frame(width: 400, height: 330)
            .position(x: 640, y: 640)
        }
        .frame(width: 1024, height: 1024)
    }

    private var stars: [(CGFloat, CGFloat, CGFloat)] {
        [(780, 200, 70), (880, 360, 40), (650, 130, 36), (200, 820, 40), (870, 880, 30)]
    }
}

@MainActor
func render(_ view: some View, to url: URL) {
    let renderer = ImageRenderer(content: view)
    renderer.scale = 1
    guard let cg = renderer.cgImage else { fatalError("render failed") }
    let rep = NSBitmapImageRep(cgImage: cg)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

let out = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? ".")
MainActor.assumeIsolated {
    render(IconView(dark: false), to: out.appending(path: "AppIcon.png"))
    render(IconView(dark: true), to: out.appending(path: "AppIcon-Dark.png"))
}
print("ok")
