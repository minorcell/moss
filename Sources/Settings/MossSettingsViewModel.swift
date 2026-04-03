import AppKit
import Foundation
import Observation

struct EditableProvider: Identifiable, Hashable {
    let id: String
    var name: String
    var baseURL: String
    var envAPIKey: String
    var modelID: String

    var displayName: String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName.isEmpty ? "Untitled Provider" : trimmedName
    }
}

struct SessionFileRecord: Identifiable, Hashable {
    let url: URL
    let fileName: String
    let byteCount: Int64
    let modifiedAt: Date?
    let lineCount: Int

    var id: String {
        url.path()
    }

    var modifiedLabel: String {
        guard let modifiedAt else {
            return "Unknown date"
        }

        return modifiedAt.formatted(date: .abbreviated, time: .shortened)
    }

    var detailsLabel: String {
        let byteCountFormatter = ByteCountFormatStyle(style: .file)
        return "\(lineCount) events · \(byteCountFormatter.format(byteCount))"
    }
}

enum SettingsOperationStatus {
    case idle
    case success
    case error

    var symbolName: String {
        switch self {
        case .idle:
            return "circle.fill"
        case .success:
            return "checkmark.circle.fill"
        case .error:
            return "exclamationmark.triangle.fill"
        }
    }

    var opacity: Double {
        switch self {
        case .idle:
            return 0.34
        case .success:
            return 0.9
        case .error:
            return 0.92
        }
    }
}

@MainActor
@Observable
final class MossSettingsViewModel {
    enum Section: String, CaseIterable, Identifiable {
        case provider = "Provider"
        case appearance = "Appearance"
        case sessions = "Sessions"

        var id: String {
            rawValue
        }
    }

    var selectedSection: Section = .provider

    var providers: [EditableProvider] = []
    var selectedProviderID = ""
    var currentProviderID = ""

    var providerName = ""
    var baseURL = ""
    var envAPIKey = ""
    var modelID = ""
    var compactStatusOption: CompactSystemStatusOption = .defaultOption
    var compactSideWidth = Double(CompactNotchLayout.defaultSideWidth)
    var compactShowLeadingLogo = true
    var compactShowStatusIcon = false

    var operationStatus: SettingsOperationStatus = .idle
    var operationHint = "No recent changes."
    var sessionFiles: [SessionFileRecord] = []

    private let configurationStore: TOMLConfigurationStore
    private let fileManager = FileManager.default
    private let onConfigurationSaved: () -> Void

    init(
        configurationStore: TOMLConfigurationStore = .init(),
        onConfigurationSaved: @escaping () -> Void = {}
    ) {
        self.configurationStore = configurationStore
        self.onConfigurationSaved = onConfigurationSaved
        reloadAll()
    }

    var canRemoveProvider: Bool {
        providers.count > 1 && selectedProvider != nil
    }

    var selectedProvider: EditableProvider? {
        providers.first(where: { $0.id == selectedProviderID })
    }

    var isSelectedProviderCurrent: Bool {
        selectedProviderID == currentProviderID && selectedProviderID.isEmpty == false
    }

    var saveButtonSymbolName: String {
        switch operationStatus {
        case .idle:
            return "square.and.arrow.down"
        case .success:
            return "checkmark.circle.fill"
        case .error:
            return "exclamationmark.triangle.fill"
        }
    }

    func reloadAll() {
        loadConfiguration()
        reloadSessions()
        operationStatus = .idle
        operationHint = "Settings loaded."
    }

    func selectProvider(_ providerID: String) {
        persistSelectionEdits()
        selectedProviderID = providerID
        loadSelectedProviderIntoForm()
        operationStatus = .idle
        operationHint = "Editing \(selectedProvider?.displayName ?? "provider")."
    }

    func addProvider() {
        persistSelectionEdits()

        let seedName = "Provider \(providers.count + 1)"
        let providerID = makeUniqueProviderID(from: seedName)
        let provider = EditableProvider(
            id: providerID,
            name: seedName,
            baseURL: "https://api.example.com/v1",
            envAPIKey: "OPENAI_API_KEY",
            modelID: "gpt-5.4-mini"
        )

        providers.append(provider)
        selectedProviderID = providerID
        if currentProviderID.trimmedNonEmpty == nil {
            currentProviderID = providerID
        }

        loadSelectedProviderIntoForm()
        operationStatus = .success
        operationHint = "Provider added."
    }

