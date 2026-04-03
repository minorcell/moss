import Foundation

struct ResponsesAPIRequest: Encodable, Sendable {
    let model: String
    let input: String
    let stream: Bool?

    init(model: String, input: String, stream: Bool? = nil) {
        self.model = model
        self.input = input
        self.stream = stream
    }
}

struct ResponsesAPIResponse: Decodable, Sendable {
    let outputText: String?
    let output: [ResponsesOutputItem]?

    enum CodingKeys: String, CodingKey {
        case outputText = "output_text"
        case output
    }

    var extractedText: String? {
        if let outputText, let outputText = outputText.trimmedNonEmpty {
            return outputText
        }

        let fragments = output?
            .flatMap { $0.content ?? [] }
            .compactMap(\.text)
            .compactMap(\.trimmedNonEmpty)

        guard let fragments, fragments.isEmpty == false else {
            return nil
        }

        return fragments.joined(separator: "\n").trimmedNonEmpty
    }
}

struct ResponsesOutputItem: Decodable, Sendable {
    let content: [ResponsesOutputContent]?
}

struct ResponsesOutputContent: Decodable, Sendable {
    let text: String?
}
