import XCTest
@testable import NotchAgent

final class ChatCompletionsResponseTests: XCTestCase {
    func testExtractedTextHandlesPlainStringContent() throws {
        let payload = #"{"choices":[{"message":{"content":"hello"}}]}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(ChatCompletionsResponse.self, from: payload)
        XCTAssertEqual(decoded.extractedText, "hello")
    }

    func testExtractedTextHandlesArrayContent() throws {
        let payload = #"{"choices":[{"message":{"content":[{"type":"text","text":"part A"},{"type":"text","text":"part B"}]}}]}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(ChatCompletionsResponse.self, from: payload)
        XCTAssertEqual(decoded.extractedText, "part A\npart B")
    }
}
