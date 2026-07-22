import Foundation
import QuickLookThumbnailing

/// Finder / Quick Look thumbnails for R3D clips: a film-strip card carrying
/// the clip identity, resolution, and frame rate.
final class ThumbnailProvider: QLThumbnailProvider {
    override func provideThumbnail(
        for request: QLFileThumbnailRequest,
        _ handler: @escaping (QLThumbnailReply?, Error?) -> Void
    ) {
        let fileURL = request.fileURL
        let fileName = fileURL.lastPathComponent
        let info = try? R3DParser.parse(url: fileURL)

        let maximumSize = request.maximumSize
        let aspect: CGFloat = 16.0 / 9.0
        var size = CGSize(width: maximumSize.width, height: maximumSize.width / aspect)
        if size.height > maximumSize.height {
            size = CGSize(width: maximumSize.height * aspect, height: maximumSize.height)
        }

        let reply = QLThumbnailReply(contextSize: size) { (context: CGContext) -> Bool in
            R3DThumbnailRenderer.draw(in: context, size: size, info: info, fileName: fileName)
            return true
        }
        handler(reply, nil)
    }
}
