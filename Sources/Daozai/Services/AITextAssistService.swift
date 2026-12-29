import Foundation
import DaozaiCore

private final class AITextRedirectBlocker: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

public enum AITextAssistError: Error, LocalizedError, Sendable {
    case noCompatibleAccount
    case missingSecret
    case requestFailed(String)
    case emptyResponse

    public var errorDescription: String? {
        switch self {
        case .noCompatibleAccount:
            return "请先在「设置 → AI 额度」添加 DeepSeek 或 HTTPS 中转站账号"
        case .missingSecret:
            return "未能在系统钥匙串中读取该账号的 API Key"
        case .requestFailed(let msg):
            return msg
        case .emptyResponse:
            return "模型未返回有效文本"
        }
    }
}

/// Opt-in, explicitly user-confirmed text translation & polishing client reusing Keychain API keys.
/// Strictly HTTPS, zero cookies, redirect-blocking, 1 MiB response cap.
public enum AITextAssistService {
    private static let maxBytes = 1_048_576
    private static let delegate = AITextRedirectBlocker()
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 25
        return URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
    }()

    public static func run(
        text: String,
        mode: AITextAssistMode,
        endpoint: AITextAssistEndpoint,
        vault: SecretVault = KeychainSecretVault.shared
    ) async throws -> String {
        guard let apiKey = vault.load(service: KeychainService.aiQuota, account: endpoint.keychainSlot),
              !apiKey.isEmpty
        else {
            throw AITextAssistError.missingSecret
        }

        let body = try AITextAssistPlanner.buildRequestBody(text: text, mode: mode, model: endpoint.modelName)
        var req = URLRequest(url: endpoint.chatCompletionsURL, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.httpBody = body
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let bytesStream: URLSession.AsyncBytes
        let response: URLResponse
        do {
            (bytesStream, response) = try await session.bytes(for: req)
        } catch {
            throw AITextAssistError.requestFailed("网络请求失败：\(error.localizedDescription)")
        }

        guard let http = response as? HTTPURLResponse else {
            throw AITextAssistError.requestFailed("服务端返回了无效响应")
        }
        guard (200...299).contains(http.statusCode) else {
            throw AITextAssistError.requestFailed("接口返回 HTTP \(http.statusCode)，请检查账号余额或模型配置")
        }

        var data = Data()
        for try await byte in bytesStream {
            if data.count >= maxBytes {
                throw AITextAssistError.requestFailed("响应超过体积上限")
            }
            data.append(byte)
        }

        guard let output = AITextAssistPlanner.parseCompletionResponse(data) else {
            throw AITextAssistError.emptyResponse
        }
        return output
    }
}
