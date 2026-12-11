import AppKit
import SwiftUI
import KeFanCore

struct KeFanMenuView: View {
    @ObservedObject var state: KeFanState
    let onSettings: () -> Void
    @State private var settingsHovered = false
    @State private var exitHovered = false
    @State private var showingServiceGuide = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("KeFan").font(.headline)
                Spacer()
                Text(state.readError ? "读取失败" : state.busy ? "切换中…" : "")
                    .font(.caption)
                    .foregroundStyle(!state.readError
                                     ? Color.secondary : Color.orange)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 6)
            Divider()

            section("风扇")
            if state.fans.isEmpty {
                Text(state.readError ? "无法读取风扇" : "正在读取…").foregroundStyle(.secondary)
                    .padding(.horizontal, 12).padding(.vertical, 4)
            }
            ForEach(state.fans.sorted { $0.id < $1.id }) { fan in
                HStack {
                    Text(fan.id == 0 ? "左风扇" : "右风扇")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(fan.actualRPM) RPM")
                        .font(.system(.body, design: .monospaced))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 2)
            }
            Divider().padding(.vertical, 5)

            section("档位")
            KeFanPresetRow(title: "Default", detail: "macOS 自动",
                           accessibilityText: "Default，macOS 自动控制",
                           isSelected: state.activeMode == .defaultMode,
                           isEnabled: state.serviceReady && !state.busy && !state.readError) {
                state.restoreAuto()
            }
            ForEach(state.presets) { preset in
                KeFanPresetRow(title: preset.name,
                               detail: "\(preset.leftRPM.formatted()) / \(preset.rightRPM.formatted())",
                               accessibilityText: "\(preset.name)，左风扇 \(preset.leftRPM) RPM，右风扇 \(preset.rightRPM) RPM",
                               isSelected: state.activeMode == .preset(preset.id),
                               isEnabled: state.serviceReady && !state.busy && !state.readError) {
                    state.apply(preset)
                }
            }
            KeFanPresetRow(title: "Full", detail: fullSpeedDetail,
                           accessibilityText: "Full，两只风扇全速运行",
                           isSelected: state.activeMode == .full,
                           isEnabled: state.serviceReady && !state.busy && !state.readError && state.fans.count == 2) {
                state.applyFull()
            }

            Divider().padding(.vertical, 5)
            if !state.serviceReady && state.canControl {
                Button { showingServiceGuide = true } label: {
                    Label("启用手动控速", systemImage: "lock.shield")
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12).padding(.vertical, 5)
            }
            HStack(spacing: 8) {
                Button(action: onSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15))
                        .frame(width: 28, height: 24)
                        .background(settingsHovered ? Color.primary.opacity(0.09) : .clear,
                                    in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .onHover { settingsHovered = $0 }
                .animation(.easeOut(duration: 0.16), value: settingsHovered)
                .help("设置档位")
                .accessibilityLabel("设置档位")
                Spacer()
                Button("退出 KeFan") { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(exitHovered ? Color.primary : Color.secondary)
                    .onHover { exitHovered = $0 }
                    .animation(.easeOut(duration: 0.16), value: exitHovered)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(width: 290)
        .fixedSize(horizontal: false, vertical: true)
        .task { await state.watchReadings() }
        .task { await state.checkService() }
        .alert("启用手动控速", isPresented: $showingServiceGuide) {
            Button("复制安装命令") {
                let script = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/install-control.sh").path
                let quoted = "'" + script.replacingOccurrences(of: "'", with: "'\\''") + "'"
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("/bin/bash " + quoted, forType: .string)
            }
            Button("关闭", role: .cancel) {}
        } message: {
            Text("在终端运行安装命令，按提示授权后台服务，再重新打开菜单。")
        }
        .alert("操作失败", isPresented: Binding(
            get: { state.errorMessage != nil },
            set: { if !$0 { state.clearError() } }
        )) {
            Button("知道了", role: .cancel) { state.clearError() }
        } message: {
            Text(state.errorMessage ?? "")
        }
    }

    private var fullSpeedDetail: String {
        let fans = state.fans.sorted { $0.id < $1.id }
        guard fans.count == 2 else { return "最高转速" }
        return "\(fans[0].maximumRPM.formatted()) / \(fans[1].maximumRPM.formatted())"
    }

    private func section(_ title: String) -> some View {
        Text(title).font(.caption).foregroundStyle(.tertiary)
            .padding(.horizontal, 12).padding(.top, 5).padding(.bottom, 3)
    }
}

