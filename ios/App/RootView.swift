import SwiftUI

struct RootView: View {
    @EnvironmentObject private var companion: Companion
    @EnvironmentObject private var link: WatchLink
    @AppStorage(WelcomeView.seenKey) private var welcomeSeen = false
    @State private var showsWelcome = false

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("概览", systemImage: "heart.text.square.fill") }
            WorkoutsView()
                .tabItem { Label("运动记录", systemImage: "figure.run") }
            ControlsView()
                .tabItem { Label("手表", systemImage: "applewatch") }
        }
        .fullScreenCover(isPresented: $companion.showsCamera) {
            RemoteCameraView(camera: companion.camera) { companion.showsCamera = false }
        }
        .overlay(alignment: .top) { FindingBanner(finder: companion.finder) }
        .sheet(isPresented: $showsWelcome, onDismiss: { welcomeSeen = true }) {
            WelcomeView { showsWelcome = false }
        }
        .onAppear { showsWelcome = WelcomeView.isDue(seen: welcomeSeen, hasWatch: link.watch != nil) }
        .onChange(of: link.watch != nil, initial: true) { _, hasWatch in
            // Set up, so the note isn't needed again, not even if the watch is forgotten later
            if hasWatch { welcomeSeen = true }
        }
    }
}

/// On top of everything while the iPhone rings for the watch.
private struct FindingBanner: View {
    @ObservedObject var finder: PhoneFinder

    var body: some View {
        if finder.isRinging {
            HStack(spacing: 12) {
                Image(systemName: "iphone.radiowaves.left.and.right").font(.title2)
                Text("找到你的 iPhone 了吗？").font(.headline)
                Spacer()
                Button("停止") { finder.stop() }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
            }
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal)
            .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
        }
    }
}

/// What the iPhone does for the watch, and the other way round.
struct ControlsView: View {
    @EnvironmentObject private var companion: Companion
    @EnvironmentObject private var link: WatchLink
    @State private var alertsAllowed = true

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        companion.findWatch(!companion.isWatchRinging)
                    } label: {
                        IconLabel(
                            companion.isWatchRinging ? "停止响铃" : "查找手表",
                            symbol: "applewatch.radiowaves.left.and.right", color: .green
                        )
                    }
                    Toggle(isOn: doNotDisturb) {
                        IconLabel("手表勿扰模式", symbol: "moon.fill", color: .indigo)
                    }
                    .disabled(!companion.canSetDoNotDisturb)
                    Button { companion.showsCamera = true } label: {
                        IconLabel("手表相机", symbol: "camera.fill", color: .gray)
                    }
                    // Only with Galaxios Health on the watch, which isn't in the public release
                    if companion.hasHealthApp || !companion.readings.history.isEmpty {
                        NavigationLink { MeasureView(readings: companion.readings) } label: {
                            IconLabel("在手表上测量", symbol: "heart.text.square.fill", color: .pink)
                        }
                    }
                    NavigationLink { WatchDisplayView() } label: {
                        IconLabel("显示与声音", symbol: "sun.max.fill", color: .blue)
                    }
                    NavigationLink { WatchAlarmsView() } label: {
                        IconLabel("手表闹钟", symbol: "alarm.fill", color: .orange)
                    }
                    NavigationLink { WatchAppsView(apps: companion.watchApps) } label: {
                        IconLabel("手表应用", symbol: "square.grid.2x2.fill", color: .gray)
                    }
                    NavigationLink { MusicToWatchView(music: companion.music) } label: {
                        IconLabel("传音乐到手表", symbol: "music.note", color: .red)
                    }
                } footer: { Text(controlsNote) }
                .disabled(!link.canTalk)

                Section {
                    NavigationLink { WatchPlaceView(place: link.place) } label: {
                        LabeledContent {
                            if link.place.isLeftBehind { Text("遗落提醒").foregroundStyle(.orange) }
                        } label: {
                            IconLabel("上次遗落位置", symbol: "mappin.and.ellipse", color: .orange)
                        }
                    }
                }

                Section {
                    WeatherRow(weather: companion.weather)
                    AgendaRow(agenda: companion.agenda)
                } header: {
                    Text("在手表上显示")
                } footer: {
                    Text("天气功能会将大致位置发送给 Open-Meteo.com；日历与提醒事项仅发送到手表。")
                }

                Section {
                    NavigationLink { ShortcutsEditor(shortcuts: companion.shortcuts) } label: {
                        IconLabel("手表快捷指令", symbol: "bolt.fill", color: .purple)
                    }
                } footer: {
                    Text("从手表运行快捷指令。")
                }

                FaithSection(faith: companion.faith)

                Section {
                    Stepper(value: $companion.stepGoal, in: 1000...50_000, step: 500) {
                        LabeledContent("每日步数", value: companion.stepGoal.formatted())
                    }
                } header: {
                    Text("目标")
                }

                Section {
                    Toggle(isOn: $companion.batteryAlerts) {
                        IconLabel("手表电量", symbol: "battery.25percent", color: .green)
                    }
                    Toggle(isOn: $companion.goalAlerts) {
                        IconLabel("步数目标", symbol: "figure.walk", color: .pink)
                    }
                    if !alertsAllowed {
                        Button("允许通知") {
                            Task {
                                if await !Alerts.ask(), let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                                    await UIApplication.shared.open(url)
                                }
                                alertsAllowed = await Alerts.areAllowed()
                            }
                        }
                    }
                } header: {
                    Text("提醒")
                } footer: {
                    Text(alertsAllowed
                        ? "手表电量过低或充满，以及达成目标时提醒。"
                        : "Galaxios 的通知已关闭，「查找 iPhone」和相机也需要通知权限。")
                }

                Section {
                    Stepper(value: $companion.maxHeartRate, in: 140...220) {
                        LabeledContent("最大心率", value: "\(companion.maxHeartRate) 次/分")
                    }
                } header: {
                    Text("心率区间")
                } footer: {
                    Text("常见估算值为 220 减去年龄。")
                }

                Section {
                    NavigationLink { WatchDetailsView() } label: {
                        IconLabel("关于 \(link.watch?.name ?? "手表")", symbol: "info", color: .blue)
                    }
                    ExportRow()
                } footer: {
                    Text("导出 GPX 运动文件，以及近 30 天健康数据表格。")
                }
            }
            .navigationTitle("手表")
            .task { alertsAllowed = await Alerts.areAllowed() }
        }
    }

    private var doNotDisturb: Binding<Bool> {
        Binding(get: { companion.watchDoNotDisturb ?? false }, set: { companion.setDoNotDisturb($0) })
    }

    private var controlsNote: String {
        if link.link != .connected { return "手表当前未连接。" }
        if !link.canTalk { return "请更新手表上的 Galaxios 以使用这些功能。" }
        if !companion.canSetDoNotDisturb {
            return "如需勿扰模式，请重新运行 install-watch.ps1，或在手表的「勿扰模式访问权限」中允许 Galaxios。"
        }
        return "如需用 iPhone 让手表静音，请在「设置」的专注模式中添加 Galaxy Watch 过滤条件。"
    }
}

