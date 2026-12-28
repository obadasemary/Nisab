@MainActor
struct FollowWiring {
    let demoMode: DemoMode

    func connect() {
        let demoMode = demoMode
        StopFollowingIntent.stop = { isSample in await demoMode.stopFollowing(isSample: isSample) }
        Task { await demoMode.resumeFollowing() }
    }
}
