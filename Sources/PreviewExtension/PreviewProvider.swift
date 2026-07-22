import Foundation
import QuickLook
import UniformTypeIdentifiers

/// Data-based Quick Look preview for R3D clips: renders a dark metadata
/// panel (HTML) with a branded hero card attached via `cid:`.
final class PreviewProvider: QLPreviewProvider, QLPreviewingController {
    func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {
        let fileURL = request.fileURL
        let fileName = fileURL.lastPathComponent
        let info = try R3DParser.parse(url: fileURL)

        let heroSize = CGSize(width: 1280, height: 400)
        let heroData = R3DThumbnailRenderer.pngData(size: heroSize, info: info, fileName: fileName)
        let heroCID = heroData != nil ? "hero" : nil
        let html = Data(R3DPreviewHTML.document(info: info, fileName: fileName, heroCID: heroCID).utf8)

        let reply = QLPreviewReply(
            dataOfContentType: .html,
            contentSize: CGSize(width: 760, height: 900)
        ) { reply in
            reply.stringEncoding = .utf8
            if let heroData {
                reply.attachments["hero"] = QLPreviewReplyAttachment(data: heroData, contentType: .png)
            }
            return html
        }
        reply.title = fileName
        return reply
    }
}
