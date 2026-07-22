import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var inspected: InspectedClip?
    @State private var errorMessage: String?
    @State private var isImporting = false
    @State private var isDropTargeted = false

    private var r3dType: UTType { UTType(filenameExtension: "r3d") ?? .data }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                setupSteps
                inspector
            }
            .padding(24)
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [r3dType]) { result in
            if case .success(let url) = result { inspect(url) }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Text("R3D")
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color(red: 0.89, green: 0.11, blue: 0.14), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading) {
                Text("RED Footage Quick Look").font(.title2.bold())
                Text("Thumbnails and previews for REDCODE (.r3d) clips in Finder")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var setupSteps: some View {
        GroupBox("Enable the extensions") {
            VStack(alignment: .leading, spacing: 8) {
                Text("1. Keep this app in /Applications (or anywhere — just launch it once).")
                Text("2. Open **System Settings → General → Login Items & Extensions → Quick Look** and switch on both *RED Footage* extensions.")
                Text("3. Select any `.r3d` file in Finder and press Space.")
                HStack {
                    Button("Open Extension Settings") {
                        let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences")!
                        NSWorkspace.shared.open(url)
                    }
                    Button("Test a Clip…") { isImporting = true }
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        }
    }

    private var inspector: some View {
        GroupBox("Clip inspector") {
            VStack(alignment: .leading, spacing: 10) {
                if let inspected {
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                        ForEach(inspected.rows, id: \.0) { row in
                            GridRow {
                                Text(row.0).foregroundStyle(.secondary)
                                Text(row.1).monospaced().textSelection(.enabled)
                            }
                        }
                    }
                } else {
                    Text(errorMessage ?? "Drop an .r3d file here to inspect the metadata the extensions will show.")
                        .foregroundStyle(errorMessage == nil ? .secondary : Color.red)
                        .frame(maxWidth: .infinity, minHeight: 80)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(isDropTargeted ? Color.accentColor : .clear, lineWidth: 2)
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { Task { @MainActor in inspect(url) } }
            }
            return true
        }
    }

    private func inspect(_ url: URL) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            let info = try R3DParser.parse(url: url)
            inspected = InspectedClip(url: url, info: info)
            errorMessage = nil
        } catch {
            inspected = nil
            errorMessage = "Could not parse \(url.lastPathComponent): \(error)"
        }
    }
}

private struct InspectedClip {
    var url: URL
    var info: R3DClipInfo

    var rows: [(String, String)] {
        var rows: [(String, String)] = [("File", url.lastPathComponent)]
        if let nameInfo = R3DFileNameInfo.parse(fileName: url.lastPathComponent) {
            rows.append(("Clip", nameInfo.displayName))
        }
        rows.append(("Container", info.formatVersion.rawValue))
        rows.append(("Size", R3DFormat.fileSize(info.fileSize)))
        if let w = info.width, let h = info.height { rows.append(("Resolution", "\(w) × \(h)")) }
        if let fps = info.frameRate { rows.append(("Frame rate", R3DFormat.frameRate(fps))) }
        if let frames = info.videoFrameCount { rows.append(("Frames", "\(frames)")) }
        if let duration = info.durationSeconds { rows.append(("Duration", R3DFormat.duration(duration))) }
        if let channels = info.audioChannelCount { rows.append(("Audio channels", "\(channels)")) }
        if !info.detectedCameraStrings.isEmpty {
            rows.append(("Camera hints", info.detectedCameraStrings.joined(separator: ", ")))
        }
        return rows
    }
}
