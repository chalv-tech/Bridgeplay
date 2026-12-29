import Foundation

// Each import gets its own writable directory outside Steam, prefixes and app updates.
// The launcher owns its updates. Only switch to a new build after validating the copy.
struct ArcaneMP: Sendable {
    static let appID = "990080"
    static let guide = URL(string: "https://docs.arcane.mp/guides/hosting-a-server/player-guide/")!
    static let required = ["ArcaneMPLauncher.exe", "ArcaneMPClient.dll", "MafiaHubUpdater.exe",
                           "cef_subprocess.exe", "fw_steam_api64.dll", "libcef.dll"]

    var root = SupportPaths.applicationSupport.appending(path: "ArcaneMP/Bridgeplay")
    private var record: URL { root.appending(path: "active") }

    enum Failure: LocalizedError {
        case invalid, missing(String), busy, settings

        var errorDescription: String? {
            switch self {
            case .invalid: String(localized: "Choose the official ArcaneMP ZIP or its extracted client folder.")
            case .missing(let name): String(localized: "Missing or invalid client file: \(name)")
            case .busy: String(localized: "Quit Hogwarts Legacy and ArcaneMP first.")
            case .settings: String(localized: "Play single player, save your graphics settings and quit the game first.")
            }
        }
    }

    static func playURL(multiplayer: Bool) -> URL {
        let mode = multiplayer ? "arcanemp" : "singleplayer"
        return URL(string: "steam://run/\(appID)//-bridgeplay-\(mode)/")!
    }

    var client: URL? {
        guard let name = GamesLibrary.firstLine(record), UUID(uuidString: name)?.uuidString == name else { return nil }
        return root.appending(path: name)
    }

    func validate(_ directory: URL) throws {
        guard try directory.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true,
              FileManager.default.isWritableFile(atPath: directory.path(percentEncoded: false)) else { throw Failure.invalid }
        for name in Self.required {
            let file = directory.appending(path: name)
            let info = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard info?.isRegularFile == true, info?.isSymbolicLink != true,
                  let arch = PrefixStore.peArch(at: file),
                  arch == .x86_64 || (name == "MafiaHubUpdater.exe" && arch == .i386)
            else { throw Failure.missing(name) }
        }
    }

    private func stagedClient(in stage: URL) throws -> URL {
        let files = FileManager.default
        guard let entries = files.enumerator(at: stage, includingPropertiesForKeys: [.isSymbolicLinkKey]) else {
            throw Failure.invalid
        }
        var found: URL?
        for case let file as URL in entries {
            guard try file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else { throw Failure.invalid }
            if file.lastPathComponent == "ArcaneMPLauncher.exe" {
                guard found == nil else { throw Failure.invalid }
                found = file.deletingLastPathComponent()
            }
        }
        guard let found else { throw Failure.invalid }
        return found
    }

    @discardableResult
    func install(_ source: URL, for prefix: WinePrefix) throws -> URL {
        let files = FileManager.default
        guard prefix.appID == Self.appID, let claim = PrefixStore.claim(prefix) else { throw Failure.busy }
        defer { claim.release() }
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        let stage = root.appending(path: ".import-\(UUID().uuidString)")
        defer { try? files.removeItem(at: stage) }
        if try source.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
            guard !root.resolvingSymlinksInPath().path.hasPrefix(source.resolvingSymlinksInPath().path + "/"),
                  source.resolvingSymlinksInPath() != root.resolvingSymlinksInPath() else { throw Failure.invalid }
            try validate(source)
            try files.copyItem(at: source, to: stage)
        } else {
            guard source.pathExtension.lowercased() == "zip" else { throw Failure.invalid }
            try files.createDirectory(at: stage, withIntermediateDirectories: false)
            // bsdtar's default traversal and symlink protections stay enabled.
            try Shell.check("/usr/bin/tar", ["-xkf", source.path(percentEncoded: false), "--no-same-owner",
                "--no-same-permissions", "-C", stage.path(percentEncoded: false)], timeout: .seconds(180))
        }
        let copy = try stagedClient(in: stage)
        try validate(copy)
        let name = UUID().uuidString
        let destination = root.appending(path: name)
        try files.moveItem(at: copy, to: destination)
        try Data((name + "\n").utf8).write(to: record, options: .atomic)
        return destination
    }
}