    func removeSelectedProvider() {
        guard canRemoveProvider else {
            setError("At least one provider is required.")
            return
        }

        guard let index = providers.firstIndex(where: { $0.id == selectedProviderID }) else {
            setError("Select a provider first.")
            return
        }

        let removed = providers.remove(at: index)
        if currentProviderID == removed.id {
            currentProviderID = providers.first?.id ?? ""
        }

        selectedProviderID = providers.first?.id ?? ""
        loadSelectedProviderIntoForm()
        operationStatus = .success
        operationHint = "Provider removed."
    }

    func setSelectedAsCurrentProvider() {
        guard selectedProvider != nil else {
            setError("Select a provider first.")
            return
        }

        currentProviderID = selectedProviderID
        operationStatus = .success
        operationHint = "Current provider updated."
    }

    func saveConfiguration() {
        persistSelectionEdits()

        guard providers.isEmpty == false else {
            setError("At least one provider is required.")
            return
        }

        for provider in providers {
            if provider.name.trimmedNonEmpty == nil ||
                provider.baseURL.trimmedNonEmpty == nil ||
                provider.envAPIKey.trimmedNonEmpty == nil ||
                provider.modelID.trimmedNonEmpty == nil {
                setError("All fields must be filled for every provider.")
                return
            }
        }

        let resolvedCurrentProviderID: String
        if providers.contains(where: { $0.id == currentProviderID }) {
            resolvedCurrentProviderID = currentProviderID
        } else if let firstProviderID = providers.first?.id {
            resolvedCurrentProviderID = firstProviderID
            currentProviderID = firstProviderID
        } else {
            setError("At least one provider is required.")
            return
        }

        let providerMap = Dictionary(
            uniqueKeysWithValues: providers.map { provider in
                (
                    provider.id,
                    ProviderConfiguration(
                        id: provider.id,
                        name: provider.name.trimmingCharacters(in: .whitespacesAndNewlines),
                        baseURL: provider.baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
                        envAPIKey: provider.envAPIKey.trimmingCharacters(in: .whitespacesAndNewlines),
                        modelID: provider.modelID.trimmingCharacters(in: .whitespacesAndNewlines)
                    )
                )
            }
        )

        let configuration = MossConfiguration(
            currentProviderID: resolvedCurrentProviderID,
            providers: providerMap,
            compactStatus: compactStatusOption,
            compactSideWidth: CompactNotchLayout.clampedSideWidth(compactSideWidth),
            compactShowLeadingLogo: compactShowLeadingLogo,
            compactShowStatusIcon: compactShowStatusIcon
        )

        do {
            try configurationStore.save(configuration)
            operationStatus = .success
            operationHint = "Configuration saved."
            onConfigurationSaved()
        } catch {
            setError("Failed to save configuration.")
        }
    }

