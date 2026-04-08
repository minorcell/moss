import XCTest
@testable import moss

final class StreamingModelsTests: XCTestCase {
    func testResponsesStreamEventDecodesDelta() throws {
        let payload = #"{"type":"response.output_text.delta","delta":"Hello"}"#.data(using: .utf8)!
        let event = try JSONDecoder().decode(ResponsesStreamEvent.self, from: payload)

        XCTAssertEqual(event.type, "response.output_text.delta")
        XCTAssertEqual(event.delta, "Hello")
    }

    func testChatCompletionsStreamChunkDecodesPlainTextDelta() throws {
        let payload = #"{"choices":[{"delta":{"content":"Hi"}}]}"#.data(using: .utf8)!
        let chunk = try JSONDecoder().decode(ChatCompletionsStreamChunk.self, from: payload)
        let text = chunk.choices.first?.delta.content?.textValue

        XCTAssertEqual(text, "Hi")
    }

    func testResponsesStreamEventDecodesToolAndStatusFields() throws {
        let payload = #"{"type":"response.tool_call","status":"running","tool_name":"create_reminder","arguments":{"title":"submit report"}}"#.data(using: .utf8)!
        let event = try JSONDecoder().decode(ResponsesStreamEvent.self, from: payload)

        XCTAssertEqual(event.status, "running")
        XCTAssertEqual(event.toolName, "create_reminder")
        XCTAssertEqual(event.arguments, #"{"title":"submit report"}"#)
    }
}
