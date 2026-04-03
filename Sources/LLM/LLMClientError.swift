import Foundation

enum LLMClientError: LocalizedError {
    case invalidResponse
    case nonSuccessfulHTTPStatus(Int, String)
    case emptyModelResponse

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            "模型服务返回了无法识别的响应。"
        case let .nonSuccessfulHTTPStatus(code, message):
            if message.trimmedNonEmpty == nil {
                "模型服务返回错误状态码：\(code)。"
            } else {
                "模型服务返回错误状态码：\(code)，信息：\(message)。"
            }
        case .emptyModelResponse:
            "模型服务没有返回可用文本。"
        }
    }
}
