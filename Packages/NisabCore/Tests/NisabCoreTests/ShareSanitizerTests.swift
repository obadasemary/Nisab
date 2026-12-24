import Foundation
import Testing
@testable import NisabCore

@Suite struct ShareSanitizerTests {
    private static let identity = Identity(
        accountEmail: "user@example.com",
        loginMethod: nil,
        accountOrganization: "Example Org"
    )

    @Test func keepsRealPlans() {
        #expect(ShareSanitizer.plan("Claude Max 5x") == "Claude Max 5x")
        #expect(ShareSanitizer.plan("plus") == "plus")
        #expect(ShareSanitizer.plan("Cursor Enterprise") == "Cursor Enterprise")
        #expect(ShareSanitizer.plan("  Pro  ") == "Pro")
    }

    @Test func rejectsPlanThatIsTheAccount() {
        #expect(ShareSanitizer.plan("user@example.com", identities: [Self.identity]) == nil)
        #expect(ShareSanitizer.plan("USER@EXAMPLE.COM", identities: [Self.identity]) == nil)
        #expect(ShareSanitizer.plan("Example Org", identities: [Self.identity]) == nil)
        #expect(ShareSanitizer.plan("Example Org Team", identities: [Self.identity]) == nil)
        #expect(ShareSanitizer.plan("Claude Max 5x", identities: [Self.identity]) == "Claude Max 5x")
        let blank = Identity(accountEmail: " ", loginMethod: nil, accountOrganization: "")
        #expect(ShareSanitizer.plan("Cursor Enterprise", identities: [blank]) == "Cursor Enterprise")
    }

    @Test func rejectsUnsafePlans() {
        let unsafe: [String?] = [
            "me@example.com",
            "/Users/example/plan",
            "123e4567-e89b-12d3-a456-426614174000",
            "abcdef0123456789abcdef0123",
            "line\nbreak",
            "",
            nil,
            String(repeating: "a", count: 41),
            "one two three four five six"
        ]
        for value in unsafe {
            #expect(ShareSanitizer.plan(value) == nil)
        }
    }

    @Test func rejectsDrivePathsAndSlashedPlans() {
        #expect(ShareSanitizer.model("C:/customer-7") == nil)
        #expect(ShareSanitizer.model(" d:/m-1 ") == nil)
        #expect(ShareSanitizer.plan("C:/Clients/Secret/plan") == nil)
        #expect(ShareSanitizer.plan("Library/x") == nil)
        #expect(ShareSanitizer.plan("Pro/Team") == nil)
        #expect(ShareSanitizer.plan("Max 5x") == "Max 5x")
    }

    @Test func keepsModelIds() {
        #expect(ShareSanitizer.model("claude-opus-5-5") == "claude-opus-5-5")
        #expect(ShareSanitizer.model("gpt-6.1-sol") == "gpt-6.1-sol")
        #expect(ShareSanitizer.model("openrouter/gpt-5") == "openrouter/gpt-5")
    }

    @Test func keepsPublicModelFamilies() {
        let kept = [
            "claude-opus-5-5", "claude-haiku-4-5", "claude-fable-5-1", "claude-sonnet-5-5", "gpt-6.1-sol",
            "codex-auto-review", "gemini-3.1-pro", "openrouter/gpt-5", "gpt-5-ft:1", "OpenAI/GPT-5",
            "openrouter/anthropic-claude-opus-5-5-extended-thinking-preview", "anthropic.claude-sonnet-5-5",
            "meta-llama/llama-4-maverick", "o3-mini", "qwen3-coder", "x-ai/grok-5", "z-ai/glm-5"
        ]
        for value in kept {
            #expect(ShareSanitizer.model(value) == value, "\(value)")
        }
    }

    @Test func rejectsPrivateModelNames() {
        let rejected = [
            "example-org/gpt-5", "example-org-gpt-5", "openai/example-org-gpt-5", "default", "customer-7",
            "acme/claude-opus-5-5", "anthropic-gpt-5", "openrouter/anthropic-example-7", "C:/claude-opus-5-5"
        ]
        for value in rejected {
            #expect(ShareSanitizer.model(value) == nil, "\(value)")
        }
    }

    @Test func rejectsUnsafeModels() {
        let unsafe = [
            "default",
            "user@example.com",
            "/Users/example/projects/a",
            "a/b/c",
            "https://x.example/m-1",
            "C:\\models\\m-1",
            "model 1 2 3 4"
        ]
        for value in unsafe {
            #expect(ShareSanitizer.model(value) == nil)
        }
    }

    @Test func publicFamilyStillNeedsEveryGuard() {
        let tooLong = "claude-" + String(repeating: "x", count: 58)
        let justFits = "claude-" + String(repeating: "x", count: 57)
        #expect(tooLong.count == 65)
        #expect(ShareSanitizer.model(tooLong) == nil)
        #expect(ShareSanitizer.model(justFits) == justFits)
        let rejected = [
            "gpt-5 for acme corp",
            "claude-123e4567-e89b-12d3-a456-426614174000",
            "gpt-5-abcdef0123456789abcdef0123",
            "claude-opus-4@20250514"
        ]
        for value in rejected {
            #expect(ShareSanitizer.model(value) == nil, "\(value)")
        }
        #expect(ShareSanitizer.model("claude-opus-4-20250514") == "claude-opus-4-20250514")
        #expect(ShareSanitizer.model("gpt-5 mini") == "gpt-5 mini")
    }

