import Foundation

struct TOMLConfigurationStore {
    private let fileManager = FileManager.default

    func loadOrCreate() throws -> MossConfiguration {
        try ensureBaseDirectory()

        let configURL = MossPaths.configurationFile
        if fileManager.fileExists(atPath: configURL.path()) == false {
            let configuration = MossConfiguration.default
            try save(configuration)
            return configuration
        }

        let content = try String(contentsOf: configURL, encoding: .utf8)
        if let parsed = parse(content) {
            return parsed
        }

        let fallback = MossConfiguration.default
        try save(fallback)
        return fallback
    }

    func save(_ configuration: MossConfiguration) throws {
        try ensureBaseDirectory()
        let content = serialize(configuration)
        try content.write(to: MossPaths.configurationFile, atomically: true, encoding: .utf8)
    }

    private func ensureBaseDirectory() throws {
        try fileManager.createDirectory(
            at: MossPaths.rootDirectory,
            withIntermediateDirectories: true
        )
    }

    private func parse(_ content: String) -> MossConfiguration? {
        var currentProviderID: String?
        var providers: [String: ProviderDraft] = [:]
        var compactStatus = CompactSystemStatusOption.defaultOption
        var compactSideWidth = Double(CompactNotchLayout.defaultSideWidth)
        var compactShowLeadingLogo = true
        var compactShowStatusIcon = false
        var activeProviderSectionID: String?

        for rawLine in content.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard line.isEmpty == false else { continue }
            if line.hasPrefix("#") { continue }

            if line.hasPrefix("[") && line.hasSuffix("]") {
                let section = line.dropFirst().dropLast()
                if section.hasPrefix("providers.") {
                    let providerID = String(section.dropFirst("providers.".count))
                    activeProviderSectionID = providerID
                    if providers[providerID] == nil {
                        providers[providerID] = ProviderDraft(id: providerID)
                    }
                } else {
                    activeProviderSectionID = nil
                }
                continue
            }

            let components = line.split(separator: "=", maxSplits: 1)
            guard components.count == 2 else { continue }

            let key = components[0].trimmingCharacters(in: .whitespacesAndNewlines)
            let value = unquote(components[1].trimmingCharacters(in: .whitespacesAndNewlines))

            if let providerID = activeProviderSectionID {
                var draft = providers[providerID] ?? ProviderDraft(id: providerID)
                switch key {
                case "name":
                    draft.name = value
                case "base_url":
                    draft.baseURL = value
                case "env_api_key":
                    draft.envAPIKey = value
                case "model_id":
                    draft.modelID = value
                default:
                    break
                }
                providers[providerID] = draft
            } else if key == "current_provider" {
                currentProviderID = value
            } else if key == "compact_status" {
                compactStatus = CompactSystemStatusOption(rawValue: value) ?? .defaultOption
            } else if key == "compact_side_width" {
                if let parsedWidth = parseDouble(value) {
                    compactSideWidth = CompactNotchLayout.clampedSideWidth(parsedWidth)
                }
            } else if key == "compact_show_leading_logo" {
                compactShowLeadingLogo = parseBoolean(value) ?? compactShowLeadingLogo
            } else if key == "compact_show_status_icon" {
                compactShowStatusIcon = parseBoolean(value) ?? compactShowStatusIcon
            }
        }

        let finalizedProviders = providers.compactMapValues { $0.finalized }

        guard finalizedProviders.isEmpty == false else { return nil }

        let resolvedCurrentProviderID: String
        if let currentProviderID,
           finalizedProviders[currentProviderID] != nil {
            resolvedCurrentProviderID = currentProviderID
        } else if let firstProviderID = finalizedProviders.keys.sorted().first {
            resolvedCurrentProviderID = firstProviderID
        } else {
            return nil
        }

        return MossConfiguration(
            currentProviderID: resolvedCurrentProviderID,
            providers: finalizedProviders,
            compactStatus: compactStatus,
            compactSideWidth: compactSideWidth,
            compactShowLeadingLogo: compactShowLeadingLogo,
            compactShowStatusIcon: compactShowStatusIcon
        )
    }

    private func serialize(_ configuration: MossConfiguration) -> String {
        var lines: [String] = []
        lines.append("current_provider = \"\(configuration.currentProviderID)\"")
        lines.append("compact_status = \"\(configuration.compactStatus.rawValue)\"")
        lines.append("compact_side_width = \(Int(configuration.compactSideWidth.rounded()))")
        lines.append("compact_show_leading_logo = \(configuration.compactShowLeadingLogo)")
        lines.append("compact_show_status_icon = \(configuration.compactShowStatusIcon)")

        for providerID in configuration.providers.keys.sorted() {
            guard let provider = configuration.providers[providerID] else { continue }
            lines.append("")
            lines.append("[providers.\(providerID)]")
            lines.append("name = \"\(escape(provider.name))\"")
            lines.append("base_url = \"\(escape(provider.baseURL))\"")
            lines.append("env_api_key = \"\(escape(provider.envAPIKey))\"")
            lines.append("model_id = \"\(escape(provider.modelID))\"")
        }

        return lines.joined(separator: "\n") + "\n"
    }

    private func unquote(_ value: String) -> String {
        guard value.hasPrefix("\"") && value.hasSuffix("\"") else {
            return value
        }

        return String(value.dropFirst().dropLast())
    }

    private func escape(_ value: String) -> String {
        value.replacing("\\", with: "\\\\").replacing("\"", with: "\\\"")
    }

    private func parseBoolean(_ value: String) -> Bool? {
        switch value.lowercased() {
        case "true":
            return true
        case "false":
            return false
        default:
            return nil
        }
    }

    private func parseDouble(_ value: String) -> Double? {
        Double(value.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

private struct ProviderDraft {
    let id: String
    var name: String?
    var baseURL: String?
    var envAPIKey: String?
    var modelID: String?

    var finalized: ProviderConfiguration? {
        guard let name,
              let baseURL,
              let envAPIKey,
              let modelID else {
            return nil
        }

        return ProviderConfiguration(
            id: id,
            name: name,
            baseURL: baseURL,
            envAPIKey: envAPIKey,
            modelID: modelID
        )
    }
}