private struct KeFanPresetRow: View {
    let title: String
    let detail: String
    let accessibilityText: String
    let isSelected: Bool
    let isEnabled: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: isSelected)
                Text(title)
                    .lineLimit(1)
                    .fontWeight(isSelected ? .medium : .regular)
                Spacer(minLength: 4)
                Text(detail)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9)
            .frame(height: 31)
            .frame(maxWidth: .infinity)
            .background(backgroundColor,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(KeFanAnimatedRowStyle(isHovered: isHovered, reduceMotion: reduceMotion))
        .focusEffectDisabled()
        .disabled(!isEnabled)
        .onHover { isHovered = isEnabled && $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: isHovered)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isSelected)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
    }

    private var backgroundColor: Color {
        if isSelected { return Color.accentColor.opacity(isHovered ? 0.22 : 0.13) }
        return isHovered ? Color.primary.opacity(0.09) : .clear
    }
}

private struct KeFanAnimatedRowStyle: ButtonStyle {
    let isHovered: Bool
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1 : configuration.isPressed ? 0.975 : isHovered ? 1.012 : 1)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.78),
                       value: configuration.isPressed)
    }
}

@MainActor
final class KeFanPresetWindow: ObservableObject {
    private var window: NSWindow?

    func present(state: KeFanState) {
        if window == nil {
            let controller = NSHostingController(rootView: KeFanSettingsView(state: state))
            controller.sizingOptions = []
            let window = NSWindow(contentViewController: controller)
            window.title = "KeFan · 档位设置"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.contentMinSize = NSSize(width: 700, height: 380)
            window.setContentSize(NSSize(width: 700, height: 380))
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

private struct KeFanSettingsView: View {
    @ObservedObject var state: KeFanState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedID: UUID?
    @State private var name = ""
    @State private var left = ""
    @State private var right = ""
    @State private var originalName = ""
    @State private var originalLeft = ""
    @State private var originalRight = ""
    @State private var confirmingDelete = false
    @State private var confirmingDiscard = false
    @State private var pendingNavigation: NavigationDestination?
    @State private var didInitialize = false
    @State private var newHovered = false
    @State private var deleteHovered = false
    @FocusState private var nameFieldFocused: Bool

    private enum NavigationDestination {
        case new
        case preset(UUID)
    }

    private var fans: [FanReading] { state.fans.sorted { $0.id < $1.id } }
    private var isDirty: Bool {
        name != originalName || left != originalLeft || right != originalRight
    }
    private var valid: Bool {
        guard fans.count == 2, let l = Int(left), let r = Int(right) else { return false }
        return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && KeFanState.inRange(l, fans[0]) && KeFanState.inRange(r, fans[1])
    }
    private var validationMessage: String? {
        guard fans.count == 2 else { return nil }
        if Int(left).map({ !KeFanState.inRange($0, fans[0]) }) ?? true {
            return "左风扇请输入 \(fans[0].minimumRPM.formatted())–\(fans[0].maximumRPM.formatted()) RPM"
        }
        if Int(right).map({ !KeFanState.inRange($0, fans[1]) }) ?? true {
            return "右风扇请输入 \(fans[1].minimumRPM.formatted())–\(fans[1].maximumRPM.formatted()) RPM"
        }
        return nil
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            editor
        }
        .frame(minWidth: 700, minHeight: 380)
        .task { await state.watchReadings() }
        .onAppear {
            guard !didInitialize else { return }
            didInitialize = true
            if case .preset(let id) = state.activeMode,
               let preset = state.presets.first(where: { $0.id == id }) {
                select(preset)
            } else if let preset = state.presets.first {
                select(preset)
            } else {
                newPreset()
                nameFieldFocused = true
            }
        }
        .onChange(of: state.fans.count) {
            if didInitialize, selectedID == nil, fans.count == 2,
               left.isEmpty, right.isEmpty {
                left = String(KeFanState.suggestedRPM(fans[0]))
                right = String(KeFanState.suggestedRPM(fans[1]))
                originalLeft = left
                originalRight = right
            }
        }
        .alert("放弃未保存的修改？", isPresented: $confirmingDiscard) {
            Button("放弃并切换", role: .destructive) {
                if let pendingNavigation { navigate(to: pendingNavigation) }
                pendingNavigation = nil
            }
            Button("继续编辑", role: .cancel) { pendingNavigation = nil }
        } message: {
            Text("当前档位的名称或转速有未保存的修改。")
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            HStack {
                Text("我的档位").font(.headline)
                Spacer()
                Button { requestNavigation(to: .new) } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 40, height: 36)
                        .background(newHovered ? Color.accentColor.opacity(0.14)
                                    : Color.primary.opacity(0.07),
                                    in: RoundedRectangle(cornerRadius: 8))
                        .contentShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(KeFanAnimatedRowStyle(isHovered: newHovered,
                                                   reduceMotion: reduceMotion))
                .focusEffectDisabled()
                .onHover { newHovered = $0 }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: newHovered)
                .help("新建档位")
                .accessibilityLabel("新建档位")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 4) {
                        if state.presets.isEmpty {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("还没有自定义档位").font(.subheadline)
                                Text("点击上方“新建”开始设置。")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                        }
                        ForEach(state.presets) { preset in
                            KeFanSettingsPresetRow(
                                preset: preset,
                                isSelected: selectedID == preset.id,
                                isActive: state.activeMode == .preset(preset.id),
                                action: { requestNavigation(to: .preset(preset.id)) },
                                onMove: { sourceID, placeAfter in
                                    withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.84)) {
                                        state.movePreset(sourceID, to: preset.id, placeAfter: placeAfter)
                                    }
                                }
                            )
                            .id(preset.id)
                        }
                    }
                    .padding(10)
                }
                .onChange(of: selectedID) {
                    if let selectedID {
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo(selectedID, anchor: .center)
                        }
                    }
                }
            }
            Divider()
            Text(state.presets.count > 1
                 ? "\(state.presets.count) 个档位 · 拖动把手排序"
                 : "\(state.presets.count) 个自定义档位")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
        }
        .frame(width: 220)
        .frame(maxHeight: .infinity)
        .background(.regularMaterial)
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(selectedID == nil ? "新建档位" : "编辑档位")
                .font(.title3.weight(.semibold))
            Text("分别设置左右风扇，保存后再从菜单栏启用。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
                .padding(.bottom, 20)

            Text("档位名称")
                .font(.subheadline.weight(.medium))
                .padding(.bottom, 6)
            TextField("例如：安静、工作", text: $name)
                .textFieldStyle(.roundedBorder)
                .controlSize(.large)
                .focused($nameFieldFocused)
                .accessibilityLabel("档位名称")
                .padding(.bottom, 20)

            if fans.count == 2 {
                FanRPMField(title: "左风扇", fan: fans[0], text: $left)
                    .padding(.bottom, 16)
                FanRPMField(title: "右风扇", fan: fans[1], text: $right)
            } else {
                ProgressView("正在读取风扇范围…")
            }
            if let validationMessage {
                Text(validationMessage)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(.top, 8)
            }

            Spacer(minLength: 12)
            Divider()
            HStack(spacing: 12) {
                if selectedID != nil {
                    Button(role: .destructive) { confirmingDelete = true } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 15))
                            .foregroundStyle(.red)
                            .frame(width: 40, height: 36)
                            .background(deleteHovered ? Color.red.opacity(0.1)
                                        : Color.primary.opacity(0.06),
                                        in: RoundedRectangle(cornerRadius: 8))
                            .contentShape(RoundedRectangle(cornerRadius: 8))
                    }
                        .buttonStyle(KeFanAnimatedRowStyle(isHovered: deleteHovered,
                                                           reduceMotion: reduceMotion))
                        .focusEffectDisabled()
                        .onHover { deleteHovered = $0 }
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.16),
                                   value: deleteHovered)
                        .help("删除档位")
                        .accessibilityLabel("删除档位")
                        .alert("删除这个档位？", isPresented: $confirmingDelete) {
                            Button("删除", role: .destructive) { deleteSelected() }
                            Button("取消", role: .cancel) { }
                        } message: {
                            Text("删除后无法恢复，当前风扇转速不会立即改变。")
                        }
                }
                Spacer()
                if isDirty {
                    Text("未保存")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button { save() } label: {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .medium))
                        .frame(width: 40, height: 36)
                }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!valid || (selectedID != nil && !isDirty))
                    .help(selectedID == nil ? "保存档位" : "保存修改")
                    .accessibilityLabel(selectedID == nil ? "保存档位" : "保存修改")
            }
            .padding(.top, 14)
        }
        .padding(22)
        .frame(minWidth: 479, maxWidth: .infinity, maxHeight: .infinity,
               alignment: .topLeading)
    }

    private func requestNavigation(to destination: NavigationDestination) {
        if case .preset(let id) = destination, selectedID == id { return }
        if isDirty {
            pendingNavigation = destination
            confirmingDiscard = true
        } else {
            navigate(to: destination)
        }
    }

    private func navigate(to destination: NavigationDestination) {
        switch destination {
        case .new:
            newPreset()
            nameFieldFocused = true
        case .preset(let id):
            if let preset = state.presets.first(where: { $0.id == id }) {
                select(preset)
                nameFieldFocused = false
            }
        }
    }

    private func rememberBaseline() {
        originalName = name
        originalLeft = left
        originalRight = right
    }

    private func newPreset() {
        selectedID = nil
        name = ""
        if fans.count == 2 {
            left = String(KeFanState.suggestedRPM(fans[0]))
            right = String(KeFanState.suggestedRPM(fans[1]))
        } else {
            left = ""
            right = ""
        }
        rememberBaseline()
    }

    private func select(_ preset: KeFanPreset) {
        selectedID = preset.id
        name = preset.name
        left = String(preset.leftRPM)
        right = String(preset.rightRPM)
        rememberBaseline()
    }

    private func save() {
        guard valid, let l = Int(left), let r = Int(right) else { return }
        let preset = KeFanPreset(id: selectedID ?? UUID(),
                                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                leftRPM: l, rightRPM: r)
        state.save(preset)
        selectedID = preset.id
        name = preset.name
        rememberBaseline()
    }

    private func deleteSelected() {
        guard let selectedID,
              let preset = state.presets.first(where: { $0.id == selectedID }) else { return }
        state.delete(preset)
        if let next = state.presets.first { select(next) }
        else { newPreset() }
    }
}

