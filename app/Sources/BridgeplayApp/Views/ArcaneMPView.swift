import AppKit
import BridgeplayUI
import SwiftUI
import UniformTypeIdentifiers

struct ArcaneMPView: View {
    let game: InstalledGame
    @Environment(\.dismiss) private var dismiss
    @State private var client = ArcaneMP().client
    @State private var working = false
    @State private var error: String?
    @State private var settings: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Hogwarts Legacy").font(BP.sans(17, .semibold))
            Text("Play single player through Steam first. ArcaneMP is experimental on Mac and requires WineCX and D3DMetal.")
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    Label {
                        Text(verbatim: "ArcaneMP")
                    } icon: {
                        Image(systemName: client == nil ? "person.2" : "checkmark.circle.fill")
                    }.font(.headline)
                    Text("Import the official ZIP or client folder from ArcaneMP Discord. The launcher updates its own copy. Previous builds are kept.")
                    HStack {
                        Button("Import ArcaneMP…") { chooseClient() }
                        Link("Player Guide", destination: ArcaneMP.guide)
                        Spacer()
                        if let client {
                            Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([client]) }
                        }
                    }
                }.padding(6)
            }
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Graphics", systemImage: settings == nil ? "display" : "checkmark.circle.fill").font(.headline)
                    Text("Target 60 FPS on M4 Pro with lower shadows, fog and crowd density. Both modes share these settings. A backup stays beside the original.")
                    HStack {
                        Button("Apply M4 Pro Preset") {
                            perform(.preset)
                        }
                        if let settings {
                            Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([settings]) }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.padding(6)
            }
            if let error { Text(error).foregroundStyle(BP.red).textSelection(.enabled) }
            HStack {
                if working { ProgressView().controlSize(.small) }
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Play Single Player") { launch(false) }
                Button("Play ArcaneMP") { launch(true) }
                    .disabled(client == nil)
                    .buttonStyle(.borderedProminent)
            }
        }
        .frame(width: 460)
        .padding(20)
        .disabled(working)
        .interactiveDismissDisabled(working)
    }

    private func launch(_ multiplayer: Bool) {
        do {
            if multiplayer {
                guard let client else { throw ArcaneMP.Failure.invalid }
                try ArcaneMP().validate(client)
            }
            if NSWorkspace.shared.open(ArcaneMP.playURL(multiplayer: multiplayer)) { dismiss() }
            else { error = String(localized: "Open Steam and try again.") }
        } catch { self.error = error.localizedDescription }
    }

    private func chooseClient() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.zip]
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        perform(.install(url))
    }

    private enum Action: Sendable { case install(URL), preset }

    private func perform(_ action: Action) {
        let prefix = game.prefix
        working = true
        error = nil
        Task {
            defer { working = false }
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    switch action {
                    case .install(let source): try ArcaneMP().install(source, for: prefix)
                    case .preset: try HogwartsGraphics.apply(to: prefix)
                    }
                }.value
                switch action {
                case .install: client = result
                case .preset: settings = result
                }
            } catch { self.error = error.localizedDescription }
        }
    }
}
