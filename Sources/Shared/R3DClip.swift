import Foundation

/// Metadata extracted from an R3D file without the proprietary RED R3D SDK.
///
/// R3D files are a sequence of atoms (big-endian `UInt32` size followed by a
/// four-character tag, size inclusive of the 8-byte header — the same shape as
/// QuickTime atoms). The first atom is `RED1` (RED ONE era) or `RED2`
/// (DSMC2/KOMODO/V-RAPTOR era). `RED1` has a known header layout; `RED2` is
/// undocumented, so for it we fall back to an atom census and string scanning.
struct R3DClipInfo: Sendable {
    enum FormatVersion: String, Sendable {
        case red1 = "RED1"
        case red2 = "RED2"
    }

    var formatVersion: FormatVersion
    var fileSize: Int64
    var modificationDate: Date?

    // Fields from the RED1 header (unavailable for RED2 clips).
    var width: Int?
    var height: Int?
    var frameRateNumerator: Int?
    var frameRateDenominator: Int?
    var audioChannelCount: Int?
    var originalFileName: String?

    // Atom census.
    var videoFrameCount: Int?
    var videoFrameCountIsExact = false
    var audioBlockCount = 0
    var atomCounts: [(tag: String, count: Int)] = []
    var scanWasCapped = false

    // Camera / firmware model names spotted in the header bytes.
    var detectedCameraStrings: [String] = []

    var frameRate: Double? {
        guard let num = frameRateNumerator, let den = frameRateDenominator, den > 0 else { return nil }
        return Double(num) / Double(den)
    }

    var durationSeconds: Double? {
        guard let frames = videoFrameCount, let fps = frameRate, fps > 0 else { return nil }
        return Double(frames) / fps
    }
}

/// Fields recovered from RED's clip naming convention,
/// e.g. `A001_C002_0502A6_001.R3D`.
struct R3DFileNameInfo: Sendable {
    var cameraLetter: String
    var reelNumber: String
    var clipNumber: String
    var month: Int
    var day: Int
    var clipID: String
    var partNumber: Int?

    /// Short display name like `A001 · C002`.
    var displayName: String { "\(cameraLetter)\(reelNumber) · C\(clipNumber)" }

    static func parse(fileName: String) -> R3DFileNameInfo? {
        let base = (fileName as NSString).deletingPathExtension.uppercased()
        let pattern = /^([A-Z])(\d{3})_C(\d{3})_(\d{2})(\d{2})([A-Z0-9]{2})(?:_(\d{3}))?$/
        guard let match = base.wholeMatch(of: pattern) else { return nil }
        return R3DFileNameInfo(
            cameraLetter: String(match.1),
            reelNumber: String(match.2),
            clipNumber: String(match.3),
            month: Int(match.4) ?? 0,
            day: Int(match.5) ?? 0,
            clipID: String(match.6),
            partNumber: match.7.flatMap { Int($0) }
        )
    }
}

enum R3DParseError: Error {
    case notAnR3DFile
    case truncated
}

enum R3DParser {
    private static let maxAtomsToWalk = 250_000
    private static let stringScanLimit = 512 * 1024
    private static let cameraNames = [
        "V-RAPTOR", "KOMODO", "MONSTRO", "HELIUM", "GEMINI", "DRAGON",
        "MYSTERIUM", "WEAPON", "EPIC", "SCARLET", "RAVEN", "DSMC3", "DSMC2",
        "RED ONE", "REDCODE",
    ]

    static func parse(url: URL) throws -> R3DClipInfo {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let fileSize = (attributes?[.size] as? Int64) ?? Int64((try? handle.seekToEnd()) ?? 0)
        try handle.seek(toOffset: 0)

        guard let header = try handle.read(upToCount: 8), header.count == 8 else {
            throw R3DParseError.truncated
        }
        let firstTag = fourCC(header.suffix(4))
        guard let version = R3DClipInfo.FormatVersion(rawValue: firstTag) else {
            throw R3DParseError.notAnR3DFile
        }

        var info = R3DClipInfo(formatVersion: version, fileSize: fileSize)
        info.modificationDate = attributes?[.modificationDate] as? Date

        let firstAtomSize = Int64(bigEndianUInt32(header.prefix(4)))
        if version == .red1, firstAtomSize > 8 {
            let bodyLength = Int(min(firstAtomSize - 8, 4096))
            if let body = try handle.read(upToCount: bodyLength) {
                parseRED1Header(body, into: &info)
            }
        }

        walkAtoms(handle: handle, fileSize: fileSize, firstAtomSize: firstAtomSize, into: &info)
        scanForCameraStrings(handle: handle, into: &info)
        return info
    }

    // MARK: - RED1 header

