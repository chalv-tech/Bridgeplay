import Foundation
import Testing

@testable import BridgeplayApp

@Suite("Hogwarts Legacy and ArcaneMP")
struct ArcaneMPTests {
    private final class Fixture {
        let root = URL.temporaryDirectory.appending(path: "Arcane MP \(UUID().uuidString)")
        var manager: ArcaneMP { ArcaneMP(root: root.appending(path: "Managed Clients")) }
        var prefix: WinePrefix {
            WinePrefix(appID: "990080", name: nil, library: SteamLibrary(root: root), lastUsed: nil)
        }
        var source: URL { root.appending(path: "Release/client") }

        init() throws {
            try FileManager.default.createDirectory(at: prefix.pfx, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
            var pe = Data(repeating: 0, count: 64)
            pe[0] = 77
            pe[1] = 90
            pe[60] = 64
            pe.append(contentsOf: [80, 69, 0, 0, 100, 134])
            for name in ArcaneMP.required { try pe.write(to: source.appending(path: name)) }
        }

        deinit { try? FileManager.default.removeItem(at: root) }
    }

    @Test func steamRoutes() {
        #expect(ArcaneMP.playURL(multiplayer: true).absoluteString == "steam://run/990080//-bridgeplay-arcanemp/")
        #expect(ArcaneMP.playURL(multiplayer: false).absoluteString == "steam://run/990080//-bridgeplay-singleplayer/")
    }

    @Test func installAndRepair() throws {
        let f = try Fixture()
        let client = try f.manager.install(f.source, for: f.prefix)
        #expect(f.manager.client == client)
        try f.manager.validate(client)
        let archive = f.root.appending(path: "Build.zip")
        try Shell.check("/usr/bin/zip", ["-qr", "Build.zip", "Release"], currentDirectory: f.root)
        let next = try f.manager.install(archive, for: f.prefix)
        #expect(client != next)
        #expect(f.manager.client == next)
        try f.manager.validate(client)
        try f.manager.validate(next)
        try Data("bad".utf8).write(to: f.source.appending(path: "ArcaneMPClient.dll"))
        #expect(throws: ArcaneMP.Failure.self) { try f.manager.install(f.source, for: f.prefix) }
        #expect(f.manager.client == next)
        try f.manager.validate(next)
    }

    @Test func rejectPartialAndLinkedClients() throws {
        let f = try Fixture()
        let file = f.source.appending(path: "fw_steam_api64.dll")
        try FileManager.default.removeItem(at: file)
        #expect(throws: ArcaneMP.Failure.self) { try f.manager.install(f.source, for: f.prefix) }
        try FileManager.default.createSymbolicLink(atPath: file.path, withDestinationPath: "libcef.dll")
        #expect(throws: ArcaneMP.Failure.self) { try f.manager.install(f.source, for: f.prefix) }
        #expect(f.manager.client == nil)
    }

    @Test func rejectMixedArchivesAndConcurrentUse() throws {
        let f = try Fixture()
        let active = try f.manager.install(f.source, for: f.prefix)
        try FileManager.default.copyItem(at: f.source, to: f.root.appending(path: "Release/extra"))
        try Shell.check("/usr/bin/zip", ["-qr", "Mixed.zip", "Release"], currentDirectory: f.root)
        #expect(throws: ArcaneMP.Failure.self) {
            try f.manager.install(f.root.appending(path: "Mixed.zip"), for: f.prefix)
        }
        let claim = try #require(PrefixStore.claim(f.prefix))
        defer { claim.release() }
        #expect(throws: ArcaneMP.Failure.self) { try f.manager.install(f.source, for: f.prefix) }
        #expect(f.manager.client == active)
    }

    @Test func graphics() throws {
        let f = try Fixture()
        let config = f.prefix.pfx.appending(path: "drive_c/users/steamuser/AppData/Local/Hogwarts Legacy/Saved/Config/WindowsNoEditor")
        let ini = config.appending(path: "GameUserSettings.ini")
        #expect(throws: ArcaneMP.Failure.self) { try HogwartsGraphics.apply(to: f.prefix) }
        try FileManager.default.createDirectory(at: config, withIntermediateDirectories: true)
        let original = "[Other]\r\nFrameRateLimit=123\r\n[/Script/Phoenix.PhoenixGameSettings]\r\nFrameRateLimit=144\r\nLanguage=it\r\n[RayTracing]\r\nr.RayTracing.EnableInGame=True\r\n[ScalabilityGroups]\r\nsg.ShadowQuality=3\r\n"
        try Data(original.utf8).write(to: ini)
        _ = try HogwartsGraphics.apply(to: f.prefix)
        let expected = original.replacing("=144", with: "=60.000000").replacing("=True", with: "=False").replacing("=3", with: "=0")
        #expect(try String(contentsOf: ini, encoding: .utf8) == expected)
        _ = try HogwartsGraphics.apply(to: f.prefix)
        let backups = try FileManager.default.contentsOfDirectory(at: config, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "bak" }
        #expect(backups.count == 1)
        let backup = try #require(backups.first)
        #expect(try Data(contentsOf: backup) == Data(original.utf8))
        #expect(throws: ArcaneMP.Failure.self) { try HogwartsGraphics.tuned("[Unrelated]\nsg.ShadowQuality=2") }
    }
}
