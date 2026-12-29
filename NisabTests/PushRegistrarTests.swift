import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor
struct PushRegistrarTests {
    private func registrar(_ store: FakeAlertStore, counter: CallCounter) -> PushRegistrar {
        PushRegistrar(
            store: store, account: { "A" }, registerForRemoteNotifications: { counter.count += 1 }, unregisterForRemoteNotifications: {}
        )
    }

    @Test func firstRegisterSavesSubscription() async {
        let store = FakeAlertStore()
        let counter = CallCounter()
        let registrar = registrar(store, counter: counter)

        await registrar.register()

        #expect(counter.count == 1)
        #expect(store.savedSubscriptionIDs == [AlertSubscription.id])
        #expect(store.savedSubscriptionIDs == ["alert-created"])
        #expect(registrar.subscriptionSaved)
    }

    @Test func failedSaveIsRetriedOnNextRegister() async {
        let store = FakeAlertStore()
        store.failSubscriptionSaves(with: FakeAlertStoreError(message: "offline"))
        let counter = CallCounter()
        let registrar = registrar(store, counter: counter)

        #expect(await !registrar.register())

        #expect(!registrar.subscriptionSaved)
        #expect(store.savedSubscriptionIDs.isEmpty)

        store.stopFailingSubscriptionSaves()
        #expect(await registrar.register())

        #expect(registrar.subscriptionSaved)
        #expect(store.subscriptionSaveAttempts == 2)
        #expect(store.savedSubscriptionIDs == ["alert-created"])
    }

    @Test func refusedSaveWithAnExistingSubscriptionStillDelivers() async {
        let store = FakeAlertStore()
        store.seedSubscription(AlertSubscription.id)
        store.failSubscriptionSaves(with: FakeAlertStoreError(message: "refused"))
        let registrar = registrar(store, counter: CallCounter())

        #expect(await registrar.register())

        #expect(!registrar.subscriptionSaved)
    }

    @Test func refusedSaveIsTriedAgain() async {
        let store = FakeAlertStore()
        store.seedSubscription(AlertSubscription.id)
        store.failSubscriptionSaves(with: FakeAlertStoreError(message: "refused"))
        let registrar = registrar(store, counter: CallCounter())

        #expect(await registrar.register())
        store.stopFailingSubscriptionSaves()
        #expect(await registrar.register())

        #expect(registrar.subscriptionSaved)
        #expect(store.subscriptionSaveAttempts == 2)

        await registrar.register()

        #expect(store.subscriptionSaveAttempts == 2)
    }

    @Test func refusedSaveWithoutASubscriptionWarns() async {
        let store = FakeAlertStore()
        store.failSubscriptionSaves(with: FakeAlertStoreError(message: "refused"))
        let registrar = registrar(store, counter: CallCounter())

        #expect(await !registrar.register())
    }

    @Test func failedLookupWarns() async {
        let store = FakeAlertStore()
        store.seedSubscription(AlertSubscription.id)
        store.failSubscriptionSaves(with: FakeAlertStoreError(message: "refused"))
        store.failSubscriptionLookups(with: FakeAlertStoreError(message: "offline"))
        let registrar = registrar(store, counter: CallCounter())

        #expect(await !registrar.register())
    }

    @Test func savedSubscriptionIsNotSavedAgain() async {
        let store = FakeAlertStore()
        let counter = CallCounter()
        let registrar = registrar(store, counter: counter)

        await registrar.register()
        await registrar.register()
        await registrar.register()

        #expect(counter.count == 3)
        #expect(store.subscriptionSaveAttempts == 1)
    }

    @Test func unregisteringKeepsTheSubscription() async {
        let store = FakeAlertStore()
        let unregistered = CallCounter()
        let registrar = PushRegistrar(
            store: store, account: { "A" }, registerForRemoteNotifications: {}, unregisterForRemoteNotifications: { unregistered.count += 1 }
        )
        await registrar.register()

        registrar.unregister()

        #expect(unregistered.count == 1)
        #expect(store.savedSubscriptionIDs == ["alert-created"])
    }

    @Test func overlappingRegistersSaveOnce() async {
        let store = FakeAlertStore()
        let counter = CallCounter()
        let registrar = registrar(store, counter: counter)

        async let first = registrar.register()
        async let second = registrar.register()
        let results = await [first, second]

        #expect(results == [true, true])
        #expect(store.subscriptionSaveAttempts == 1)
        #expect(registrar.subscriptionSaved)
    }
}
