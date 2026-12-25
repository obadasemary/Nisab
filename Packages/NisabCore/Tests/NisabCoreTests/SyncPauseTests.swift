import NisabCore
import Testing

@MainActor
@Suite struct SyncPauseTests {
    @Test func startsAtOnceWithoutASync() async {
        let pause = SyncPause()
        #expect(await pause.begin(waitingFor: nil))
        #expect(pause.isOn)
    }

    @Test func waitsForTheRunningSync() async {
        let pause = SyncPause()
        var finished = false
        let work = Task { @MainActor in
            await Task.yield()
            finished = true
        }
        #expect(await pause.begin(waitingFor: work, limit: .seconds(60)))
        #expect(finished)
    }

    @Test func stopsWaitingAtTheLimit() async {
        let pause = SyncPause()
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self)
        let work = Task { for await _ in stream {} }
        #expect(await pause.begin(waitingFor: work, limit: .milliseconds(10)) == false)
        #expect(pause.isOn)
        continuation.finish()
        await work.value
    }

    @Test func endLetsSyncsStartAgain() async {
        let pause = SyncPause()
        await pause.begin(waitingFor: nil)
        pause.end()
        #expect(!pause.isOn)
    }
}
