public struct MacSetup: Equatable, Sendable {
    public enum Step: CaseIterable, Sendable {
        case applications, iCloud, codexBar, codex
    }

    public enum State: Equatable, Sendable {
        case done
        case waiting
        case working(Double?)
        case needsAction(message: String, button: String)
    }

    public enum InstallProgress: Equatable, Sendable {
        case idle
        case running(Double)
        case failed(String)
    }

    public enum CodexReading: Equatable, Sendable {
        case unknown, healthy, failed
    }

    public struct Row: Equatable, Identifiable, Sendable {
        public let step: Step
        public let state: State
        public var id: Step { step }

        public init(step: Step, state: State) {
            self.step = step
            self.state = state
        }
    }

    public let steps: [Row]
    public var current: Step? { steps.first { $0.state != .done }?.step }
    public var isComplete: Bool { current == nil }

    public init(inApplications: Bool, iCloudAvailable: Bool?, codexBarFound: Bool, install: InstallProgress, codex: CodexReading) {
        let states: [State] = [
            inApplications ? .done : .needsAction(message: SetupText.moveToApplications, button: SetupText.moveAndReopen),
            Self.iCloudState(iCloudAvailable),
            Self.codexBarState(found: codexBarFound, install: install),
            Self.codexState(codex),
        ]
        var unfinished = false
        steps = zip(Step.allCases, states).map { step, state in
            guard !unfinished else { return Row(step: step, state: .waiting) }
            unfinished = state != .done
            return Row(step: step, state: state)
        }
    }

    public static func wasSetUpBefore(state: WatcherState?) -> Bool {
        state?.cliVersion != nil
    }

    private static func iCloudState(_ available: Bool?) -> State {
        switch available {
        case true: .done
        case false: .needsAction(message: SetupText.signInToICloud, button: SetupText.openSystemSettings)
        case nil: .working(nil)
        }
    }

    private static func codexBarState(found: Bool, install: InstallProgress) -> State {
        guard !found else { return .done }
        switch install {
        case .idle: return .needsAction(message: SetupText.codexBarIntroduction, button: SetupText.installCodexBar)
        case let .running(progress): return .working(progress)
        case let .failed(message): return .needsAction(message: message, button: SetupText.tryAgain)
        }
    }

    private static func codexState(_ reading: CodexReading) -> State {
        switch reading {
        case .unknown: .working(nil)
        case .healthy: .done
        case .failed: .needsAction(message: SetupText.signInToCodexOnThisMac, button: SetupText.checkAgain)
        }
    }
}
