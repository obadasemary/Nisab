import CloudKit
import Foundation
import NisabCore
import SwiftData
import Testing
import UIKit
@testable import Nisab

@MainActor
struct RemoteDeviceTests {
    private let t0 = Date(timeIntervalSince1970: 1_798_000_000)
    private let store = FakeRemoteStore()
    private let defaults: UserDefaults
    private let snapshots: SnapshotRepository
    private let remote: RemoteRepository
    private let container: ModelContainer

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "RemoteDeviceTests-\(UUID())"))
        let configuration = ModelConfiguration(schema: NisabApp.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        container = try ModelContainer(for: NisabApp.schema, configurations: configuration)
        snapshots = SnapshotRepository(store: FakeCloudStore(), context: container.mainContext)
        remote = RemoteRepository(store: store, snapshots: snapshots, defaults: defaults)
    }

    private func device(
        _ seconds: TimeInterval = 0, id: String = "A", system: String = "iOS 26.3", appVersion: String = "0.1 (13)"
    ) -> RemoteDevice {
        RemoteDevice(id: id, name: "iPhone", model: "iPhone", system: system, appVersion: appVersion, updatedAt: t0 + seconds)
    }

    @Test func savesAtMostOnceAnHour() async throws {
        await remote.registerDevice(device())
        await remote.registerDevice(device(3_599))
        #expect(await store.saved.count == 1)

        await remote.registerDevice(device(3_601))
        let saved = try await store.saved.map(CloudRecords.remoteDevice)
        #expect(saved == [device(), device(3_601)])
    }

    @Test func remembersTheLastSaveAfterARestart() async {
        await remote.registerDevice(device())
        await RemoteRepository(store: store, snapshots: snapshots, defaults: defaults).registerDevice(device(60))
        #expect(await store.saved.count == 1)
    }

    @Test func savesAtOnceAfterAnUpdate() async {
        await remote.registerDevice(device())
        await remote.registerDevice(device(1, appVersion: "0.1 (14)"))
        await remote.registerDevice(device(2, system: "iOS 26.4", appVersion: "0.1 (14)"))
        await remote.registerDevice(device(3, id: "B", system: "iOS 26.4", appVersion: "0.1 (14)"))
        #expect(await store.saved.count == 4)
    }

    @Test func failedSaveIsTriedNextTime() async {
        await store.failSaves(with: CKError(.serverRejectedRequest))
        await remote.registerDevice(device())
        #expect(remote.status == .idle)

        await store.failSaves(with: nil)
        await remote.registerDevice(device(1))
        #expect(await store.saved.count == 1)
    }

    @Test func noVendorIDSavesNothing() async {
        await remote.registerDevice(nil)
        #expect(await store.saved.isEmpty)
    }

    @Test func sampleDataSavesNothing() async throws {
        let defaults = try #require(UserDefaults(suiteName: "RemoteDeviceTests-\(UUID())"))
        await RemoteRepository(store: nil, snapshots: snapshots, defaults: defaults).registerDevice(device())
        #expect(defaults.dictionary(forKey: DeviceRegistration.key) == nil)
    }

    @Test func describesThisDevice() throws {
        let device = try #require(RemoteDevice.current(now: t0))
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        #expect(device.id == UIDevice.current.identifierForVendor?.uuidString)
        #expect(device.model == (isPad ? "iPad" : "iPhone"))
        #expect(device.system == "\(isPad ? "iPadOS" : "iOS") \(UIDevice.current.systemVersion)")
        #expect(device.appVersion.wholeMatch(of: /[0-9.]+ \([0-9]+\)/) != nil)
        #expect(device.updatedAt == t0)
    }
}
