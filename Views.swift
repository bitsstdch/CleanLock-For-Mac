import SwiftUI

enum Page { case home, permission, limited }

@MainActor
final class PanelState: ObservableObject {
    @Published var seconds = 60
    @Published var page = Page.home
    @Published var authorized = false
    @Published var message = ""
    @Published var isCoolingDown = false
    var begin: (Scope) -> Void = { _ in }
    var settings: () -> Void = {}
    var reveal: () -> Void = {}
}

private struct ActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(LinearGradient(colors: [Color(rgb: 0x078a80), Color(rgb: 0x00736f)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: Color(rgb: 0x00665c).opacity(0.15), radius: 6, y: 3)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
    }
}

struct Panel: View {
    @ObservedObject var model: PanelState
    @Environment(\.colorScheme) private var scheme
    static let size = CGSize(width: 416, height: 492)

    private var dark: Bool { scheme == .dark }
    private var accent: Color { Color(rgb: dark ? 0x68e3cc : 0x006e68) }
    private var ink: Color { Color(rgb: dark ? 0xeffffa : 0x142f31) }
    private var detail: Color { Color(rgb: dark ? 0xb1c3c4 : 0x53646a) }
    private var permissionName: String {
        if #available(macOS 27.3, *) { return "系统与 App 保护覆盖" }
        if #available(macOS 27.0, *) { return "设备控制和数据访问" }
        return "辅助功能"
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: dark ? [Color(rgb: 0x163633), Color(rgb: 0x182122), Color(rgb: 0x182122)]
                           : [Color(rgb: 0xe1f8f2), Color(rgb: 0xf9fbfc), .white],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            Group {
                switch model.page {
                case .home: home
                case .permission: permissions
                case .limited: limited
                }
            }
            .padding(.horizontal, 32)
            .foregroundStyle(ink)
            .disabled(model.isCoolingDown)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .ignoresSafeArea()
    }

    private var home: some View {
        VStack(spacing: 0) {
            Keys(icon: false).scaleEffect(1.04).frame(height: 122)
            Text("清洁锁").font(.system(size: 28, weight: .bold)).padding(.top, 6)
            Text("暂时屏蔽键盘、触控板、触屏和鼠标输入")
                .font(.system(size: 14)).foregroundStyle(detail).padding(.top, 7)
            HStack {
                Text("清洁时长").font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("到时自动解锁").foregroundStyle(detail).font(.system(size: 12))
            }.padding(.top, 29)
            HStack(spacing: 4) {
                ForEach(CleaningSession.choices, id: \.self) { time in
                    let selected = model.seconds == time
                    Button {
                        model.seconds = time
                        model.message = ""
                    } label: {
                        Text(time < 60 ? "\(time) 秒" : "\(time / 60) 分钟")
                            .font(.system(size: 14, weight: selected ? .semibold : .regular))
                            .foregroundStyle(selected ? accent : detail)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background {
                                if selected {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(dark ? Color(rgb: 0x304948) : .white)
                                        .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                                }
                            }.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }.padding(4)
                .background(ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .padding(.top, 9)
            Button {
                model.message = ""
                if model.authorized { model.begin(.global) } else { model.page = .permission }
            } label: {
                Label(model.authorized ? "开始清洁" : "设置全局拦截",
                      systemImage: model.authorized ? "lock.fill" : "lock.shield")
            }.buttonStyle(ActionStyle()).padding(.top, 20)
            Group {
                if !model.message.isEmpty {
                    Text(model.message).font(.system(size: 13, weight: .medium))
                } else if model.authorized {
                    Label("全局权限已开启", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 13))
                } else {
                    Button("使用免授权全屏模式") { model.page = .limited }
                        .buttonStyle(.plain).font(.system(size: 13, weight: .medium))
                }
            }
            .foregroundStyle(accent).frame(height: 47)
            Divider().opacity(0.55)
            VStack(spacing: 5) {
                Text("2 秒内连按 3 次 Esc 可提前解锁")
                Text("请避开电源键和触控 ID，部分系统手势仍可用")
            }
            .font(.system(size: 12)).foregroundStyle(detail).padding(.top, 14)
        }
        .padding(.top, 10)
    }

    private func heading(_ title: String, icon: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 34, weight: .medium))
                .foregroundStyle(accent)
                .frame(width: 66, height: 66)
                .background(accent.opacity(0.09), in: .circle)
            Text(title).font(.system(size: 23, weight: .bold))
        }
    }

    private func step(_ index: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(String(index)).font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(accent).frame(width: 21, height: 21)
                .background(accent.opacity(0.1), in: .circle)
            Text(text).font(.system(size: 14)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private var back: some View {
        Button("返回") { model.page = .home; model.message = "" }
            .buttonStyle(.plain).foregroundStyle(detail)
            .font(.system(size: 14, weight: .medium))
    }

    private var permissions: some View {
        VStack(spacing: 0) {
            heading("设置全局拦截", icon: "lock.shield")
            Text("此权限可控制其他 App，范围较广。清洁锁只在清洁时过滤输入，不保存按键内容，也不联网。")
                .foregroundStyle(detail).font(.system(size: 13))
                .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12).padding(.bottom, 19)
            VStack(spacing: 13) {
                step(1, "在“系统设置”中打开“隐私与安全” → “\(permissionName)”。")
                if #available(macOS 27.3, *) {
                    step(2, "点“＋”添加“清洁锁”。如你信任此应用并同意全局授权，选择“覆盖系统保护”。")
                } else {
                    step(2, "在列表中开启“清洁锁”。如果列表里没有，请点“＋”添加此应用。")
                }
                step(3, "返回清洁锁，点“开始清洁”。若状态未更新，请退出后重新打开。")
            }
            Button(action: model.settings) {
                Label("打开系统设置", systemImage: "gearshape")
            }.buttonStyle(ActionStyle()).padding(.top, 22)
            HStack(spacing: 30) {
                back
                Button("在访达中显示清洁锁", action: model.reveal)
                    .buttonStyle(.plain).foregroundStyle(accent).font(.system(size: 13))
            }.padding(.top, 17)
        }.padding(.top, 13)
    }

    private var limited: some View {
        VStack(spacing: 0) {
            heading("免授权全屏模式", icon: "rectangle.inset.filled.and.person.filled")
            VStack(spacing: 17) {
                step(1, "全屏遮罩会拦截送到清洁窗口的按键、点击、滚动与触摸。")
                step(2, "系统快捷键、功能键和部分手势仍可生效。窗口失去焦点时，防误触会自动结束。")
                step(3, "2 秒内连按 3 次 Esc 可提前退出。请避开电源键和触控 ID。")
            }.padding(.vertical, 28)
            Button { model.begin(.window) } label: {
                Label("开始全屏模式 · \(model.seconds) 秒", systemImage: "rectangle.expand.vertical")
            }.buttonStyle(ActionStyle())
            back.padding(.top, 18)
        }.padding(.top, 14)
    }
}

