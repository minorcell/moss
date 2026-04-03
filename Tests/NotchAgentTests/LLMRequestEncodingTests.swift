import XCTest
@testable import NotchAgent

final class LLMRequestEncodingTests: XCTestCase {
    func testResponsesAPIRequestEncoding() throws {
        let request = ResponsesAPIRequest(model: "gpt-5.4-mini", input: "hi")
        let encoded = try JSONEncoder().encode(request)
        let object = try JSONSerialization.jsonObject(with: encoded) as? [String: String]

        XCTAssertEqual(object?["model"], "gpt-5.4-mini")
        XCTAssertEqual(object?["input"], "hi")
    }

    func testChatCompletionsRequestEncoding() throws {
        let request = ChatCompletionsRequest(
            model: "gpt-5.4-mini",
            messages: [
                ChatCompletionsMessageRequest(role: "user", content: "hello"),
            ]
        )

        let encoded = try JSONEncoder().encode(request)
        let object = try JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        let messages = object?["messages"] as? [[String: String]]

        XCTAssertEqual(object?["model"] as? String, "gpt-5.4-mini")
        XCTAssertEqual(messages?.first?["role"], "user")
        XCTAssertEqual(messages?.first?["content"], "hello")
    }
}