    /// Layout per FFmpeg's `r3d.c` demuxer (offsets are within the atom body):
    /// 0 major version, 1 minor version, 4–7 file number, 40–43 width,
    /// 44–47 height, 50–51 fps numerator, 52–53 fps denominator,
    /// 54 audio channels, 56–312 original file name.
    private static func parseRED1Header(_ body: Data, into info: inout R3DClipInfo) {
        guard body.count >= 56 else { return }
        let width = Int(bigEndianUInt32(body.subdata(in: 40..<44)))
        let height = Int(bigEndianUInt32(body.subdata(in: 44..<48)))
        if (1...65_536).contains(width), (1...65_536).contains(height) {
            info.width = width
            info.height = height
        }
        let num = Int(bigEndianUInt16(body.subdata(in: 50..<52)))
        let den = Int(bigEndianUInt16(body.subdata(in: 52..<54)))
        if num > 0, den > 0, (Double(num) / Double(den)) <= 1000 {
            info.frameRateNumerator = num
            info.frameRateDenominator = den
        }
        let channels = Int(body[body.startIndex + 54])
        if channels <= 16 { info.audioChannelCount = channels }

        if body.count >= 57 {
            let nameData = body.subdata(in: 56..<min(body.count, 56 + 257))
            if let terminator = nameData.firstIndex(of: 0),
               let name = String(data: nameData[nameData.startIndex..<terminator], encoding: .ascii),
               !name.isEmpty, name.allSatisfy({ $0.isASCII && !$0.isNewline }) {
                info.originalFileName = name
            }
        }
    }

    // MARK: - Atom walk

    private static func walkAtoms(
        handle: FileHandle, fileSize: Int64, firstAtomSize: Int64, into info: inout R3DClipInfo
    ) {
        var counts: [String: Int] = [:]
        var order: [String] = []
        var videoFrames = 0
        var audioBlocks = 0
        var exactCount: Int?
        var offset = max(firstAtomSize, 8)
        var atomsWalked = 0

        while offset + 8 <= fileSize, atomsWalked < maxAtomsToWalk {
            guard (try? handle.seek(toOffset: UInt64(offset))) != nil,
                  let header = try? handle.read(upToCount: 8), header.count == 8 else { break }
            let size = Int64(bigEndianUInt32(header.prefix(4)))
            let tag = fourCC(header.suffix(4))
            guard size >= 8, offset + size <= fileSize, tag.count == 4 else { break }

            if counts[tag] == nil { order.append(tag) }
            counts[tag, default: 0] += 1
            switch tag {
            case "REDV": videoFrames += 1
            case "REDA": audioBlocks += 1
            case "RDVO":
                // Table of big-endian UInt32 file offsets, one per video frame.
                if let count = readOffsetTableCount(handle: handle, atomOffset: offset, atomSize: size) {
                    exactCount = count
                }
            default: break
            }

            offset += size
            atomsWalked += 1
        }

        info.scanWasCapped = atomsWalked >= maxAtomsToWalk && offset + 8 <= fileSize
        info.audioBlockCount = audioBlocks
        info.atomCounts = order.map { ($0, counts[$0] ?? 0) }
        if let exactCount {
            info.videoFrameCount = exactCount
            info.videoFrameCountIsExact = true
        } else if videoFrames > 0 {
            info.videoFrameCount = videoFrames
            info.videoFrameCountIsExact = !info.scanWasCapped
        }
    }

    private static func readOffsetTableCount(
        handle: FileHandle, atomOffset: Int64, atomSize: Int64
    ) -> Int? {
        let bodySize = Int(min(atomSize - 8, 4 * 1024 * 1024))
        guard bodySize >= 4,
              (try? handle.seek(toOffset: UInt64(atomOffset + 8))) != nil,
              let body = try? handle.read(upToCount: bodySize), body.count >= 4 else { return nil }
        var count = 0
        var index = body.startIndex
        while index + 4 <= body.endIndex {
            if bigEndianUInt32(body.subdata(in: index..<index + 4)) == 0 { break }
            count += 1
            index += 4
        }
        return count > 0 ? count : nil
    }

    // MARK: - String scan

    private static func scanForCameraStrings(handle: FileHandle, into info: inout R3DClipInfo) {
        guard (try? handle.seek(toOffset: 0)) != nil,
              let data = try? handle.read(upToCount: stringScanLimit) else { return }
        let haystack = String(decoding: data.map { (32...126).contains($0) ? $0 : 0x0A }, as: UTF8.self)
        info.detectedCameraStrings = cameraNames.filter { haystack.localizedCaseInsensitiveContains($0) }
    }

    // MARK: - Byte helpers

    private static func fourCC(_ data: Data) -> String {
        String(decoding: data.map { (32...126).contains($0) ? $0 : UInt8(ascii: "?") }, as: UTF8.self)
    }

    private static func bigEndianUInt32(_ data: Data) -> UInt32 {
        data.reduce(0) { ($0 << 8) | UInt32($1) }
    }

    private static func bigEndianUInt16(_ data: Data) -> UInt16 {
        data.reduce(0) { ($0 << 8) | UInt16($1) }
    }
}

// MARK: - Formatting helpers shared by the preview, thumbnail, and app UI.

enum R3DFormat {
    static func fileSize(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static func frameRate(_ fps: Double) -> String {
        fps.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f fps", fps)
            : String(format: "%.3f fps", fps)
    }

    static func duration(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let (h, m, s) = (total / 3600, (total % 3600) / 60, total % 60)
        return h > 0
            ? String(format: "%d:%02d:%02d", h, m, s)
            : String(format: "%d:%02d", m, s)
    }
}
