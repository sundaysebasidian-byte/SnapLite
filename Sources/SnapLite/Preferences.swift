import Foundation

final class Preferences {
    private let defaults = UserDefaults.standard
    private let welcomeKey = "SnapLite.hasShownWelcome"

    var hasShownWelcome: Bool {
        get { defaults.bool(forKey: welcomeKey) }
        set { defaults.set(newValue, forKey: welcomeKey) }
    }

    var saveDirectory: URL {
        let directory = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0].appendingPathComponent("SnapLite", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    var lastCaptureURL: URL? {
        let url = saveDirectory.appendingPathComponent("last.png")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    var videoDirectory: URL {
        let directory = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0].appendingPathComponent("SnapLite", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
