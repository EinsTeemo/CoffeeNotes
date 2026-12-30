import UIKit

/// Resizes photos. Drawing also bakes in the camera's rotation, so text is upright.
enum BagPhoto {
    static func prepared(_ image: UIImage) -> Data? {
        resized(image, longestSide: 2400).jpegData(compressionQuality: 0.85)
    }

    static func thumbnail(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        return resized(image, longestSide: 360).jpegData(compressionQuality: 0.8)
    }

    private static func resized(_ image: UIImage, longestSide: CGFloat) -> UIImage {
        let longest = max(image.size.width, image.size.height) * image.scale
        let factor = min(1, longestSide / max(longest, 1)) * image.scale
        let size = CGSize(
            width: (image.size.width * factor).rounded(),
            height: (image.size.height * factor).rounded()
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
