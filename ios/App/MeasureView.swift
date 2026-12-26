import Charts
import QuickLook
import SwiftUI

/// Samsung's sensors on the watch, started from the iPhone, and what they measured.
struct MeasureView: View {
    @EnvironmentObject private var companion: Companion
    @EnvironmentObject private var link: WatchLink
    @ObservedObject var readings: WatchReadings

    var body: some View {
        List {
            if let problem = readings.problem {
                Section { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
            }
            ForEach(WatchReading.Kind.allCases.filter(\.isMeasured)) { kind in
                Section {
                    row(kind)
                } footer: {
                    if readings.asked == kind { Text("在手表上：\(kind.how)") }
                }
            }
            NightSection(readings: readings)
            if readings.latest[.sweat] != nil {
                Section { NavigationLink { ReadingHistoryView(kind: .sweat, readings: readings) } label: { summary(.sweat) } }
            }
            Section {} footer: {
                Text("由手表上的 Galaxios Health 通过三星传感器测量并保存到「健康」；皮肤温度与出汗量在「健康」中无对应项，心电图仅接收 Apple Watch 数据，因此这些以 PDF 形式保存在「文件 › Galaxios › ECG」。压力值由心率变异性推算，仅供健身参考，非医疗用途。")
            }
        }
        .navigationTitle("测量")
    }

    private func row(_ kind: WatchReading.Kind) -> some View {
        HStack(alignment: .firstTextBaseline) {
            NavigationLink { ReadingHistoryView(kind: kind, readings: readings) } label: { summary(kind) }
            if readings.asked == kind {
                ProgressView()
            } else if kind == .breathe {
                Menu("起点") {
                    ForEach([1, 3, 5], id: \.self) { minutes in
                        Button("\(minutes) 分钟") { companion.measure(.breathe, minutes: minutes) }
                    }
                }
                .buttonStyle(.bordered)
                .tint(kind.color)
                .disabled(!link.canTalk)
            } else {
                Button("测量") { companion.measure(kind) }
                    .buttonStyle(.bordered)
                    .tint(kind.color)
                    .disabled(!link.canTalk)
            }
        }
    }

    @ViewBuilder
    private func summary(_ kind: WatchReading.Kind) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(kind.title, systemImage: kind.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(kind.color)
            if let reading = readings.latest[kind] {
                Text(reading.headline).font(.title2.weight(.semibold))
                Text([reading.detail, reading.date.formatted(.relative(presentation: .named))]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("尚未测量").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

/// Overnight HRV and wrist temperature: on or off, and when.
private struct NightSection: View {
    @EnvironmentObject private var companion: Companion
    @EnvironmentObject private var link: WatchLink
    @ObservedObject var readings: WatchReadings

    var body: some View {
        Section {
            if let night = companion.night {
                Toggle(isOn: binding(night, \.on)) {
                    Label("夜间 HRV 与体温", systemImage: WatchReading.Kind.night.symbol)
                }
                if night.on {
                    DatePicker("就寝", selection: time(night, \.start), displayedComponents: .hourAndMinute)
                    DatePicker("起床", selection: time(night, \.end), displayedComponents: .hourAndMinute)
                }
            } else {
                Label(
                    companion.hasHealthApp ? "等待手表…" : "需要手表上安装更新的 Galaxios Health",
                    systemImage: WatchReading.Kind.night.symbol
                )
                .foregroundStyle(.secondary)
            }
            if readings.latest[.night] != nil {
                NavigationLink { ReadingHistoryView(kind: .night, readings: readings) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("昨晚").font(.subheadline.weight(.semibold)).foregroundStyle(WatchReading.Kind.night.color)
                        if let last = readings.latest[.night] {
                            Text(last.headline).font(.title2.weight(.semibold))
                            if let detail = last.detail { Text(detail).font(.footnote).foregroundStyle(.secondary) }
                        }
                    }
                }
            }
        } header: {
            Text("睡眠期间")
        } footer: {
            Text("手表在就寝至起床期间，于静卧时测量心率变异性与腕部温度。HRV 同步到「健康」，温度仅保存在 Galaxios。每晚约耗电十分之一。")
        }
        .disabled(!link.canTalk)
    }

    private func binding(_ night: NightSettings, _ key: WritableKeyPath<NightSettings, Bool>) -> Binding<Bool> {
        Binding(get: { night[keyPath: key] }, set: { value in
            var changed = night
            changed[keyPath: key] = value
            companion.setNight(changed)
        })
    }

    private func time(_ night: NightSettings, _ key: WritableKeyPath<NightSettings, Int>) -> Binding<Date> {
        Binding(
            get: { Calendar.current.startOfDay(for: .now).addingTimeInterval(Double(night[keyPath: key]) * 60) },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                var changed = night
                changed[keyPath: key] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                companion.setNight(changed)
            }
        )
    }
}

/// Every reading of one kind, with a chart.
struct ReadingHistoryView: View {
    let kind: WatchReading.Kind
    @ObservedObject var readings: WatchReadings
    @State private var pdf: URL?

    var body: some View {
        let all = readings.all(kind)
        let charted = all.filter { $0.number != nil }.prefix(60)
        List {
            if charted.count >= 2 {
                Section {
                    Chart(Array(charted)) { reading in
                        LineMark(x: .value("日期", reading.date), y: .value(reading.unit, reading.number ?? 0))
                            .foregroundStyle(kind.color)
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("日期", reading.date), y: .value(reading.unit, reading.number ?? 0))
                            .foregroundStyle(kind.color)
                            .symbolSize(24)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 180)
                    .padding(.vertical, 6)
                } footer: {
                    Text(charted.first?.unit == "ms" ? "心率变异性（SDNN）：数值越高通常代表恢复越好。" : "")
                }
            }
            if kind == .night, let last = all.first, let temps = last.temps, temps.count >= 2 {
                Section("昨晚腕部温度") {
                    Chart(temps.filter { $0.count >= 2 }, id: \.[0]) { row in
                        LineMark(x: .value("时间", Date(timeIntervalSince1970: row[0])), y: .value("°C", row[1]))
                            .foregroundStyle(.orange)
                            .interpolationMethod(.monotone)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 140)
                    .padding(.vertical, 6)
                }
            }
            Section {
                if all.isEmpty { Text("暂无记录").foregroundStyle(.secondary) }
                ForEach(all) { reading in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(reading.headline).font(.body.weight(.semibold))
                            Text([reading.detail, reading.date.formatted(date: .abbreviated, time: .shortened)]
                                .compactMap { $0 }.joined(separator: " · "))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let file = reading.pdf {
                            Button("PDF") { pdf = EcgPDF.folder.appending(path: file) }
                                .buttonStyle(.bordered)
                        }
                    }
                }
                .onDelete { offsets in offsets.map { all[$0] }.forEach(readings.remove) }
            } footer: {
                Text("仅保存在此 iPhone；在这里删除不会影响「健康」中的数据。")
            }
        }
        .navigationTitle(kind.title)
        .quickLookPreview($pdf)
    }
}

extension WatchReading.Kind {
    var color: Color {
        switch self {
        case .heart: .red
        case .oxygen: .teal
        case .skin: .orange
        case .hrv: .indigo
        case .body: .green
        case .ecg: .pink
        case .breathe: .cyan
        case .night: .indigo
        case .sweat: .orange
        }
    }
}
