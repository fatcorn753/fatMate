import SwiftUI
import ServiceManagement

final class MateSettingsModel: ObservableObject {
    @Published var mode: BehaviorMode = .autonomous
    @Published var enableVines = true
    @Published var enableStairs = true
    @Published var enableTrampoline = true
    @Published var enableBall = true
    @Published var enableBubble = true

    @Published var enableAppSync = true
    @Published var enableWindowPerch = true
    @Published var enableMusicSync = true
    @Published var enableTypingSync = true
    @Published var enableClaudeSync = true

    @Published var characterSize: Double = 104
    @Published var accent: String = "koke"
    @Published var launchAtLogin: Bool = false

    // ライブステータス表示用
    @Published var isAccessibilityGranted: Bool = false
    @Published var isMusicPlaying: Bool = false
    @Published var claudeSessionCount: Int = 0
    @Published var claudeSubagentCount: Int = 0

    // コールバック
    var onModeChange: ((BehaviorMode) -> Void)?
    var onToysChange: (() -> Void)?
    var onSyncChange: (() -> Void)?
    var onTypingToggle: ((Bool) -> Void)?
    var onOpenAccessibility: (() -> Void)?
    var onAppearanceChange: (() -> Void)?
    var onLaunchAtLoginToggle: ((Bool) -> Void)?
    var onResetPosition: (() -> Void)?
    var onQuit: (() -> Void)?
}

struct MenuPopoverView: View {
    @ObservedObject var model: MateSettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // ヘッダー
            HStack {
                Image(systemName: "leaf.fill")
                    .foregroundColor(.green)
                Text("fatMate")
                    .font(.headline)
                Spacer()
                Button("中央へ") {
                    model.onResetPosition?()
                }
                .controlSize(.small)
            }

            Divider()

            // うごきモード
            sectionTitle("うごきモード")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 5) {
                ForEach(BehaviorMode.allCases, id: \.self) { m in
                    Button {
                        model.mode = m
                        model.onModeChange?(m)
                    } label: {
                        Text(m.label)
                            .font(.system(size: 11.5, weight: model.mode == m ? .semibold : .regular))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(model.mode == m ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.06))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(model.mode == m ? Color.accentColor : Color.clear, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider()

            // あそび道具（2 列グリッドでコンパクト＆連続 ON/OFF 可能）
            sectionTitle("あそび道具（わんぱくモード）")
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 5) {
                toyToggle("ツタ・ターザン", isOn: $model.enableVines)
                toyToggle("シャボン玉", isOn: $model.enableBubble)
                toyToggle("ミニ階段", isOn: $model.enableStairs)
                toyToggle("トランポリン", isOn: $model.enableTrampoline)
                toyToggle("ボール遊び", isOn: $model.enableBall)
            }

            Divider()

            // 連動機能
            sectionTitle("連動機能")
            VStack(alignment: .leading, spacing: 5) {
                syncToggle("アクティブアプリ連動", isOn: $model.enableAppSync)
                syncToggle("ウィンドウの上に乗る", isOn: $model.enableWindowPerch)
                syncToggle(model.isMusicPlaying ? "音楽再生連動（♪ 再生中）" : "音楽再生連動", isOn: $model.enableMusicSync)

                HStack {
                    Toggle(isOn: Binding(
                        get: { model.enableTypingSync && model.isAccessibilityGranted },
                        set: { newVal in
                            model.enableTypingSync = newVal
                            model.onTypingToggle?(newVal)
                        }
                    )) {
                        Text(model.isAccessibilityGranted ? "タイピング連動" : "タイピング連動（要権限）")
                            .font(.system(size: 12))
                    }
                    .toggleStyle(.checkbox)
                    Spacer()
                    if !model.isAccessibilityGranted {
                        Button("許可…") {
                            model.onOpenAccessibility?()
                        }
                        .controlSize(.mini)
                    }
                }

                syncToggle(claudeLabel, isOn: $model.enableClaudeSync)
            }

            Divider()

            // 見た目
            HStack {
                Text("サイズ")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                Spacer()
                Picker("", selection: Binding(
                    get: { model.characterSize },
                    set: { val in
                        model.characterSize = val
                        model.onAppearanceChange?()
                    }
                )) {
                    Text("小").tag(84.0)
                    Text("中").tag(104.0)
                    Text("大").tag(136.0)
                }
                .pickerStyle(.segmented)
                .frame(width: 146)
            }

            HStack {
                Text("カラー")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                Spacer()
                Picker("", selection: Binding(
                    get: { model.accent },
                    set: { val in
                        model.accent = val
                        model.onAppearanceChange?()
                    }
                )) {
                    Text("苔").tag("koke")
                    Text("琥珀").tag("kohaku")
                }
                .pickerStyle(.segmented)
                .frame(width: 146)
            }

            Divider()

            // フッター
            HStack {
                Toggle(isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { val in
                        model.launchAtLogin = val
                        model.onLaunchAtLoginToggle?(val)
                    }
                )) {
                    Text("ログイン時に起動")
                        .font(.system(size: 12))
                }
                .toggleStyle(.checkbox)

                Spacer()

                Button("終了") {
                    model.onQuit?()
                }
                .controlSize(.small)
            }
        }
        .padding(14)
        .frame(width: 296)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var claudeLabel: String {
        if model.claudeSessionCount > 0 {
            let sub = model.claudeSubagentCount > 0 ? "・子\(model.claudeSubagentCount)体" : ""
            return "Claude Code 連動（\(model.claudeSessionCount)件\(sub)）"
        }
        return "Claude Code 連動"
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(.secondary)
    }

    private func toyToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: Binding(
            get: { isOn.wrappedValue },
            set: { val in
                isOn.wrappedValue = val
                model.onToysChange?()
            }
        )) {
            Text(title).font(.system(size: 12))
        }
        .toggleStyle(.checkbox)
    }

    private func syncToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: Binding(
            get: { isOn.wrappedValue },
            set: { val in
                isOn.wrappedValue = val
                model.onSyncChange?()
            }
        )) {
            Text(title).font(.system(size: 12))
        }
        .toggleStyle(.checkbox)
    }
}
