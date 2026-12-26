import SwiftUI

/// The watch's display and sound settings, as the watch last sent them. A missing value is one
/// Galaxios may not change on this watch.
struct WatchDisplay: Equatable {
    var values: [String: Any] = [:]

    init(_ values: [String: Any] = [:]) { self.values = values }

    var isEmpty: Bool { values.isEmpty }
    func bool(_ key: String) -> Bool? { values[key] as? Bool }
    func int(_ key: String) -> Int? { (values[key] as? NSNumber)?.intValue }
    func string(_ key: String) -> String? { values[key] as? String }

    static func == (a: WatchDisplay, b: WatchDisplay) -> Bool {
        NSDictionary(dictionary: a.values).isEqual(to: b.values)
    }
}

/// Display and Sound on the watch, as Galaxy Wearable has them.
struct WatchDisplayView: View {
    @EnvironmentObject private var companion: Companion
    @EnvironmentObject private var link: WatchLink
    @State private var brightness: Double?

    private var display: WatchDisplay { companion.watchDisplay }
    private static let timeouts = [15, 30, 60, 120, 300, 600]

    var body: some View {
        List {
            if display.int("bright") != nil {
                Section {
                    if let auto = display.bool("auto") {
                        Toggle("自动亮度", isOn: bool("auto", auto))
                    }
                    if let level = display.int("bright") {
                        HStack {
                            Image(systemName: "sun.min").foregroundStyle(.secondary)
                            Slider(value: Binding(get: { brightness ?? Double(level) }, set: { brightness = $0 }),
                                   in: 1...255) { editing in
                                if !editing, let brightness {
                                    companion.setWatch("bright", Int(brightness))
                                    self.brightness = nil
                                }
                            }
                            Image(systemName: "sun.max").foregroundStyle(.secondary)
                        }
                        .accessibilityLabel("亮度")
                    }
                } header: {
                    Text("亮度")
                } footer: {
                    if display.bool("auto") == true { Text("拖动滑块会关闭自动亮度。") }
                }
            }

            Section {
                if let aod = display.bool("aod") {
                    Toggle("息屏显示", isOn: bool("aod", aod))
                }
                if let raise = display.bool("raise") {
                    Toggle("抬腕唤醒", isOn: bool("raise", raise))
                }
                if let tap = display.bool("tap") {
                    Toggle("轻触屏幕唤醒", isOn: bool("tap", tap))
                }
                if let timeout = display.int("timeout") {
                    Picker("屏幕超时", selection: Binding(
                        get: { Self.timeouts.contains(timeout) ? timeout : Self.timeouts.min { abs($0 - timeout) < abs($1 - timeout) }! },
                        set: { companion.setWatch("timeout", $0) }
                    )) {
                        ForEach(Self.timeouts, id: \.self) { Text(Self.label($0)).tag($0) }
                    }
                }
                if let touch = display.bool("touch") {
                    Toggle("触控灵敏度", isOn: bool("touch", touch))
                }
                if let noIcon = display.bool("noIcon") {
                    Toggle("隐藏「无手机」图标", isOn: bool("noIcon", noIcon))
                }
            } header: {
                Text("屏幕")
            } footer: {
                if display.bool("aod") == nil, display.int("bright") != nil || display.string("ring") != nil {
                    Text("如需在此修改息屏显示与唤醒设置，请在开启手表无线调试后再运行一次 install-watch.ps1。")
                } else {
                    Text("触控灵敏度可让戴手套时也能操作。\u{201C}No Phone\u{201D} 图标来自三星系统：即使已连接 iPhone，只要手表未连接安卓手机就会显示。")
                }
            }

            if let ring = display.string("ring") {
                Section("声音") {
                    Picker("声音模式", selection: Binding(get: { ring }, set: { companion.setWatch("ring", $0) })) {
                        Text("声音").tag("sound")
                        Text("振动").tag("vibrate")
                        Text("静音").tag("mute")
                    }
                    .pickerStyle(.segmented)
                }
            }

            if display.isEmpty {
                ContentUnavailableView(
                    "手表未连接", systemImage: "applewatch.slash",
                    description: Text("连接手表后，设置会显示在这里。")
                )
            }
        }
        .disabled(!link.canTalk)
        .navigationTitle("显示与声音")
    }

    private func bool(_ key: String, _ value: Bool) -> Binding<Bool> {
        Binding(get: { value }, set: { companion.setWatch(key, $0) })
    }

    private static func label(_ seconds: Int) -> String {
        seconds < 60 ? "\(seconds) 秒" : seconds == 60 ? "1 分钟" : "\(seconds / 60) 分钟"
    }
}
