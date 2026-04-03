import Foundation

enum MossPaths {
    static var rootDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: ".moss")
    }

    static var sessionsDirectory: URL {
        rootDirectory.appending(path: "sessions")
    }

    static var configurationFile: URL {
        rootDirectory.appending(path: "config.toml")
    }
}
