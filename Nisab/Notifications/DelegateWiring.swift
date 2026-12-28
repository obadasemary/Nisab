@MainActor
struct DelegateWiring {
    let demoMode: DemoMode
    let setupProgress: SetupProgress

    func connect(_ delegate: AppDelegate) {}
}