/// A row with a symbol on a colored square, as in Settings.
struct IconLabel: View {
    let title: String, symbol: String, color: Color

    init(_ title: String, symbol: String, color: Color) {
        (self.title, self.symbol, self.color) = (title, symbol, color)
    }

    var body: some View {
        Label {
            Text(title).foregroundStyle(Color.primary)
        } icon: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
    }
}

private struct WeatherRow: View {
    @EnvironmentObject private var companion: Companion
    @ObservedObject var weather: WeatherService

    var body: some View {
        Toggle(isOn: Binding(get: { weather.isOn }, set: { companion.setWeather($0) })) {
            IconLabel("天气", symbol: "cloud.sun.fill", color: .blue)
            if let note { Text(note).font(.footnote).foregroundStyle(.secondary) }
        }
    }

    private var note: String? {
        switch weather.problem {
        case .notAllowed: "请在「设置」中允许 Galaxios 使用定位。"
        case .noLocation: "尚无法获取你的位置。"
        case .noConnection: "无法加载天气预报。"
        case nil: nil
        }
    }
}

private struct AgendaRow: View {
    @EnvironmentObject private var companion: Companion
    @ObservedObject var agenda: AgendaService

    var body: some View {
        Toggle(isOn: Binding(get: { agenda.isOn }, set: { on in Task { await companion.setAgenda(on) } })) {
            IconLabel("日历与提醒事项", symbol: "calendar", color: .red)
            if agenda.isDenied {
                Text("请在「设置」中允许 Galaxios 访问日历。").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

/// Off unless someone turns it on: not everyone wants it.
private struct FaithSection: View {
    @ObservedObject var faith: FaithService

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { faith.settings.verseOn }, set: { faith.setVerse($0) })) {
                IconLabel("每日经文", symbol: "book.closed.fill", color: .teal)
            }
            Toggle(isOn: Binding(get: { faith.settings.prayersOn }, set: { faith.setPrayers($0) })) {
                IconLabel("礼拜时间", symbol: "moon.stars.fill", color: .indigo)
                if faith.locationDenied {
                    Text("请在「设置」中允许 Galaxios 使用定位。").font(.footnote).foregroundStyle(.secondary)
                }
            }
            if faith.settings.prayersOn {
                Picker("计算方式", selection: Binding(get: { faith.settings.method }, set: { faith.setMethod($0) })) {
                    ForEach(PrayerMethod.allCases) { Text($0.name).tag($0) }
                }
                Toggle("晡礼较晚（哈乃斐派）", isOn: Binding(get: { faith.settings.laterAsr }, set: { faith.setLaterAsr($0) }))
                if let day = PrayerDay(on: .now, settings: faith.settings) {
                    ForEach(day.times, id: \.self) { time in
                        LabeledContent(time.name.title, value: time.date.formatted(date: .omitted, time: .shortened))
                    }
                } else {
                    Text("正在定位…").foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("伊斯兰")
        } footer: {
            Text(footer)
        }
    }

    private var footer: String {
        var text = "默认关闭，可手动开启。阿拉伯语与英语经文会显示在手表和经文小组件上，来自 AlQuran Cloud。"
        text += "礼拜时间在本机 iPhone 计算，用于礼拜时间小组件"
        if !faith.settings.place.isEmpty { text += ", in \(faith.settings.place)" }
        return text + "."
    }
}

/// Which shortcuts the watch shows. iOS has no list of them for apps, so they're typed by name.
private struct ShortcutsEditor: View {
    @ObservedObject var shortcuts: ShortcutRunner
    @State private var name = ""

    var body: some View {
        List {
            Section {
                ForEach(shortcuts.names, id: \.self) { name in
                    Label(name, systemImage: "bolt.fill")
                }
                .onDelete { shortcuts.names.remove(atOffsets: $0) }
                .onMove { shortcuts.names.move(fromOffsets: $0, toOffset: $1) }
                HStack {
                    TextField("快捷指令名称", text: $name)
                        .submitLabel(.done)
                        .onSubmit(add)
                    Button("添加", action: add).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } footer: {
                Text("名称须与「快捷指令」App 中完全一致。Galaxios 打开时可直接运行；否则 iPhone 会显示通知，点按通知即可运行。")
            }
        }
        .navigationTitle("手表快捷指令")
        .toolbar { EditButton() }
    }

    private func add() {
        shortcuts.add(name)
        name = ""
    }
}