    @Test func rejectsFineTunedModels() {
        #expect(ShareSanitizer.model("ft:gpt-4o-mini:example-org::abc123") == nil)
        #expect(ShareSanitizer.model("FT:gpt-5") == nil)
        #expect(ShareSanitizer.model("Ft:gpt-5") == nil)
        #expect(ShareSanitizer.model("gpt-5-ft:1") == "gpt-5-ft:1")
        #expect(ShareSanitizer.model("openai/ft:gpt-4o-mini:acme-inc::abc12") == nil)
        #expect(ShareSanitizer.model("OpenAI/FT:gpt-5") == nil)
        #expect(ShareSanitizer.model("openai/gpt-5-ft:1") == "openai/gpt-5-ft:1")
    }

    @Test func rejectsModelsNamingTheAccount() {
        #expect(ShareSanitizer.model("example org/gpt-5", identities: [Self.identity]) == nil)
        #expect(ShareSanitizer.model("EXAMPLE ORG-gpt-5", identities: [Self.identity]) == nil)
        let other = Identity(accountEmail: "someone@example.com", loginMethod: nil, accountOrganization: "acme-9")
        #expect(ShareSanitizer.model("acme-9-coder", identities: [Self.identity, other]) == nil)
        #expect(ShareSanitizer.model("gpt-6.1-sol", identities: [Self.identity, other]) == "gpt-6.1-sol")
        let blank = Identity(accountEmail: " ", loginMethod: nil, accountOrganization: "")
        #expect(ShareSanitizer.model("claude-opus-5-5", identities: [blank]) == "claude-opus-5-5")
    }

    @Test func matchesAccountSlugForms() {
        for model in ["example-org-gpt-5", "example_org/gpt-5", "Example.Org-5", "EXAMPLE--ORG-5"] {
            #expect(ShareSanitizer.model(model, identities: [Self.identity]) == nil, "\(model)")
        }
        #expect(ShareSanitizer.model("gpt-5-exampleorg", identities: [Self.identity]) == "gpt-5-exampleorg")
        #expect(ShareSanitizer.plan("example-org team", identities: [Self.identity]) == nil)
        #expect(ShareSanitizer.plan("Example_Org", identities: [Self.identity]) == nil)
        #expect(ShareSanitizer.plan("Max 5x", identities: [Self.identity]) == "Max 5x")
    }

    @Test func matchesAccountOnWholeTokens() {
        let shortOrg = Identity(accountOrganization: "AI")
        #expect(ShareSanitizer.model("claude-haiku-4-5", identities: [shortOrg]) == "claude-haiku-4-5")
        #expect(ShareSanitizer.plan("Claude Max 5x", identities: [shortOrg]) == "Claude Max 5x")
        #expect(ShareSanitizer.plan("AI Team", identities: [shortOrg]) == nil)
        for value in ["example-org", "example_org", "example/org-7b", "Example:Org", "team.example.org", "EXAMPLE  ORG"] {
            #expect(ShareSanitizer.mentions(value, "Example Org"), "\(value)")
        }
        for value in ["exampleorg-7b", "example-orgs", "org-example", "examples org"] {
            #expect(!ShareSanitizer.mentions(value, "Example Org"), "\(value)")
        }
        #expect(!ShareSanitizer.mentions("claude-opus-5-5", " - "))
        #expect(!ShareSanitizer.mentions("claude-opus-5-5", nil))
        #expect(ShareSanitizer.model("gpt-5-example:org", identities: [Self.identity]) == nil)
        #expect(ShareSanitizer.model("gpt-5-example:org") == "gpt-5-example:org")
    }

    @Test func providerNames() {
        #expect(ShareSanitizer.providerName("claude") == "Claude")
        #expect(ShareSanitizer.providerName("codex") == "Codex")
        #expect(ShareSanitizer.providerName("cursor") == "Cursor")
        #expect(ShareSanitizer.providerName("gemini") == "Gemini")
        #expect(ShareSanitizer.providerName("user@example.com") == "Other")
        #expect(ShareSanitizer.providerName("/Users/x") == "Other")
        #expect(ShareSanitizer.providerKey("gemini") == "gemini")
        #expect(ShareSanitizer.providerKey("user@example.com") == "other")
    }

    @Test func barePrefixesNeedABoundary() {
        for value in ["o3-mini", "o1", "o4-mini", "qwen2.5-coder", "qwen-max", "llama3.1-70b", "llama-4"] {
            #expect(ShareSanitizer.model(value) == value, "\(value)")
        }
        for value in ["o3acme-internal", "qwenacmecorp-7b", "llamaacme-2", "o1x-acme"] {
            #expect(ShareSanitizer.model(value) == nil, "\(value)")
        }
    }

    @Test func emailLocalPartIsRejected() {
        let identity = Identity(accountEmail: "jane.doe@example.com")
        #expect(ShareSanitizer.plan("Max jane doe", identities: [identity]) == nil)
        #expect(ShareSanitizer.model("gpt-5-jane-doe", identities: [identity]) == nil)
        #expect(ShareSanitizer.plan("Max 5x", identities: [identity]) == "Max 5x")
    }
}
