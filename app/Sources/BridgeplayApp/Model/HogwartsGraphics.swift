import Foundation

// Edit only keys the installed game actually wrote. Keep controls, accessibility,
// language, display mode and the user's upscaler selection.
enum HogwartsGraphics {
    private static let settings = [
        "[/script/phoenix.phoenixgamesettings]": [
            "frameratelimit": "60.000000", "nvidiaframegeneration": "False"
        ],
        "[raytracing]": ["r.raytracing.enableingame": "False"],
        "[scalabilitygroups]": [
            "sg.resolutionquality": "80.000000", "sg.viewdistancequality": "1",
            "sg.antialiasingquality": "1", "sg.shadowquality": "0", "sg.postprocessquality": "1",
            "sg.texturequality": "1", "sg.effectsquality": "1", "sg.foliagequality": "1",
            "sg.shadingquality": "1", "sg.volumetricsquality": "0", "sg.skyquality": "1",
            "sg.populationquality": "0", "sg.raytracingquality": "0"
        ]
    ]

    static func tuned(_ input: String) throws -> String {
        var section = ""
        var matched = false
        var output = ""
        let newline = input.contains("\r\n") ? "\r\n" : "\n"
        input.enumerateLines { line, _ in
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("[") { section = text.lowercased() }
            var value = line
            if let split = line.firstIndex(of: "="),
               let preset = settings[section]?[line[..<split].trimmingCharacters(in: .whitespaces).lowercased()] {
                value = String(line[...split]) + preset
                if section == "[scalabilitygroups]" { matched = true }
            }
            output += value + newline
        }
        guard matched else { throw ArcaneMP.Failure.settings }
        return output
    }

    // Store a fresh backup for each distinct edit. Never replace the original backup.
    static func apply(to prefix: WinePrefix) throws -> URL {
        guard prefix.appID == ArcaneMP.appID, let claim = PrefixStore.claim(prefix) else { throw ArcaneMP.Failure.busy }
        defer { claim.release() }
        let profile = prefix.pfx.appending(path: "drive_c/users/steamuser/AppData/Local/Hogwarts Legacy/Saved/Config")
        let file = profile.appending(path: "WindowsNoEditor/GameUserSettings.ini")
        let info = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard info?.isRegularFile == true, info?.isSymbolicLink == false, let size = info?.fileSize, size < 2_000_000,
              file.resolvingSymlinksInPath().path.hasPrefix(prefix.pfx.resolvingSymlinksInPath().path + "/"),
              let original = try? String(contentsOf: file, encoding: .utf8) else { throw ArcaneMP.Failure.settings }
        let result = try tuned(original)
        if result != original {
            let backup = file.appendingPathExtension("bridgeplay-\(UUID().uuidString).bak")
            try FileManager.default.copyItem(at: file, to: backup)
            try result.write(to: file, atomically: true, encoding: .utf8)
        }
        return file
    }
}
