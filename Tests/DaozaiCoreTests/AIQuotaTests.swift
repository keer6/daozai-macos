import Foundation
import Testing
@testable import DaozaiCore

@Suite("AI Quota Tests")
struct AIQuotaTests {

    @Test("DeepSeek balance parsing preserves currency and formats compact/full labels")
    func deepseekBalanceParsingAndFormatting() throws {
        let json = """
        {
          "is_available": false,
          "balance_infos": [
            {"currency": "USD", "total_balance": "0.0001", "granted_balance": "0", "topped_up_balance": "0.0001"}
          ]
        }
        """
        let snap = try AIQuotaParser.parseDeepSeek(data: Data(json.utf8))
        #expect(snap.isAvailable == false)
        let bal = try #require(snap.primaryBalance())
        #expect(bal.currencyOrUnit == "USD")
        #expect(bal.remaining == 0.0001)

        let cases: [(Double, String)] = [
            (28.60, "¥28.6"),
            (999.0, "¥999"),
            (1280.5, "¥1.28k"),
            (12800.0, "¥1.28万"),
            (128000.0, "¥12.8万"),
            (9999.99, "¥9.99k"),
            (100_000_000.0, "¥1亿")
        ]
        for (total, expected) in cases {
            let b = AIQuotaBalance(label: "账户余额", currencyOrUnit: "CNY", remaining: total)
            #expect(b.compactCurrencyText == expected)
            if total == 12800.0 {
                #expect(b.fullGroupedCurrencyText(total) == "¥12,800.00")
            }
        }

        let invalidNaN = #"{"is_available":true,"balance_infos":[{"currency":"CNY","total_balance":"NaN","granted_balance":"0","topped_up_balance":"0"}]}"#
        #expect(throws: AIQuotaError.self) {
            try AIQuotaParser.parseDeepSeek(data: Data(invalidNaN.utf8))
        }
        let emptyInfos = #"{"is_available":true,"balance_infos":[]}"#
        #expect(throws: AIQuotaError.self) {
            try AIQuotaParser.parseDeepSeek(data: Data(emptyInfos.utf8))
        }
    }

    @Test("GLM Coding Plan parses limits, separates tool quota, and sanitizes errors")
    func glmCodingPlanAndErrorSanitization() throws {
        let validJSON = """
        {
          "code": 200,
          "success": true,
          "data": {
            "level": "lite",
            "limits": [
              {"type": "TOKENS_LIMIT", "unit": 3, "number": 5, "percentage": 20, "nextResetTime": 1900000000000},
              {"type": "CREDIT_LIMIT", "unit": 6, "number": 1, "percentage": 75},
              {"type": "TIME_LIMIT", "unit": 5, "number": 1, "percentage": 50},
              {"type": "FUTURE_LIMIT", "percentage": 0}
            ]
          }
        }
        """
        let snap = try AIQuotaParser.parseGLM(data: Data(validJSON.utf8))
        #expect(snap.planTitle == "lite")
        #expect(snap.windows.count == 2)
        #expect(snap.extraWindows.count == 1)
        #expect(snap.windows[0].remainingPercent == 80.0)
        #expect(snap.windows[0].periodSeconds == 18_000)
        #expect(snap.windows[0].resetAt == Date(timeIntervalSince1970: 1_900_000_000))
        #expect(snap.windows[1].remainingPercent == 25.0)
        #expect(snap.extraWindows[0].label == "工具调用")

        // Tools-only cannot masquerade as coding quota
        let toolsOnly = #"{"data":{"limits":[{"type":"TIME_LIMIT","percentage":10}]}}"#
        #expect(throws: AIQuotaError.self) {
            try AIQuotaParser.parseGLM(data: Data(toolsOnly.utf8))
        }

        // Sanitized errors never echo raw server strings
        let secretError = #"{"success":false,"code":1003,"msg":"secret-token-leak https://internal.invalid"}"#
        do {
            _ = try AIQuotaParser.parseGLM(data: Data(secretError.utf8))
            Issue.record("Expected error for expired GLM key")
        } catch let err as AIQuotaError {
            #expect(err.message.contains("过期"))
            #expect(!err.message.contains("secret-token-leak"))
            #expect(!err.message.contains("internal.invalid"))
            #expect(err.retryAfterSeconds == 0)
        }

        let http429 = AIQuotaParser.glmHTTPError(
            status: 429,
            data: Data(#"{"error":{"code":"1309","message":"synthetic-secret"}}"#.utf8)
        )
        #expect(http429.message.contains("到期"))
        #expect(!http429.message.contains("synthetic-secret"))
        #expect(http429.retryAfterSeconds == 60)
    }

    @Test("MiniMax prefers general pool, handles weekly boost permille, and legacy math")
    func minimaxParsing() throws {
        let generalJSON = """
        {
          "model_remains": [
            {"model_name": "MiniMax-M*", "current_interval_total_count": 100, "current_interval_usage_count": 90},
            {
              "model_name": "general",
              "current_interval_total_count": 0,
              "current_interval_usage_count": 0,
              "current_interval_remaining_percent": 40,
              "current_weekly_remaining_percent": 80,
              "weekly_boost_permille": 1500
            }
          ]
        }
        """
        let snap = try AIQuotaParser.parseMiniMax(data: Data(generalJSON.utf8))
        #expect(snap.windows.count == 2)
        #expect(snap.windows[0].remainingPercent == 40.0)
        #expect(snap.windows[1].remainingPercent == 120.0)

        let legacyJSON = """
        {
          "base_resp": {"status_code": 0},
          "model_remains": [
            {
              "model_name": "MiniMax-M*",
              "current_interval_total_count": 100,
              "current_interval_usage_count": 75,
              "start_time": 1900000000000,
              "end_time": 1900018000000
            }
          ]
        }
        """
        let legacySnap = try AIQuotaParser.parseMiniMax(data: Data(legacyJSON.utf8))
        #expect(legacySnap.windows[0].remainingPercent == 75.0)
        #expect(legacySnap.windows[0].periodSeconds == 18_000)
        #expect(legacySnap.windows[0].resetAt == Date(timeIntervalSince1970: 1_900_018_000))

        // Unlimited status or zero total must fail rather than report 0%
        let unlimited = #"{"model_remains":[{"model_name":"general","current_interval_status":3,"current_interval_remaining_percent":100}]}"#
        #expect(throws: AIQuotaError.self) {
            try AIQuotaParser.parseMiniMax(data: Data(unlimited.utf8))
        }
    }

    @Test("OpenCode Go parses rolling/weekly/monthly windows and ISO resets")
    func openCodeGoParsing() throws {
        let json = """
        {
          "usage": {
            "rolling": {"percent": 25, "resetsAt": "2030-01-01T00:00:00Z"},
            "weekly": {"percent": 100},
            "monthly": {"percent": 0}
          }
        }
        """
        let snap = try AIQuotaParser.parseOpenCodeGo(data: Data(json.utf8))
        #expect(snap.windows.count == 3)
        #expect(snap.windows[0].remainingPercent == 75.0)
        #expect(snap.windows[0].resetAt == Date(timeIntervalSince1970: 1_893_456_000))
        #expect(snap.windows[1].remainingPercent == 0.0)
        #expect(snap.rings().map(\.label) == ["滚动", "本周"])

        let outOfRange = #"{"usage":{"rolling":{"percent":101}}}"#
        #expect(throws: AIQuotaError.self) {
            try AIQuotaParser.parseOpenCodeGo(data: Data(outOfRange.utf8))
        }
    }

    @Test("Relay parsers handle NewAPI, OneAPI sentinel, Sub2API, and RelayGeneral")
    func relayParsers() throws {
        // NewAPI Token mode
        let newAPIJSON = """
        {
          "code": true,
          "data": {
            "object": "token_usage",
            "total_granted": 500000,
            "total_available": 250000,
            "total_used": 250000,
            "unlimited_quota": false,
            "expires_at": 1900000000,
            "user_quota": {"total_available": 12, "total_used": 8}
          }
        }
        """
        let newSnap = try AIQuotaParser.parseNewAPI(data: Data(newAPIJSON.utf8))
        #expect(newSnap.windows[0].remainingPercent == 50.0)
        #expect(newSnap.windows[0].resetAt == nil)
        #expect(newSnap.expiresAt == Date(timeIntervalSince1970: 1_900_000_000))
        #expect(newSnap.balances.count == 2)

        // NewAPI User mode with /api/status conversion
        let userSelf = #"{"success":true,"data":{"id":42,"quota":550000,"used_quota":1000000}}"#
        let statusCNY = #"{"success":true,"data":{"quota_per_unit":500000,"quota_display_type":"CNY","usd_exchange_rate":7}}"#
        let userSnap = try AIQuotaParser.parseNewAPIUser(
            userData: Data(userSelf.utf8),
            statusData: Data(statusCNY.utf8),
            expectedUserID: 42
        )
        #expect(userSnap.primaryBalance()?.compactRelayText == "7.7 CNY")

        // Mismatched user ID fails
        #expect(throws: AIQuotaError.self) {
            try AIQuotaParser.parseNewAPIUser(userData: Data(userSelf.utf8), statusData: nil, expectedUserID: 99)
        }

        // OneAPI normal + 100,000,000 sentinel
        let subNormal = #"{"object":"billing_subscription","hard_limit_usd":100}"#
        let usage = #"{"object":"list","total_usage":2500}"#
        let oneSnap = try AIQuotaParser.parseOneAPI(subscriptionData: Data(subNormal.utf8), usageData: Data(usage.utf8))
        #expect(oneSnap.windows[0].remainingPercent == 75.0)
        #expect(oneSnap.balances[0].remaining == 75.0)

        let subSentinel = #"{"object":"billing_subscription","hard_limit_usd":100000000}"#
        let sentinelSnap = try AIQuotaParser.parseOneAPI(subscriptionData: Data(subSentinel.utf8), usageData: Data(usage.utf8))
        #expect(sentinelSnap.windows.isEmpty)
        #expect(sentinelSnap.balances[0].remaining == nil)
        #expect(sentinelSnap.balances[0].unlimited == false)

        // Sub2API quota_limited
        let sub2JSON = """
        {
          "mode": "quota_limited",
          "isValid": true,
          "quota": {"limit": 10, "used": 2, "remaining": 8, "unit": "USD"},
          "rate_limits": [
            {"window": "5h", "limit": 5, "used": 1, "remaining": 4, "reset_at": "2030-01-01T00:00:00Z"},
            {"window": "1d", "limit": 20, "used": 0, "remaining": 20}
          ]
        }
        """
        let sub2Snap = try AIQuotaParser.parseSub2API(data: Data(sub2JSON.utf8))
        #expect(sub2Snap.windows.count == 3)
        #expect(sub2Snap.windows[1].remainingPercent == 80.0)
        #expect(sub2Snap.windows[1].resetAt != nil)

        // RelayGeneral
        let genJSON = #"{"is_active":true,"balance":1.1,"unit":"USD"}"#
        let genSnap = try AIQuotaParser.parseRelayGeneral(data: Data(genJSON.utf8))
        #expect(genSnap.primaryBalance()?.compactRelayText == "1.1 USD")
    }

    @Test("Relay URL validator enforces HTTPS, preserves tenant prefix, and rejects userinfo/query/fragment")
    func relayURLValidator() throws {
        #expect(try AIQuotaURLValidator.validateRelayBaseURL(" https://relay.example/tenant/v1/ ") == "https://relay.example/tenant/v1")
        #expect(AIQuotaURLValidator.relayEndpointURL(baseURL: "https://relay.example/tenant/v1", path: "/v1/usage") == "https://relay.example/tenant/v1/usage")

        for bad in [
            "http://relay.example",
            "http://localhost:8080",
            "https://user:pass@relay.example",
            "https://relay.example?key=secret",
            "https://relay.example/#frag",
            "https://relay.example\\evil",
            "https://exa mple.com",
            ""
        ] {
            #expect(throws: AIQuotaError.self) {
                try AIQuotaURLValidator.validateRelayBaseURL(bad)
            }
        }
    }

    @Test("Local CLI parsers decode Codex, Kimi, Kiro, and Claude Code JSON cleanly")
    func localCLIParsers() throws {
        // Codex
        let codexJSON = """
        {
          "plan_type": "plus",
          "rate_limit": {
            "primary_window": {"used_percent": 20, "limit_window_seconds": 18000, "reset_at": 1900000000},
            "secondary_window": {"used_percent": 50, "limit_window_seconds": 604800}
          }
        }
        """
        let codex = try AIQuotaParser.parseCodexUsage(data: Data(codexJSON.utf8))
        #expect(codex.planTitle == "plus")
        #expect(codex.windows[0].remainingPercent == 80.0)
        #expect(codex.windows[1].remainingPercent == 50.0)

        // Kimi
        let kimiJSON = """
        {
          "usages": {
            "limit_5h": {"used_ratio": 0.25, "reset_time": "2030-01-01T00:00:00Z"},
            "limit_7d": {"used_ratio": 0.5}
          }
        }
        """
        let kimi = try AIQuotaParser.parseKimiUsage(data: Data(kimiJSON.utf8))
        #expect(kimi.windows.count == 2)
        #expect(abs(kimi.windows[0].remainingPercent - 75.0) < 0.001)

        // Kiro auth & usage
        let kiroAuth = #"{"accessToken":"synthetic-kiro-token","profileArn":"arn:aws:codewhisperer:eu-central-1:123:profile/test"}"#
        let creds = try AIQuotaParser.parseKiroAuthFile(data: Data(kiroAuth.utf8))
        #expect(creds.region == "eu-central-1")
        #expect(creds.endpointURL == "https://q.eu-central-1.amazonaws.com/")

        let kiroUsageJSON = """
        {
          "userInfo": {"userId": "user-a"},
          "subscriptionInfo": {"subscriptionTitle": "KIRO PRO"},
          "usageBreakdownList": [
            {
              "resourceType": "CREDIT",
              "currentUsageWithPrecision": 130.5,
              "usageLimitWithPrecision": 1000.0,
              "currentOveragesWithPrecision": 30.5,
              "overageCapWithPrecision": 200.0,
              "nextDateReset": 1900000000.0,
              "freeTrialInfo": {"freeTrialStatus": "ACTIVE", "usageLimit": 500, "currentUsage": 100, "freeTrialExpiry": 4102444800.0}
            }
          ],
          "overageConfiguration": {"overageStatus": "ENABLED"}
        }
        """
        let kiro = try AIQuotaParser.parseKiroUsage(data: Data(kiroUsageJSON.utf8))
        #expect(kiro.planTitle == "KIRO PRO")
        #expect(kiro.windows[0].amountRemaining == 1300.0)
        #expect(kiro.windows[0].amountLimit == 1500.0)
        #expect(kiro.windows[1].amountRemaining == 169.5)
        #expect(throws: AIQuotaError.self) {
            try AIQuotaParser.parseKiroUsage(data: Data(kiroUsageJSON.utf8), expectedOwnerHash: "kiro-user:wrong")
        }

        // Claude Code local JSON
        let claudeMeta = #"{"oauthAccount":{"accountUuid":"user-1","organizationUuid":"org-1"}}"#
        let expectedHash = try #require(AIQuotaParser.claudeCodeIdentityHash(claudeJSONData: Data(claudeMeta.utf8)))
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let claudeUsage = """
        {
          "version": 1,
          "account": "user-1",
          "organization": "org-1",
          "at": 1799999900,
          "rate_limits": {
            "five_hour": {"used_percentage": 23.5, "resets_at": 1800003600},
            "seven_day": {"used_percentage": 41.2, "resets_at": 1799990000}
          }
        }
        """
        let claude = try AIQuotaParser.parseClaudeCodeUsage(
            data: Data(claudeUsage.utf8),
            expectedIdentityHash: expectedHash,
            now: now
        )
        #expect(claude.windows.count == 1) // seven_day expired and skipped
        #expect(claude.windows[0].remainingPercent == 76.5)

        #expect(throws: AIQuotaError.self) {
            try AIQuotaParser.parseClaudeCodeUsage(
                data: Data(claudeUsage.utf8),
                expectedIdentityHash: "code-different",
                now: now
            )
        }
    }

    @Test("InMemorySecretVault and cleanup journal protect active slots and abort when config is missing or corrupt")
    func vaultAndCleanupJournalSafety() throws {
        let slot1 = KeychainSlotGenerator.generateSlotHex()
        let slot2 = KeychainSlotGenerator.generateSlotHex()
        #expect(slot1.count == 48)
        #expect(slot1 != slot2)

        let vault = InMemorySecretVault()
        try vault.save(service: KeychainService.aiQuota, account: slot1, secret: "secret-1")
        try vault.save(service: KeychainService.aiQuota, account: slot2, secret: "secret-2")
        #expect(vault.load(service: KeychainService.aiQuota, account: slot1) == "secret-1")

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("daozai-cleanup-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let journalURL = tempDir.appendingPathComponent("ai-quota-vault-cleanup.json")
        let configURL = tempDir.appendingPathComponent("ai-quota.json")

        try AIQuotaVaultCleanupJournal.queueCleanup(slot: slot1, journalURL: journalURL)
        try AIQuotaVaultCleanupJournal.queueCleanup(slot: slot2, journalURL: journalURL)

        // 1. Missing ai-quota.json MUST abort cleanup without deleting any slot
        #expect(throws: AIQuotaError.self) {
            try AIQuotaVaultCleanupJournal.cleanupPending(
                accountsConfigURL: configURL,
                journalURL: journalURL,
                vault: vault
            )
        }
        #expect(vault.load(service: KeychainService.aiQuota, account: slot1) == "secret-1")
        #expect(vault.load(service: KeychainService.aiQuota, account: slot2) == "secret-2")

        // 2. Corrupt / unknown provider ai-quota.json MUST abort cleanup
        try Data(#"{"accounts":[{"id":"a","provider":"futureUnknown","alias":"x","source":"cn","keychainSlot":"\#(slot2)"}]}"#.utf8)
            .write(to: configURL)
        #expect(throws: AIQuotaError.self) {
            try AIQuotaVaultCleanupJournal.cleanupPending(
                accountsConfigURL: configURL,
                journalURL: journalURL,
                vault: vault
            )
        }
        #expect(vault.load(service: KeychainService.aiQuota, account: slot1) == "secret-1")

        // 3. Valid ai-quota.json keeps slot2 (persisted) and cleans slot1 (orphan)
        let validConfig = AIQuotaStoreConfig(
            selectedAccountID: "acct-2",
            accounts: [
                AIQuotaAccount(id: "acct-2", provider: .deepseek, alias: "DS", source: "", keychainSlot: slot2)
            ]
        )
        let encoded = try JSONEncoder().encode(validConfig)
        try encoded.write(to: configURL)

        let res = try AIQuotaVaultCleanupJournal.cleanupPending(
            accountsConfigURL: configURL,
            journalURL: journalURL,
            vault: vault
        )
        #expect(res.deletedSlots == [slot1])
        #expect(vault.load(service: KeychainService.aiQuota, account: slot1) == nil)
        #expect(vault.load(service: KeychainService.aiQuota, account: slot2) == "secret-2")
    }
}
