import XCTest
@testable import moss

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
            ],
            tools: [
                ChatCompletionsToolDefinitionRequest(
                    name: "list_today_schedule",
                    description: "Read today's schedule",
                    parameters: .object([
                        "type": .string("object"),
                        "properties": .object([:]),
                    ])
                ),
            ]
        )

        let encoded = try JSONEncoder().encode(request)
        let object = try JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        let messages = object?["messages"] as? [[String: String]]
        let tools = object?["tools"] as? [[String: Any]]

        XCTAssertEqual(object?["model"] as? String, "gpt-5.4-mini")
        XCTAssertEqual(messages?.first?["role"], "user")
        XCTAssertEqual(messages?.first?["content"], "hello")
        XCTAssertEqual(tools?.first?["type"] as? String, "function")
    }
}