@MainActor
final class CountdownState: ObservableObject {
    @Published var left: Double
    @Published var presses = 0
    let total: Double
    let scope: Scope

    init(seconds: Int, scope: Scope) {
        total = Double(seconds)
        left = total
        self.scope = scope
    }
}

struct Shield: View {
    @ObservedObject var model: CountdownState
    private var time: String {
        let n = Int(model.left.rounded(.up))
        return String(format: "%02d:%02d", n / 60, n % 60)
    }

    var body: some View {
        let urgent = model.left <= 5
        let color = Color(rgb: urgent ? 0xffc477 : 0x73e3ca)
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 21) {
                ZStack {
                    Circle().stroke(.white.opacity(0.14), lineWidth: 4)
                    Circle().trim(from: 0, to: model.left / model.total)
                        .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 9) {
                        Image(systemName: urgent ? "hand.raised.fill" :
                                (model.scope == .global ? "lock.fill" : "rectangle.dashed"))
                            .font(.system(size: 23)).foregroundStyle(color)
                        Text(time).font(.system(size: 47, weight: .medium, design: .rounded))
                            .monospacedDigit().foregroundStyle(.white)
                        Text(urgent ? "请停手，即将解锁" : (model.scope == .global ? "全局拦截中" : "仅限全屏窗口"))
                            .font(.system(size: 15, weight: .semibold)).foregroundStyle(color)
                    }
                }.frame(width: 216, height: 216)
                VStack(spacing: 9) {
                    Text(model.presses == 0 ? "2 秒内连按 3 次 Esc 可提前解锁" : "再按 \(3 - model.presses) 次 Esc 解锁")
                        .font(.system(size: 15, weight: .medium)).foregroundStyle(.white.opacity(0.84))
                    Text(model.scope == .global ? "请避开电源键和触控 ID" : "系统快捷键和部分手势仍可生效")
                        .font(.system(size: 13)).foregroundStyle(.white.opacity(0.63))
                }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
