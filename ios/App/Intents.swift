import AppIntents

struct SetWatchDoNotDisturbIntent: AppIntent {
    static let title: LocalizedStringResource = "设置手表勿扰模式"
    static let description = IntentDescription("开启或关闭 Galaxy Watch 的勿扰模式。")
    static var parameterSummary: some ParameterSummary { Summary("将手表勿扰模式设为\(\.$isOn)") }

    @Parameter(title: "开", default: true) var isOn: Bool

    @MainActor
    func perform() async throws -> some IntentResult {
        WatchActions.setDoNotDisturb?(isOn)
        return .result()
    }
}

/// Settings > Focus > a Focus > Add Filter: the watch goes quiet with the iPhone.
struct WatchFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Galaxy Watch"
    static let description = IntentDescription("在此专注模式期间开启手表勿扰模式。")

    /// Off by default: iOS runs the filter with the defaults when the Focus ends.
    @Parameter(title: "手表勿扰模式", default: false) var isQuiet: Bool

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "手表勿扰模式", subtitle: isQuiet ? "开" : "关")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        WatchActions.setDoNotDisturb?(isQuiet)
        return .result()
    }
}

struct WatchBatteryIntent: AppIntent {
    static let title: LocalizedStringResource = "获取手表电量"
    static let description = IntentDescription("查询 Galaxy Watch 剩余电量百分比。")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        guard let battery = WatchLink.shared.watch?.battery else { throw WatchNotNear() }
        return .result(value: battery, dialog: "手表剩余电量 \(battery)%。")
    }
}

struct StepsIntent: AppIntent {
    static let title: LocalizedStringResource = "获取今日步数"
    static let description = IntentDescription("查询 Galaxy Watch 今日记录的步数。")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let steps = Int(WatchLink.shared.archive.today(.steps) ?? 0)
        return .result(value: steps, dialog: "今日已走 \(steps) 步。")
    }
}

enum WatchMeasurement: String, AppEnum {
    case heart, oxygen, skin, hrv, body, ecg

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "测量"
    static let caseDisplayRepresentations: [WatchMeasurement: DisplayRepresentation] = [
        .heart: "心率", .oxygen: "血氧", .skin: "皮肤温度",
        .hrv: "压力与 HRV", .body: "体成分", .ecg: "心电图"
    ]
}

struct MeasureOnWatchIntent: AppIntent {
    static let title: LocalizedStringResource = "在手表上测量"
    static let description = IntentDescription("通过 Galaxios Health 在 Galaxy Watch 上开始测量，结果会同步到 Galaxios 与「健康」。")
    static var parameterSummary: some ParameterSummary { Summary("在手表上测量\(\.$kind)") }

    @Parameter(title: "测量", default: .heart) var kind: WatchMeasurement

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard WatchActions.measure?(kind.rawValue, 0) == true else { throw WatchNotNear() }
        return .result(dialog: "请查看手表。")
    }
}

struct BreatheOnWatchIntent: AppIntent {
    static let title: LocalizedStringResource = "手表呼吸训练"
    static let description = IntentDescription("在 Galaxy Watch 上开始呼吸训练，并以「正念分钟」保存到「健康」。")
    static var parameterSummary: some ParameterSummary { Summary("在手表上呼吸训练 \(\.$minutes) 分钟") }

    @Parameter(title: "分钟", default: 1, inclusiveRange: (1, 10)) var minutes: Int

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard WatchActions.measure?("breathe", minutes) == true else { throw WatchNotNear() }
        return .result(dialog: "请查看手表。")
    }
}

struct LatestReadingIntent: AppIntent {
    static let title: LocalizedStringResource = "获取最新手表测量值"
    static let description = IntentDescription("查询 Galaxy Watch 最近一次心率、血氧或其他测量值。")
    static var parameterSummary: some ParameterSummary { Summary("最新\(\.$kind)") }

