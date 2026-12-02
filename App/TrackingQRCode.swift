import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum TrackingQRCode {
    static func png(for link: String) -> Data? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(link.utf8)
        filter.correctionLevel = "M"
        guard let qr = filter.outputImage else { return nil }
        let quietZone = CIImage(color: .white).cropped(to: qr.extent.insetBy(dx: -4, dy: -4))
        let image = qr.composited(over: quietZone).transformed(by: .init(scaleX: 20, y: 20))
        let context = CIContext(options: [.useSoftwareRenderer: true])
        guard let pixels = context.createCGImage(image, from: image.extent) else { return nil }

        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, pixels, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
