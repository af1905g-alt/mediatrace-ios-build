import Foundation
import WidgetKit

/// A measurement from Galaxios Health, Samsung's sensors on the watch.
struct WatchReading: Identifiable, Codable, Equatable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case heart, oxygen, skin, hrv, body, ecg, breathe, night, sweat
        var id: String { rawValue }

        /// Started on the watch or from here; the others come by themselves.
        var isMeasured: Bool { self != .night && self != .sweat }

        var title: String {
            switch self {
            case .heart: "心率"
            case .oxygen: "血氧"
            case .skin: "皮肤温度"
            case .hrv: "压力与 HRV"
            case .body: "体成分"
            case .ecg: "心电图"
            case .breathe: "呼吸训练"
            case .night: "夜间"
            case .sweat: "出汗量"
            }
        }

        var symbol: String {
            switch self {
            case .heart: "heart.fill"
            case .oxygen: "drop.fill"
            case .skin: "thermometer.medium"
            case .hrv: "waveform.path.ecg"
            case .body: "figure.arms.open"
            case .ecg: "bolt.heart.fill"
            case .breathe: "wind"
            case .night: "bed.double.fill"
            case .sweat: "drop.triangle.fill"
            }
        }

        /// What to do on the watch while it measures.
        var how: String {
            switch self {
            case .heart: "保持静止约 20 秒，等待测到脉搏。"
            case .oxygen: "将手臂平放桌面，保持静止 30 秒。"
            case .skin: "将手表佩戴贴合几秒钟。"
            case .hrv: "静坐正常呼吸，测到脉搏后会测量一分钟。"
            case .body: "用中指与无名指轻触手表两侧按键，双臂离开身体。"
            case .ecg: "手臂平放桌面，另一手指尖轻按上键 30 秒。"
            case .breathe: "圆圈变大时吸气，变小时呼气。"
            case .night: "睡眠期间测量。"
            case .sweat: "根据手表记录的跑步估算。"
            }
        }
    }

    let id: String
    let kind: Kind
    let date: Date
    let values: [String: Double]
    /// Overnight: [time, SDNN, heart rate] every five minutes the body was still.
    var windows: [[Double]]?
    /// Overnight: [time, °C] every five minutes.
    var temps: [[Double]]?
    /// ECG: the PDF's name in Documents/ECG.
    var pdf: String?
    /// ECG: the trace as it came, microvolts as 16-bit numbers. Not kept: the PDF has it.
    var trace: Data?

    private enum CodingKeys: String, CodingKey { case id, kind, date, values, windows, temps, pdf }

    init?(_ json: [String: Any]) {
        guard let id = json["id"] as? String, let kind = (json["kind"] as? String).flatMap(Kind.init),
              let at = json["at"] as? Double else { return nil }
        self.id = id
        self.kind = kind
        date = Date(timeIntervalSince1970: at)
        var values: [String: Double] = [:]
        for (key, value) in json where !["t", "id", "kind", "at"].contains(key) {
            if let number = value as? NSNumber { values[key] = number.doubleValue }
        }
        self.values = values
        func rows(_ key: String) -> [[Double]]? {
            (json[key] as? [Any])?.compactMap { row in (row as? [Any])?.compactMap { ($0 as? NSNumber)?.doubleValue } }
        }
        windows = rows("windows")
        temps = rows("temps")
        trace = (json["trace"] as? String).flatMap { Data(base64Encoded: $0) }
    }

    func value(_ key: String) -> Double? { values[key] }

    /// On-watch single-lead ECG rhythm screening category matching Galaxios Health's `EcgRhythm`.
    enum EcgRhythm: Int, Equatable {
        case inconclusive = 0
        case sinus = 1
        case lowHr = 2
        case highHr = 3
        case irregular = 4
        case borderline = 5

        var label: String {
            switch self {
            case .sinus: "节律规整（窦性心律倾向）"
            case .lowHr: "心率偏低（<50 次/分）"
            case .highHr: "心率偏高（>100 次/分）"
            case .irregular: "节律不齐（疑似房颤/早搏倾向）"
            case .borderline: "基本规整（偶发节律波动）"
            case .inconclusive: "无法判读（干扰较大，建议重测）"
            }
        }
    }

    var ecgRhythm: EcgRhythm? {
        guard kind == .ecg, let code = value("rhythm") else { return nil }
        return EcgRhythm(rawValue: Int(code.rounded()))
    }

    var ecgScreeningSummary: String? {
        guard let rhythm = ecgRhythm else { return nil }
        if let reg = value("regularity"), rhythm != .inconclusive {
            return "\(rhythm.label) · 节律规整度 \(Int(reg.rounded()))%"
        }
        return rhythm.label
    }

    /// Galaxios's own estimate, from how much the heartbeat varies at rest. Samsung's stress
    /// score stays inside Samsung Health.
    var stress: String? {
        guard let rmssd = value("rmssd") else { return nil }
        return rmssd >= 40 ? "低" : rmssd >= 20 ? "中" : "高"
    }

    /// For charts: the number the headline shows.
    var number: Double? {
        switch kind {
        case .heart, .ecg: value("hr")
        case .oxygen: value("spo2")
        case .skin: value("temp")
        case .hrv, .night: value("sdnn") ?? value("temp")
        case .body: value("fat")
        case .breathe: value("minutes")
        case .sweat: value("ml")
        }
    }

    var unit: String {
        switch kind {
        case .heart, .ecg: "bpm"
        case .oxygen, .body: "%"
        case .skin: "°C"
        case .hrv, .night: value("sdnn") != nil ? "ms" : "°C"
        case .breathe: "min"
        case .sweat: "ml"
        }
    }

    var headline: String {
        switch kind {
        case .heart: "\(Int(value("hr") ?? 0)) bpm"
        case .oxygen: "\(Int(value("spo2") ?? 0))%"
        case .skin: Self.celsius(value("temp") ?? 0)
        case .hrv: "\(stress ?? "–") stress"
        case .body: (value("fat") ?? 0).formatted(.number.precision(.fractionLength(1))) + "% 体脂率"
        case .ecg: value("hr").map { "\(Int($0)) 次/分" } ?? "已记录"
        case .breathe: "\(Int(value("minutes") ?? 1)) 分钟"
        case .night: value("sdnn").map { "HRV \(Int($0)) ms" } ?? value("temp").map(Self.celsius) ?? "–"
        case .sweat: "\(Int(value("ml") ?? 0)) ml"
        }
    }

    var detail: String? {
        switch kind {
        case .oxygen: value("hr").map { "\(Int($0)) 次/分" }
        case .hrv: value("sdnn").map { "HRV \(Int($0)) ms" + (value("hr").map { "，\(Int($0)) 次/分" } ?? "") }
        case .body:
            [value("muscle").map { "肌肉 " + Self.kilos($0) }, value("water").map { "水分 \(Int($0)) 升" }]
                .compactMap { $0 }.joined(separator: ", ").nilIfEmpty
        case .ecg: ecgScreeningSummary ?? "30 秒，单导联"
        case .breathe:
            [value("hr").map { "\(Int($0)) 次/分" }, stress.map { "之后压力值 \($0)" }]
                .compactMap { $0 }.joined(separator: ", ").nilIfEmpty
        case .night:
            [value("hr").map { "最低 \(Int($0)) 次/分" }, value("sdnn") != nil ? value("temp").map { "腕温 " + Self.celsius($0) } : nil,
             value("hours").map { $0.formatted(.number.precision(.fractionLength(1))) + " h" }]
                .compactMap { $0 }.joined(separator: ", ").nilIfEmpty
        case .sweat: "跑步期间"
        default: nil
        }
    }

    static func celsius(_ value: Double) -> String {
        Measurement(value: value, unit: UnitTemperature.celsius)
            .formatted(.measurement(width: .abbreviated, usage: .person, numberFormatStyle: .number.precision(.fractionLength(1))))
    }

    private static func kilos(_ value: Double) -> String {
        Measurement(value: value, unit: UnitMass.kilograms)
            .formatted(.measurement(width: .abbreviated, usage: .personWeight, numberFormatStyle: .number.precision(.fractionLength(1))))
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// Overnight tracking on the watch, as Galaxios Health has it. Minutes since midnight.
struct NightSettings: Equatable {
    var on: Bool
    var start: Int
    var end: Int

    init?(_ json: [String: Any]?) {
        guard let json, let on = json["on"] as? Bool else { return nil }
        self.on = on
        start = json["start"] as? Int ?? 23 * 60
        end = json["end"] as? Int ?? 7 * 60
    }

    var json: [String: Any] { ["on": on, "start": start, "end": end] }
}

/// Every reading, newest first, kept on the iPhone.
@MainActor
final class WatchReadings: ObservableObject {
    @Published private(set) var history: [WatchReading] = []
    /// Asked for on the iPhone, until the watch takes it up.
    @Published var asked: WatchReading.Kind?
    /// Why the watch couldn't, when it couldn't.
    @Published var problem: String?

    private static let key = "watchReadings"
    private static let kept = 600

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([WatchReading].self, from: data) {
            history = saved.sorted { $0.date > $1.date }
        }
    }

    var latest: [WatchReading.Kind: WatchReading] {
        var latest: [WatchReading.Kind: WatchReading] = [:]
        for reading in history where latest[reading.kind] == nil { latest[reading.kind] = reading }
        return latest
    }

    func all(_ kind: WatchReading.Kind) -> [WatchReading] { history.filter { $0.kind == kind } }

    func add(_ reading: WatchReading) {
        var reading = reading
        reading.trace = nil
        history.removeAll { $0.id == reading.id }
        history.append(reading)
        history.sort { $0.date > $1.date }
        if history.count > Self.kept { history.removeLast(history.count - Self.kept) }
        if asked == reading.kind { asked = nil }
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
        ReadingsSnapshot(items: latest.values.sorted { $0.date > $1.date }.map {
            .init(kind: $0.kind.rawValue, title: $0.kind.title, headline: $0.headline, symbol: $0.kind.symbol, date: $0.date)
        }).save()
        WidgetCenter.shared.reloadTimelines(ofKind: ReadingsSnapshot.widgetKind)
    }

    func remove(_ reading: WatchReading) {
        history.removeAll { $0.id == reading.id }
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
        if let pdf = reading.pdf { try? FileManager.default.removeItem(at: EcgPDF.folder.appending(path: pdf)) }
    }
}
