import CoreLocation
import Foundation

/// GPS로 달린 거리를 잽니다.
///
/// 러닝 중 화면을 끄거나 다른 앱으로 가도 계속 재려면 Info.plist의 `UIBackgroundModes`에
/// `location`이 있어야 합니다. "앱 사용 중" 권한만으로 충분하고, 그동안 상태 막대에 위치 사용 표시가 뜹니다.
@MainActor
final class LocationRunTracker: NSObject, RunDistanceTracking {
    var onDistance: ((Double) -> Void)?

    /// 이보다 부정확한 위치(오차 반경, m)는 버립니다.
    private static let maximumAccuracy: CLLocationAccuracy = 30
    /// 이보다 짧은 이동(m)은 제자리 흔들림으로 보고 더하지 않습니다.
    private static let minimumStep: CLLocationDistance = 2
    /// 이보다 빠른 이동(m/s)은 GPS가 튄 것으로 보고 더하지 않습니다. (사람이 달릴 수 없는 속도)
    private static let maximumSpeed: CLLocationSpeed = 12
    /// 이보다 오래된 위치(초)는 시스템이 저장해 둔 옛 값이라 버립니다.
    private static let maximumAge: TimeInterval = 10

    private let manager = CLLocationManager()
    private var distanceMeters: Double = 0
    private var lastLocation: CLLocation?
    private var isMeasuring = false
    private var authorizationWaiters: [CheckedContinuation<Void, Never>] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.activityType = .fitness
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
    }

    func prepare() async -> Bool {
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
            // 사용자가 고를 때까지 기다립니다. (`locationManagerDidChangeAuthorization`에서 깨웁니다.)
            await withCheckedContinuation { authorizationWaiters.append($0) }
        }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: return true
        default: return false
        }
    }

    func start(from meters: Double) {
        distanceMeters = meters
        lastLocation = nil
        isMeasuring = true
        // 백그라운드 모드가 선언되어 있지 않은데 이 값을 켜면 앱이 죽으므로 확인하고 켭니다.
        if Self.declaresBackgroundLocation {
            manager.allowsBackgroundLocationUpdates = true
            manager.showsBackgroundLocationIndicator = true
        }
        manager.startUpdatingLocation()
    }

    func pause() {
        // 위치 업데이트는 끄지 않습니다. 꺼 버리면 백그라운드에서 앱이 멈춰 다시 시작하지 못합니다.
        isMeasuring = false
        lastLocation = nil
    }

    func resume() {
        lastLocation = nil
        isMeasuring = true
    }

    func stop() {
        isMeasuring = false
        lastLocation = nil
        manager.stopUpdatingLocation()
        if Self.declaresBackgroundLocation {
            manager.allowsBackgroundLocationUpdates = false
        }
    }

    private static var declaresBackgroundLocation: Bool {
        let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String]
        return modes?.contains("location") ?? false
    }

    private func add(_ locations: [CLLocation]) {
        guard isMeasuring else { return }
        var changed = false
        for location in locations {
            guard location.horizontalAccuracy >= 0,
                  location.horizontalAccuracy <= Self.maximumAccuracy,
                  abs(location.timestamp.timeIntervalSinceNow) <= Self.maximumAge else { continue }
            guard let last = lastLocation else {
                lastLocation = location
                continue
            }
            let seconds = location.timestamp.timeIntervalSince(last.timestamp)
            guard seconds > 0 else { continue }
            let step = location.distance(from: last)
            // 너무 짧으면 기준점을 그대로 두고 다음 위치를 기다립니다. (조금씩 움직인 거리가 버려지지 않도록)
            guard step >= Self.minimumStep else { continue }
            lastLocation = location
            // 튄 위치는 더하지 않되, 기준점은 옮겨서 다음 구간이 다시 튀지 않게 합니다.
            guard step / seconds <= Self.maximumSpeed else { continue }
            distanceMeters += step
            changed = true
        }
        if changed { onDistance?(distanceMeters) }
    }

    private func authorizationDidChange() {
        guard manager.authorizationStatus != .notDetermined else { return }
        let waiters = authorizationWaiters
        authorizationWaiters = []
        waiters.forEach { $0.resume() }
    }
}

extension LocationRunTracker: CLLocationManagerDelegate {
    // `CLLocationManager`는 만든 스레드(메인)에서 델리게이트를 부르지만, 타입으로는 보장되지 않아 한 번 더 넘깁니다.
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in self.add(locations) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.authorizationDidChange() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // 터널 등에서 잠깐 위치를 못 잡는 것은 흔한 일이라, 재던 값은 그대로 두고 다음 위치를 기다립니다.
    }
}
