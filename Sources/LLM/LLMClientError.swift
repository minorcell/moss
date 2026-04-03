import Foundation

enum LLMClientError: LocalizedError {
    case invalidResponse
    case nonSuccessfulHTTPStatus(Int, String)
    case emptyModelResponse

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            "The model service returned an unrecognized response."
        case let .nonSuccessfulHTTPStatus(code, message):
            if message.trimmedNonEmpty == nil {
                "The model service returned HTTP status \(code)."
            } else {
                "The model service returned HTTP status \(code): \(message)."
            }
        case .emptyModelResponse:
            "The model service returned no usable text."
        }
    }
}
