import XCTest
@testable import moss

final class VoiceSynthesisServiceTests: XCTestCase {

    // MARK: - extractNextSentence

    func testExtractChineseSentence() {
        let (sentence, remainder) = VoiceSynthesisService.extractNextSentence(from: "今天天气不错。明天也不错。")!
        XCTAssertEqual(sentence, "今天天气不错。")
        XCTAssertEqual(remainder, "明天也不错。")
    }

    func testExtractEnglishSentenceBeforeSpace() {
        let (sentence, remainder) = VoiceSynthesisService.extractNextSentence(from: "Hello world. How are you?")!
        XCTAssertEqual(sentence, "Hello world.")
        XCTAssertEqual(remainder, "How are you?")
    }

    func testExtractOnNewline() {
        let (sentence, remainder) = VoiceSynthesisService.extractNextSentence(from: "第一行\n第二行。")!
        XCTAssertEqual(sentence, "第一行\n")
        XCTAssertEqual(remainder, "第二行。")
    }

    func testNoSentenceBoundaryReturnsNil() {
        let result = VoiceSynthesisService.extractNextSentence(from: "还没说完")
        XCTAssertNil(result)
    }

    func testEnglishPeriodWithoutSpaceNotSplit() {
        // "3.14" — no space after period, should not split
        let result = VoiceSynthesisService.extractNextSentence(from: "Pi is 3.14 approximately")
        XCTAssertNil(result)
    }

    func testMixedChineseEnglish() {
        let (sentence, remainder) = VoiceSynthesisService.extractNextSentence(
            from: "今天有个 meeting，大概 3 点开始。明天再说。"
        )!
        XCTAssertEqual(sentence, "今天有个 meeting，大概 3 点开始。")
        XCTAssertEqual(remainder, "明天再说。")
    }

    func testDrainMultipleSentences() {
        var buffer = "第一句。第二句！第三句？未完"
        var extracted: [String] = []
        while let (sentence, remainder) = VoiceSynthesisService.extractNextSentence(from: buffer) {
            extracted.append(sentence)
            buffer = remainder
        }
        XCTAssertEqual(extracted, ["第一句。", "第二句！", "第三句？"])
        XCTAssertEqual(buffer, "未完")
    }

    func testEmptyStringReturnsNil() {
        XCTAssertNil(VoiceSynthesisService.extractNextSentence(from: ""))
    }

    func testWhitespaceOnlyAfterBoundarySkipped() {
        let (_, remainder) = VoiceSynthesisService.extractNextSentence(from: "Done.   Next sentence.")!
        XCTAssertEqual(remainder, "Next sentence.")
    }

    // MARK: - prepareForSpeech

    func testPrepareForSpeechNormalizesBookTitleMarks() {
        let prepared = VoiceSynthesisService.prepareForSpeech("正在为你播放《稻香》周杰伦")
        XCTAssertEqual(prepared, "正在为你播放「稻香」周杰伦")
    }

    func testPrepareForSpeechKeepsMixedLanguageSentenceComplete() {
        let text = "你大概是想问“fuck my life”——意思是“我他妈的人生真烂/倒霉死了”，通常是自嘲啦。"
        let prepared = VoiceSynthesisService.prepareForSpeech(text)
        XCTAssertEqual(prepared, text)
    }
}
