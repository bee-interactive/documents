import AppKit
import DocCore
import DocStore
import ImageIO
import UniformTypeIdentifiers

final class ImageLibrary {
    static let maximumPixels = 2_400
    static let maximumBytes = 6_000_000

    let store: ImageStore?
    private let cache = NSCache<NSString, NSImage>()
    private var memory: [ImageID: Data] = [:]
    var onLoad: ((Set<ImageID>) -> Void)?

    init(store: ImageStore? = nil) {
        self.store = store
        cache.countLimit = 60
    }

    func data(for id: ImageID) -> Data? {
        memory[id] ?? store?.data(for: id)
    }

    func image(for id: ImageID) -> NSImage? {
        let key = id.uuid.uuidString as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let image = data(for: id).flatMap(NSImage.init(data:)) else {
            return nil
        }
        cache.setObject(image, forKey: key)
        return image
    }

    func add(_ data: Data, as id: ImageID = ImageID()) -> ImageID {
        do {
            guard let store else {
                memory[id] = data
                return id
            }
            try store.save(data, as: id)
        } catch {
            memory[id] = data
        }
        return id
    }

    func receive(_ images: [ImageID: Data]) {
        for (id, data) in images {
            _ = add(data, as: id)
            cache.removeObject(forKey: id.uuid.uuidString as NSString)
        }
        onLoad?(Set(images.keys))
    }

    func remove(_ ids: [ImageID]) {
        for id in ids {
            memory[id] = nil
            store?.remove(id)
        }
    }

    func removeAll() {
        memory = [:]
        cache.removeAllObjects()
        store?.removeAll()
    }

    static func normalized(_ data: Data) -> (data: Data, size: CGSize)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              width > 0, height > 0 else {
            return nil
        }
        let dpi = (properties[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue ?? 96
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let isTurned = orientation > 4
        let scale = 72 / min(max(dpi, 72), 600)
        let size = CGSize(width: (isTurned ? height : width) * scale, height: (isTurned ? width : height) * scale)
        if ImageKind(data) != nil, max(width, height) <= Double(maximumPixels), data.count <= maximumBytes, orientation == 1 {
            return (data, size)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(maximumPixels, Int(max(width, height))),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let isOpaque = [.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
        let type = isOpaque ? UTType.jpeg : UTType.png
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return (output as Data, size)
    }

    func block(for data: Data, name: String, in format: PageFormat) -> ImageBlock? {
        guard let normalized = Self.normalized(data) else {
            return nil
        }
        let block = ImageBlock(image: add(normalized.data), width: normalized.size.width, height: normalized.size.height, name: name)
        return block.fitting(width: format.contentWidth, height: format.contentHeight)
    }

    func adopt(_ imported: ImportedDocument, in format: PageFormat) -> [BlockContent] {
        var adopted: [ImageID: ImageID] = [:]
        return imported.contents.map { content in
            guard case var .image(block) = content else {
                return content
            }
            if let known = adopted[block.image] {
                block.image = known
            } else if let data = imported.images[block.image] {
                guard let normalized = Self.normalized(data) else {
                    return .text(TextBlock(.body, StyledText(block.name.isEmpty ? String(localized: "Image illisible") : block.name)))
                }
                let id = add(normalized.data)
                adopted[block.image] = id
                block.image = id
            }
            return .image(block.fitting(width: format.contentWidth, height: format.contentHeight))
        }
    }
}