    @Parameter(title: "测量", default: .heart) var kind: WatchMeasurement

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        guard let item = ReadingsSnapshot.load()?.items.first(where: { $0.kind == kind.rawValue }) else {
            return .result(value: "", dialog: "暂无该类测量记录。")
        }
        let when = item.date.formatted(.relative(presentation: .named))
        return .result(value: item.headline, dialog: "\(item.headline), \(when).")
    }
}

struct SetWatchAlarmIntent: AppIntent {
    static let title: LocalizedStringResource = "设置手表闹钟"
    static let description = IntentDescription("在 Galaxy Watch 的闹钟 App 中添加闹钟。")
    static var parameterSummary: some ParameterSummary { Summary("将手表闹钟设为 \(\.$time)") }

    @Parameter(title: "时间") var time: Date
    @Parameter(title: "标签", default: "") var label: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        guard WatchActions.setAlarm?(parts.hour ?? 7, parts.minute ?? 0, label) == true else { throw WatchNotNear() }
        return .result(dialog: "已设置手表闹钟：\(time.formatted(date: .omitted, time: .shortened))。")
    }
}

struct WatchShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: MeasureOnWatchIntent(),
            phrases: ["用 \(.applicationName) 测量我的\(\.$kind)", "用 \(.applicationName) 在手表上测量"],
            shortTitle: "在手表上测量", systemImageName: "heart.text.square"
        )
        AppShortcut(
            intent: BreatheOnWatchIntent(),
            phrases: ["用 \(.applicationName) 进行呼吸训练", "用 \(.applicationName) 在手表上开始呼吸训练"],
            shortTitle: "呼吸训练", systemImageName: "wind"
        )
        AppShortcut(
            intent: LatestReadingIntent(),
            phrases: ["在 \(.applicationName) 中查看最新\(\.$kind)", "在 \(.applicationName) 中查看最新手表测量值"],
            shortTitle: "最新测量值", systemImageName: "waveform.path.ecg"
        )
        AppShortcut(
            intent: FindWatchIntent(),
            phrases: ["用 \(.applicationName) 查找手表", "用 \(.applicationName) 让手表响铃"],
            shortTitle: "查找手表", systemImageName: "applewatch.radiowaves.left.and.right"
        )
        AppShortcut(
            intent: WatchBatteryIntent(),
            phrases: ["在 \(.applicationName) 中查看手表电量", "在 \(.applicationName) 中手表还有多少电"],
            shortTitle: "手表电量", systemImageName: "battery.75percent"
        )
        AppShortcut(
            intent: StepsIntent(),
            phrases: ["在 \(.applicationName) 中查看我的步数", "在 \(.applicationName) 中今天走了多少步"],
            shortTitle: "今日步数", systemImageName: "figure.walk"
        )
    }
}

/// With Get Clipboard before it, this puts the iPhone's clipboard on the watch.
struct SendTextToWatchIntent: AppIntent {
    static let title: LocalizedStringResource = "发送文字到手表"
    static let description = IntentDescription("将文字放到 Galaxy Watch 剪贴板，方便粘贴。")
    static var parameterSummary: some ParameterSummary { Summary("发送「\(\.$text)」到手表") }

    @Parameter(title: "文字") var text: String

    @MainActor
    func perform() async throws -> some IntentResult {
        await Sharing.waitForWatch()
        try Sharing.send(text: text)
        return .result()
    }
}

/// Photos land in the watch's Gallery; other files in its Downloads.
struct SendFileToWatchIntent: AppIntent {
    static let title: LocalizedStringResource = "发送文件到手表"
    static let description = IntentDescription("通过蓝牙将照片或文件发送到 Galaxy Watch，照片会先压缩。")
    static var parameterSummary: some ParameterSummary { Summary("发送 \(\.$file) 到手表") }

    @Parameter(title: "文件") var file: IntentFile

    @MainActor
    func perform() async throws -> some IntentResult {
        await Sharing.waitForWatch()
        try Sharing.send(file: file.data, name: file.filename, type: file.type)
        return .result()
    }
}
