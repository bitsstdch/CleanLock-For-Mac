import AppKit
import SwiftUI

private struct Icon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 43, style: .continuous)
                .fill(LinearGradient(colors: [Color(rgb: 0x68ebd0), Color(rgb: 0x11b3a9),
                                               Color(rgb: 0x076975)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .stroke(.white.opacity(0.35), lineWidth: 1)
                .frame(width: 168, height: 168)
                .shadow(color: .black.opacity(0.20), radius: 4, y: 4)
            Keys(icon: true).scaleEffect(1.02)
        }.frame(width: 204, height: 204)
    }
}

@main
struct DrawIcon {
    @MainActor static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for dimension in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let renderer = ImageRenderer(content: Icon())
                renderer.scale = CGFloat(dimension * scale) / 204
                guard let cg = renderer.cgImage else { fatalError("Rendering failed") }
                let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!
                let filename = "icon_\(dimension)x\(dimension)" + (scale == 1 ? "" : "@2x") + ".png"
                try png.write(to: folder.appendingPathComponent(filename))
            }
        }
    }
}
