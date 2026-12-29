import SwiftUI
import AppKit
import DaozaiCore

/// First-launch 3-step onboarding wizard (also re-openable anytime from Settings → About).
/// Applies choices live to the running island so users immediately see their dock edge and skin.
public struct OnboardingView: View {
    @ObservedObject var vm: DaozaiViewModel
    let onFinish: () -> Void

    @State private var step: Int = 0
    @State private var loginItemEnabled: Bool = LoginItemService.isEnabled

    public init(vm: DaozaiViewModel, onFinish: @escaping () -> Void) {
        self.vm = vm
        self.onFinish = onFinish
    }

    public var body: some View {
        let en = vm.isEnglish
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(en ? "Welcome to Daozai for macOS" : "欢迎使用 岛仔 · Daozai for macOS")
                        .font(.title3.bold())
                    Text(en ? "Set up your Dynamic Island in 3 quick steps (changes preview live)." : "3 步快速定制你的桌面灵动岛（所有改动实时生效预览）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(step + 1) / 3")
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.secondary.opacity(0.14)))
            }
            .padding(20)

            Divider()

            // Step Body
            Group {
                switch step {
                case 0:
                    stepDockAndLanguage(en: en)
                case 1:
                    stepSkinPicker(en: en)
                default:
                    stepInteractionAndLaunch(en: en)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Divider()

            // Footer controls
            HStack {
                if step > 0 {
                    Button(en ? "Back" : "上一步") {
                        withAnimation(.easeInOut(duration: 0.16)) { step -= 1 }
                    }
                } else {
                    Button(en ? "Skip" : "跳过引导") {
                        completeOnboarding()
                    }
                    .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 5) {
                    ForEach(0..<3, id: \.self) { idx in
                        Capsule()
                            .fill(idx == step ? Color.accentColor : Color.secondary.opacity(0.3))
                            .frame(width: idx == step ? 18 : 6, height: 6)
                    }
                }

                Spacer()

                if step < 2 {
                    Button(en ? "Next" : "下一步") {
                        withAnimation(.easeInOut(duration: 0.16)) { step += 1 }
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button(en ? "Start Using Daozai" : "开始使用岛仔") {
                        completeOnboarding()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(width: 560, height: 430)
    }

    private func stepDockAndLanguage(en: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(en ? "1. Language, Dock Edge & Shape" : "1. 选择语言、停靠位置与形态")
                .font(.headline)

            HStack {
                Text(en ? "Interface Language" : "界面语言")
                Spacer()
                Picker("", selection: $vm.settings.language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName(english: en)).tag(lang)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 260)
            }

            HStack {
                Text(en ? "Dock Edge" : "停靠边缘")
                Spacer()
                Picker("", selection: $vm.settings.dockEdge) {
                    ForEach(IslandDockEdge.allCases) { edge in
                        Text(edge.displayName(english: en)).tag(edge)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 260)
            }

            HStack {
                Text(en ? "Island Shape" : "小岛形态")
                Spacer()
                Picker("", selection: $vm.settings.form) {
                    ForEach(IslandForm.allCases) { form in
                        Text(form.displayName(english: en)).tag(form)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 260)
            }

            Text(en
                 ? "Tip: Top Notch blends naturally around the MacBook camera cutout; Left/Right Edge docks as a slim vertical pill."
                 : "提示：顶部刘海形态会自动贴合 MacBook 摄像头；左右侧边停靠会收起为极简 36pt 纵向信息条。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func stepSkinPicker(en: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(en ? "2. Pick Your Favorite Skin (8 Built-in)" : "2. 挑选喜欢的皮肤（8 款原生与动态皮肤）")
                .font(.headline)

            LazyVGrid(columns: [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ], spacing: 10) {
                ForEach(IslandSkin.allCases) { skin in
                    let selected = vm.settings.skin == skin
                    Button {
                        vm.settings.skin = skin
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            swatch(for: skin)
                                .frame(height: 40)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(selected ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: selected ? 2.2 : 1)
                                )
                            Text(skin.displayName(english: en))
                                .font(.system(size: 11.5, weight: .semibold))
                                .lineLimit(1)
                        }
                        .padding(7)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func stepInteractionAndLaunch(en: Bool) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(en ? "3. Interaction & Startup" : "3. 交互习惯与开机自启")
                .font(.headline)

            Toggle(en ? "Hover over island to expand (turn off for click-only)" : "鼠标悬停到小岛时自动展开（关闭则改为仅点击展开）", isOn: $vm.settings.hoverToExpand)
            Toggle(en ? "Two-finger trackpad swipe to flip pages & expand/collapse" : "触控板双指轻扫翻页 / 竖滑展开与收起", isOn: $vm.settings.trackpadSwipeEnabled)
            Toggle(en ? "Auto-hide during fullscreen videos & games" : "全屏视频 / 游戏时自动隐藏小岛", isOn: $vm.settings.autoHideInFullscreen)
            Toggle(en ? "Quiet non-critical alerts during meetings & calls" : "会议免打扰（开会或摄像头/麦克风活跃时静音非关键提醒）", isOn: $vm.settings.autoQuietDuringMeetings)
            Toggle(en ? "Launch Daozai automatically at login" : "开机自动启动岛仔（SMAppService）", isOn: Binding(
                get: { loginItemEnabled },
                set: { next in
                    if LoginItemService.setEnabled(next) {
                        loginItemEnabled = LoginItemService.isEnabled
                    }
                }
            ))

            Text(en
                 ? "Shortcuts: ⌥Space toggles island • ←/→ or 1–9 switches modules • Right-click island anytime for quick controls."
                 : "常用快捷键：⌥Space 呼出/收起 • ←/→ 或 1–9 切页 • 随时右键小岛打开快捷菜单或退出。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
        }
    }

    @ViewBuilder
    private func swatch(for skin: IslandSkin) -> some View {
        switch skin {
        case .classicBlack: Color.black
        case .cream: Color(red: 250/255, green: 245/255, blue: 236/255)
        case .frostedLight: LinearGradient(colors: [.white, Color(white: 0.85)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .frostedDark: LinearGradient(colors: [Color(white: 0.16), Color(white: 0.28)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .liquidGlass: LinearGradient(colors: [Color.white.opacity(0.45), DaozaiColors.blue.opacity(0.35), Color.black.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .floatingCloud: LinearGradient(colors: [DaozaiColors.purple.opacity(0.85), DaozaiColors.cyan.opacity(0.65), .black], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .snowfall:
            ZStack {
                LinearGradient(colors: [Color(red: 14/255, green: 24/255, blue: 48/255), Color(red: 28/255, green: 46/255, blue: 78/255)], startPoint: .top, endPoint: .bottom)
                Image(systemName: "snowflake").foregroundStyle(.white.opacity(0.85))
            }
        case .gentleRain:
            ZStack {
                LinearGradient(colors: [Color(red: 12/255, green: 28/255, blue: 36/255), Color(red: 24/255, green: 52/255, blue: 62/255)], startPoint: .top, endPoint: .bottom)
                Image(systemName: "cloud.drizzle.fill").foregroundStyle(DaozaiColors.cyan.opacity(0.9))
            }
        }
    }

    private func completeOnboarding() {
        vm.settings.hasCompletedOnboarding = true
        onFinish()
    }
}
