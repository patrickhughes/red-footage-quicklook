import Foundation

/// Builds the dark, RED-accented HTML document shown by the Quick Look
/// preview extension. The hero image is attached to the `QLPreviewReply`
/// and referenced via `cid:`.
enum R3DPreviewHTML {
    static func document(info: R3DClipInfo, fileName: String, heroCID: String?) -> String {
        let nameInfo = R3DFileNameInfo.parse(fileName: fileName)
        var sections: [(title: String, rows: [(String, String)])] = []

        var clipRows: [(String, String)] = [("File", fileName)]
        if let nameInfo {
            clipRows.append(("Camera / Reel", "\(nameInfo.cameraLetter) / \(nameInfo.cameraLetter)\(nameInfo.reelNumber)"))
            clipRows.append(("Clip", "C\(nameInfo.clipNumber)"))
            clipRows.append(("Shoot date (MM-DD)", String(format: "%02d-%02d", nameInfo.month, nameInfo.day)))
            clipRows.append(("Clip ID", nameInfo.clipID))
            if let part = nameInfo.partNumber {
                clipRows.append(("Segment", String(format: "%03d", part)))
            }
        }
        if let original = info.originalFileName, original != fileName {
            clipRows.append(("Recorded as", original))
        }
        sections.append(("Clip", clipRows))

        var videoRows: [(String, String)] = []
        if let width = info.width, let height = info.height {
            videoRows.append(("Resolution", "\(width) × \(height)"))
        }
        if let fps = info.frameRate { videoRows.append(("Frame rate", R3DFormat.frameRate(fps))) }
        if let frames = info.videoFrameCount {
            let suffix = info.videoFrameCountIsExact ? "" : " (partial scan)"
            videoRows.append(("Frames", "\(frames)\(suffix)"))
        }
        if let duration = info.durationSeconds {
            videoRows.append(("Duration", R3DFormat.duration(duration)))
        }
        videoRows.append(("Codec", "REDCODE RAW"))
        sections.append(("Video", videoRows))

        var audioRows: [(String, String)] = []
        if let channels = info.audioChannelCount {
            audioRows.append(("Channels", channels == 0 ? "None" : "\(channels)"))
        }
        if info.audioBlockCount > 0 {
            audioRows.append(("Audio blocks", "\(info.audioBlockCount)"))
        }
        if !audioRows.isEmpty { sections.append(("Audio", audioRows)) }

        var containerRows: [(String, String)] = [
            ("Format", "\(info.formatVersion.rawValue) container"),
            ("File size", R3DFormat.fileSize(info.fileSize)),
        ]
        if let date = info.modificationDate {
            containerRows.append(("Modified", date.formatted(date: .abbreviated, time: .shortened)))
        }
        if !info.detectedCameraStrings.isEmpty {
            containerRows.append(("Camera hints", info.detectedCameraStrings.joined(separator: ", ")))
        }
        if !info.atomCounts.isEmpty {
            let census = info.atomCounts.map { "\($0.tag)×\($0.count)" }.joined(separator: "  ")
            containerRows.append(("Atoms", census + (info.scanWasCapped ? " …" : "")))
        }
        sections.append(("Container", containerRows))

        let hero = heroCID.map { #"<img class="hero" src="cid:\#($0)" alt="">"# } ?? ""
        let sectionHTML = sections.map { section in
            let rows = section.rows.map { row in
                "<tr><th>\(escape(row.0))</th><td>\(escape(row.1))</td></tr>"
            }.joined()
            return "<section><h2>\(escape(section.title))</h2><table>\(rows)</table></section>"
        }.joined()

        return """
        <!doctype html>
        <meta charset="utf-8">
        <style>
            :root { color-scheme: dark; }
            body {
                margin: 0; padding: 0 0 24px;
                background: #0b0b0d; color: #e8e8ea;
                font: 13px/1.5 -apple-system, "SF Pro Text", sans-serif;
            }
            .hero { display: block; width: 100%; height: auto; }
            main { max-width: 720px; margin: 0 auto; padding: 8px 24px; }
            h2 {
                margin: 22px 0 6px; font-size: 11px; font-weight: 700;
                letter-spacing: 0.12em; text-transform: uppercase; color: #e21c24;
            }
            table { width: 100%; border-collapse: collapse; }
            th, td { padding: 5px 0; border-bottom: 1px solid #232327; vertical-align: baseline; }
            th { width: 40%; text-align: left; font-weight: 500; color: #9a9aa0; }
            td { font-family: ui-monospace, "SF Mono", monospace; font-size: 12px; }
            .note { margin-top: 24px; font-size: 11px; color: #6f6f76; }
        </style>
        \(hero)
        <main>
            \(sectionHTML)
            <p class="note">Frame decoding requires the RED R3D SDK — this preview
            is derived from the clip's container structure and naming convention.</p>
        </main>
        """
    }

    private static func escape(_ string: String) -> String {
        string
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
