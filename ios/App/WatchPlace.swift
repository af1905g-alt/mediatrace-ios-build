import CoreLocation
import MapKit
import SwiftUI

/// Where the iPhone was when it lost the watch: that's where the watch most likely is.
@MainActor
final class WatchPlace: NSObject, ObservableObject {
    struct Spot: Codable, Equatable {
        var latitude: Double
        var longitude: Double
        var accuracy: Double
        var at: Date

        var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
    }

    /// Short drops (the watch restarting, a wall in between) are common: only a longer one counts.
    static let leftAfter: Duration = .seconds(120)
    private static let spotKey = "watchSpot", leftKey = "watchLeftBehind", alertsKey = "leftBehindAlerts"

    @Published private(set) var spot: Spot? = UserDefaults.standard.data(forKey: WatchPlace.spotKey)
        .flatMap { try? JSONDecoder().decode(Spot.self, from: $0) }
    @Published private(set) var isApproximate = false
    @Published var alerts = UserDefaults.standard.object(forKey: WatchPlace.alertsKey) as? Bool ?? true {
        didSet { UserDefaults.standard.set(alerts, forKey: Self.alertsKey) }
    }

    private let locations = CLLocationManager()
    /// When the iPhone lost the watch, while it's still away. Kept, as iOS may end the app meanwhile.
    @Published private var lostAt = UserDefaults.standard.object(forKey: WatchPlace.leftKey) as? Date {
        didSet { UserDefaults.standard.set(lostAt, forKey: Self.leftKey) }
    }

    var isLeftBehind: Bool {
        guard let lostAt else { return false }
        return -lostAt.timeIntervalSinceNow >= Double(Self.leftAfter.components.seconds)
    }

    override init() {
        super.init()
        locations.delegate = self
        locations.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        isApproximate = locations.accuracyAuthorization == .reducedAccuracy
    }

    var canLocate: Bool {
        [.authorizedWhenInUse, .authorizedAlways].contains(locations.authorizationStatus)
    }

    var mayAsk: Bool { locations.authorizationStatus == .notDetermined }

    func askToLocate() {
        if locations.authorizationStatus == .notDetermined { locations.requestWhenInUseAuthorization() }
    }

    func connected() {
        lostAt = nil
        Alerts.cancel(Alerts.leftBehind)
    }

    func disconnected() {
        guard lostAt == nil else { return }
        lostAt = .now
        // iOS keeps the last fix: recent enough, it's where the watch was a moment ago
        if let last = locations.location, -last.timestamp.timeIntervalSinceNow < 600 { record(last) }
        if canLocate { locations.requestLocation() }
        // iOS suspends the app soon after: the notification waits on its own, and goes if the watch comes back
        if alerts {
            Alerts.show(
                Alerts.leftBehind, title: "手表遗落",
                text: "手表已超出连接范围两分钟。打开 Galaxios 查看遗落位置。",
                after: Double(Self.leftAfter.components.seconds)
            )
        }
    }

    fileprivate func record(_ location: CLLocation) {
        // A fix from after the drop is still good while it's close in time: the iPhone was walking away
        if let lostAt, location.timestamp.timeIntervalSince(lostAt) > 90 { return }
        if let spot, spot.at > location.timestamp.addingTimeInterval(-60), spot.accuracy < location.horizontalAccuracy { return }
        let new = Spot(
            latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
            accuracy: location.horizontalAccuracy, at: min(location.timestamp, lostAt ?? location.timestamp)
        )
        spot = new
        UserDefaults.standard.set(try? JSONEncoder().encode(new), forKey: Self.spotKey)
    }

    fileprivate func authorizationChanged() {
        isApproximate = locations.accuracyAuthorization == .reducedAccuracy
        objectWillChange.send()
    }

    func directions() {
        guard let spot else { return }
        let item = MKMapItem(placemark: MKPlacemark(coordinate: spot.coordinate))
        item.name = "手表"
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
    }
}

extension WatchPlace: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.authorizationChanged() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations found: [CLLocation]) {
        guard let last = found.last else { return }
        Task { @MainActor in self.record(last) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

/// The map of where the watch was last with the iPhone.
struct WatchPlaceView: View {
    @ObservedObject var place: WatchPlace
    @EnvironmentObject private var link: WatchLink

    var body: some View {
        List {
            if let spot = place.spot {
                Section {
                    Map(initialPosition: .region(MKCoordinateRegion(
                        center: spot.coordinate,
                        latitudinalMeters: max(spot.accuracy * 4, 300), longitudinalMeters: max(spot.accuracy * 4, 300)
                    ))) {
                        MapCircle(center: spot.coordinate, radius: max(spot.accuracy, 10))
                            .foregroundStyle(.blue.opacity(0.15))
                        Marker("手表", systemImage: "applewatch", coordinate: spot.coordinate)
                    }
                    .frame(height: 300)
                    .listRowInsets(EdgeInsets())
                    Button("获取路线", systemImage: "arrow.triangle.turn.up.right.diamond.fill") {
                        place.directions()
                    }
                } footer: {
                    Text(footer(spot))
                }
            } else {
                ContentUnavailableView(
                    "暂无位置记录", systemImage: "mappin.slash",
                    description: Text("当 iPhone 与手表断开连接时，会记录当时的位置并显示在此。")
                )
            }

            Section {
                Toggle("遗落时通知", isOn: $place.alerts)
                if !place.canLocate {
                    Button("允许定位") {
                        if place.mayAsk {
                            place.askToLocate()
                        } else if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                } else if place.isApproximate {
                    Button("开启精确定位") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            } footer: {
                Text("若手表超出范围两分钟，iPhone 会提醒你。位置仅保存在本机。")
            }
        }
        .navigationTitle("上次遗落位置")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { place.askToLocate() }
    }

    private func footer(_ spot: WatchPlace.Spot) -> String {
        let when = spot.at.formatted(.relative(presentation: .named))
        let now = link.link == .connected && !place.isLeftBehind
            ? "手表现在就在身边。这是 iPhone 上次与它断开连接的位置（\(when)）。"
            : "iPhone 于 \(when) 在此处与手表断开连接。"
        return place.isApproximate || spot.accuracy > 200
            ? now + " 位置为大致范围，误差约 \(Int(spot.accuracy.rounded())) 米。" : now
    }
}
