import Foundation
import NisabCore
import UIKit

struct DeviceRegistration: Equatable {
    static let key = "remoteDeviceRegistration"
    private static let interval: TimeInterval = 3_600

    let id: String
    let system: String
    let appVersion: String
    let savedAt: Date

    init(_ device: RemoteDevice) {
        id = device.id
        system = device.system
        appVersion = device.appVersion
        savedAt = device.updatedAt
    }

    init?(defaults: UserDefaults) {
        guard let values = defaults.dictionary(forKey: Self.key),
              let id = values["id"] as? String, let system = values["system"] as? String,
              let appVersion = values["appVersion"] as? String, let savedAt = values["savedAt"] as? Date else { return nil }
        self.id = id
        self.system = system
        self.appVersion = appVersion
        self.savedAt = savedAt
    }

    func save(in defaults: UserDefaults) {
        defaults.set(["id": id, "system": system, "appVersion": appVersion, "savedAt": savedAt], forKey: Self.key)
    }

    func isDue(after last: Self?) -> Bool {
        guard let last, last.id == id, last.system == system, last.appVersion == appVersion else { return true }
        return !(0..<Self.interval).contains(savedAt.timeIntervalSince(last.savedAt))
    }
}

extension RemoteDevice {
    @MainActor
    static func current(now: Date) -> RemoteDevice? {
        let device = UIDevice.current
        guard let id = device.identifierForVendor?.uuidString else { return nil }
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        let system = device.userInterfaceIdiom == .pad ? "iPadOS" : "iOS"
        return RemoteDevice(
            id: id, name: device.name, model: device.model, system: "\(system) \(device.systemVersion)",
            appVersion: "\(version) (\(build))", updatedAt: now
        )
    }
}
