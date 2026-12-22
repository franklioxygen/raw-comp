import Foundation

/// Two versions of one photo that ship with the app, for trying it without files of your own.
enum SampleImages {
    static let fileNames = ["Red Boat - Original.jpg", "Red Boat - Compressed.jpg"]

    static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "RawComp/Samples", directoryHint: .isDirectory)
    }

    /// Copies the samples out of the app and returns the copies. Workspaces and sessions remember
    /// absolute paths, and paths inside the app stop working as soon as the app is moved.
    static func install(in directory: URL = defaultDirectory) throws -> [URL] {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        return try fileNames.map { name in
            guard let source = Bundle.module.url(forResource: name, withExtension: nil) else {
                throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: name])
            }

            let copy = directory.appending(path: name, directoryHint: .notDirectory)
            // Also replaces a copy that is damaged or from an older version.
            if !fileManager.contentsEqual(atPath: source.path, andPath: copy.path) {
                try Data(contentsOf: source).write(to: copy, options: .atomic)
            }
            return copy
        }
    }
}