private struct KeFanSettingsPresetRow: View {
    let preset: KeFanPreset
    let isSelected: Bool
    let isActive: Bool
    let action: () -> Void
    let onMove: (UUID, Bool) -> Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false
    @State private var isDropTarget = false

    var body: some View {
        HStack(spacing: 0) {
            Button(action: action) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(preset.name)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if isActive {
                            Text("使用中")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    Text("左 \(preset.leftRPM.formatted()) · 右 \(preset.rightRPM.formatted()) RPM")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(KeFanAnimatedRowStyle(isHovered: isHovered, reduceMotion: reduceMotion))
            .focusEffectDisabled()
            .accessibilityLabel("编辑档位 \(preset.name)，左风扇 \(preset.leftRPM) RPM，右风扇 \(preset.rightRPM) RPM")

            Image(systemName: "line.3.horizontal")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isHovered ? Color.primary : Color.secondary)
                .frame(width: 30, height: 44)
                .contentShape(Rectangle())
                .draggable(preset.id.uuidString)
                .help("拖动调整“\(preset.name)”的顺序")
                .accessibilityLabel("拖动排序 \(preset.name)")
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .background(isSelected ? Color.accentColor.opacity(0.16)
                    : isHovered ? Color.primary.opacity(0.08) : .clear,
                    in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9)
            .strokeBorder(isDropTarget ? Color.accentColor : .clear, lineWidth: 2))
        .contentShape(RoundedRectangle(cornerRadius: 9))
        .dropDestination(for: String.self) { items, location in
            guard let sourceID = items.compactMap(UUID.init(uuidString:)).first else { return false }
            return sourceID == preset.id || onMove(sourceID, location.y >= 26)
        } isTargeted: { isDropTarget = $0 }
        .onHover { isHovered = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: isHovered)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isSelected)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: isDropTarget)
    }
}

