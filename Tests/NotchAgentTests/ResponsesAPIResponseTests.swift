import XCTest
@testable import NotchAgent

final class ResponsesAPIResponseTests: XCTestCase {
    func testExtractedTextUsesOutputText() throws {
        let payload = #"{"output_text":"hello"}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(ResponsesAPIResponse.self, from: payload)
        XCTAssertEqual(decoded.extractedText, "hello")
    }

    func testExtractedTextFallsBackToOutputContent() throws {
        let payload = #"{"output":[{"content":[{"text":"line 1"},{"text":"line 2"}]}]}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(ResponsesAPIResponse.self, from: payload)
        XCTAssertEqual(decoded.extractedText, "line 1\nline 2")
    }
}
