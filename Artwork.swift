import SwiftUI

extension Color {
    init(rgb: Int) {
        self.init(.sRGB, red: Double((rgb >> 16) & 255) / 255,
                  green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

/// Original vector artwork shared by the control panel and the app icon.
struct Shine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let x = rect.midX, y = rect.midY, r = min(rect.width, rect.height) / 2
        path.move(to: CGPoint(x: x, y: y - r))
        for i in 0..<4 {
            let a = CGFloat(i) * .pi / 2
            func point(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
                CGPoint(x: x + r * (u * cos(a) - v * sin(a)), y: y + r * (u * sin(a) + v * cos(a)))
            }
            path.addCurve(to: point(1, 0), control1: point(0.17, -0.29), control2: point(0.29, -0.17))
        }
        return path
    }
}

struct Keys: View {
    let icon: Bool

    private func key(_ width: CGFloat, tint: Bool = false) -> some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(tint ? Color(rgb: 0x087673) : Color(rgb: 0x82bdbb))
            .frame(width: width, height: 12)
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(LinearGradient(colors: tint
                        ? [Color(rgb: 0x46d6b9), Color(rgb: 0x0ea496)]
                        : [.white, Color(rgb: 0xe3f4f2)], startPoint: .top, endPoint: .bottom))
                    .frame(height: 10.3)
            }
            .shadow(color: .black.opacity(0.13), radius: 0.6, y: 0.7)
    }

    var body: some View {
        ZStack {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(LinearGradient(colors: [Color(rgb: 0x7cc4bf), Color(rgb: 0x318a87)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: 127, height: 74).offset(y: 2)
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(LinearGradient(colors: [Color(rgb: 0xe3fffa), Color(rgb: 0xa9dcd8)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .stroke(.white.opacity(0.75), lineWidth: 1)
                    .frame(width: 127, height: 71)
                VStack(spacing: 3) {
                    HStack(spacing: 3) { ForEach(0..<8, id: \.self) { key(11, tint: $0 == 0) } }
                    HStack(spacing: 3) {
                        key(18)
                        ForEach(0..<6, id: \.self) { _ in key(11) }
                        key(18)
                    }
                    HStack(spacing: 3) {
                        key(18)
                        ForEach(0..<6, id: \.self) { _ in key(11) }
                        key(18)
                    }
                    HStack(spacing: 3) { key(14); key(12); key(45); key(12); key(14) }
                }
            }
            .rotationEffect(.degrees(-9))
            .shadow(color: Color(rgb: 0x00635d).opacity(0.23), radius: 5, y: 7)
            .offset(x: -4, y: 8)
            Shine().fill(icon ? .white : Color(rgb: 0x14b7a1))
                .stroke(icon ? Color(rgb: 0x239e95) : Color(rgb: 0xf0fcfa), lineWidth: 2)
                .frame(width: 35, height: 35).offset(x: 52, y: -36)
            Shine().fill(icon ? Color(rgb: 0xc9fff5) : Color(rgb: 0x56cfb4))
                .frame(width: 16, height: 16).offset(x: 72, y: -15)
            Shine().fill(icon ? .white : Color(rgb: 0x79dcca))
                .frame(width: 11, height: 11).offset(x: -62, y: -32)
        }
        .frame(width: 168, height: 128)
        .accessibilityHidden(true)
    }
}