    func reloadSessions() {
        do {
            try fileManager.createDirectory(
                at: MossPaths.sessionsDirectory,
                withIntermediateDirectories: true
            )
            let urls = try fileManager.contentsOfDirectory(
                at: MossPaths.sessionsDirectory,
                includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey],
                options: [.skipsHiddenFiles]
            )

            sessionFiles = urls
                .filter { $0.pathExtension.lowercased() == "jsonl" }
                .compactMap(makeSessionFileRecord(url:))
                .sorted(by: { $0.fileName > $1.fileName })

            operationStatus = .success
            operationHint = "Session files refreshed."
        } catch {
            sessionFiles = []
            setError("Failed to load session files.")
        }
    }

    func deleteSession(_ record: SessionFileRecord) {
        do {
            try fileManager.removeItem(at: record.url)
            operationStatus = .success
            operationHint = "Session deleted."
            reloadSessions()
        } catch {
            setError("Failed to delete session file.")
        }
    }

    func deleteAllSessions() {
        do {
            for record in sessionFiles {
                try fileManager.removeItem(at: record.url)
            }
            operationStatus = .success
            operationHint = "All sessions deleted."
            reloadSessions()
        } catch {
            setError("Failed to delete all sessions.")
        }
    }

    func revealSessionsInFinder() {
        do {
            try fileManager.createDirectory(
                at: MossPaths.sessionsDirectory,
                withIntermediateDirectories: true
            )
            NSWorkspace.shared.activateFileViewerSelecting([MossPaths.sessionsDirectory])
            operationStatus = .success
            operationHint = "Sessions folder revealed in Finder."
        } catch {
            setError("Failed to reveal sessions folder.")
        }
    }

    private func loadConfiguration() {
        do {
            let configuration = try configurationStore.loadOrCreate()
            let loadedProviders = configuration.providers.values
                .map {
                    EditableProvider(
                        id: $0.id,
                        name: $0.name,
                        baseURL: $0.baseURL,
                        envAPIKey: $0.envAPIKey,
                        modelID: $0.modelID
                    )
                }
                .sorted(by: { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending })

            providers = loadedProviders
            currentProviderID = configuration.currentProviderID
            compactStatusOption = configuration.compactStatus
            compactSideWidth = CompactNotchLayout.clampedSideWidth(configuration.compactSideWidth)
            compactShowLeadingLogo = configuration.compactShowLeadingLogo
            compactShowStatusIcon = configuration.compactShowStatusIcon

            if providers.contains(where: { $0.id == currentProviderID }) {
                selectedProviderID = currentProviderID
            } else {
                selectedProviderID = providers.first?.id ?? ""
                currentProviderID = selectedProviderID
            }
            loadSelectedProviderIntoForm()
        } catch {
            providers = []
            selectedProviderID = ""
            currentProviderID = ""
            providerName = ""
            baseURL = ""
            envAPIKey = ""
            modelID = ""
            compactStatusOption = .defaultOption
            compactSideWidth = Double(CompactNotchLayout.defaultSideWidth)
            compactShowLeadingLogo = true
            compactShowStatusIcon = false
            setError("Failed to load configuration.")
        }
    }

    private func loadSelectedProviderIntoForm() {
        guard let selectedProvider else {
            providerName = ""
            baseURL = ""
            envAPIKey = ""
            modelID = ""
            return
        }

        providerName = selectedProvider.name
        baseURL = selectedProvider.baseURL
        envAPIKey = selectedProvider.envAPIKey
        modelID = selectedProvider.modelID
    }

    private func persistSelectionEdits() {
        guard let selectedIndex = providers.firstIndex(where: { $0.id == selectedProviderID }) else {
            return
        }

        providers[selectedIndex].name = providerName
        providers[selectedIndex].baseURL = baseURL
        providers[selectedIndex].envAPIKey = envAPIKey
        providers[selectedIndex].modelID = modelID
    }

    private func makeUniqueProviderID(from rawName: String) -> String {
        let lowercased = rawName.lowercased()
        let slug = lowercased
            .replacingOccurrences(of: #"[^a-z0-9]+"#, with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))

        let base = slug.trimmedNonEmpty ?? "provider"
        var candidate = base
        var suffix = 2

        while providers.contains(where: { $0.id == candidate }) {
            candidate = "\(base)-\(suffix)"
            suffix += 1
        }

        return candidate
    }

    private func setError(_ hint: String) {
        operationStatus = .error
        operationHint = hint
    }

    private func makeSessionFileRecord(url: URL) -> SessionFileRecord? {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey])
        guard values?.isRegularFile == true else { return nil }

        let fileName = url.lastPathComponent
        let byteCount = Int64(values?.fileSize ?? 0)
        let modifiedAt = values?.contentModificationDate
        let lineCount = loadLineCount(url: url)

        return SessionFileRecord(
            url: url,
            fileName: fileName,
            byteCount: byteCount,
            modifiedAt: modifiedAt,
            lineCount: lineCount
        )
    }

    private func loadLineCount(url: URL) -> Int {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else {
            return 0
        }

        return content.split(whereSeparator: \.isNewline).count
    }
}