private struct FanRPMField: View {
    let title: String
    let fan: FanReading
    @Binding var text: String

    private var currentRPM: Int {
        min(max(Int(text) ?? fan.targetRPM, fan.minimumRPM), fan.maximumRPM)
    }
    private var sliderValue: Binding<Double> {
        Binding(get: { Double(currentRPM) },
                set: { text = String(Int($0)) })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.subheadline.weight(.medium))
                Spacer()
                Text("\(fan.minimumRPM.formatted())–\(fan.maximumRPM.formatted()) RPM")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                Slider(value: sliderValue,
                       in: Double(fan.minimumRPM)...Double(fan.maximumRPM))
                    .accessibilityLabel("\(title)转速")
                    .controlSize(.large)
                TextField("RPM", text: $text)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)
                    .font(.body.monospacedDigit())
                    .frame(width: 90)
                    .accessibilityLabel("\(title)目标转速")
                HStack(spacing: 4) {
                    Button { adjust(by: -100) } label: {
                        Image(systemName: "minus").frame(width: 24, height: 28)
                    }
                    .help("减少 100 RPM")
                    .accessibilityLabel("\(title)减少 100 RPM")
                    .disabled(currentRPM <= fan.minimumRPM)
                    Button { adjust(by: 100) } label: {
                        Image(systemName: "plus").frame(width: 24, height: 28)
                    }
                    .help("增加 100 RPM")
                    .accessibilityLabel("\(title)增加 100 RPM")
                    .disabled(currentRPM >= fan.maximumRPM)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        }
    }

    private func adjust(by amount: Int) {
        text = String(min(max(currentRPM + amount, fan.minimumRPM), fan.maximumRPM))
    }
}
