import Testing

extension Duration {
    static let never: Duration = .seconds(86_400)
    static let longerThanTheSuite: Duration = .seconds(600)
}

extension Trait where Self == TimeLimitTrait {
    static var endsAHang: Self { .timeLimit(.minutes(10)) }
}
