import Foundation

enum MossPaths {
    static var rootDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: ".moss")
    }

    static var databaseFile: URL {
        rootDirectory.appending(path: "storage.sqlite3")
    }
}
