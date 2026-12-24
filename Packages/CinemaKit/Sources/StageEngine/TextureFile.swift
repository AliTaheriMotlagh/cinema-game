import Foundation
import Metal

/// Reads the textures that Tools/AssetPipeline writes: ASTC blocks in a KTX file, with every smaller level.
///
/// MetalKit reads them too, but it passes the work to another thread and blocks until that has finished. On a machine
/// with few cores, three renderers starting at the same moment then waited for each other for ever.
public struct TextureFile {
    public let format: MTLPixelFormat
    public let width, height: Int
    /// Where each level lies in the file, the largest first.
    public private(set) var levels: [Range<Int>] = []
    private let block: Block
    private let data: Data

    private struct Block {
        var width, height: Int
        var linear, colour: MTLPixelFormat
    }

    /// In the order of their OpenGL numbers.
    private static let blocks = [
        Block(width: 4, height: 4, linear: .astc_4x4_ldr, colour: .astc_4x4_srgb),
        Block(width: 5, height: 4, linear: .astc_5x4_ldr, colour: .astc_5x4_srgb),
        Block(width: 5, height: 5, linear: .astc_5x5_ldr, colour: .astc_5x5_srgb),
        Block(width: 6, height: 5, linear: .astc_6x5_ldr, colour: .astc_6x5_srgb),
        Block(width: 6, height: 6, linear: .astc_6x6_ldr, colour: .astc_6x6_srgb),
        Block(width: 8, height: 5, linear: .astc_8x5_ldr, colour: .astc_8x5_srgb),
        Block(width: 8, height: 6, linear: .astc_8x6_ldr, colour: .astc_8x6_srgb),
        Block(width: 8, height: 8, linear: .astc_8x8_ldr, colour: .astc_8x8_srgb),
    ]
    private static let mark: [UInt8] = [0xAB, 0x4B, 0x54, 0x58, 0x20, 0x31, 0x31, 0xBB, 0x0D, 0x0A, 0x1A, 0x0A]
    private static let headerSize = 64

    /// Checks everything it reads, so that a damaged file is an error and never a crash.
    public init(_ file: Data, name: String) throws {
        let damaged = StageError.damagedAsset(name)
        // Slices of data do not start at zero.
        let data = file.startIndex == 0 ? file : Data(file)
        func word(_ place: Int) throws -> Int {
            guard place >= 0, place <= data.count - 4 else { throw damaged }
            return Int(UInt32(littleEndian: data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: place, as: UInt32.self) }))
        }
        guard data.count > Self.headerSize, data.prefix(Self.mark.count).elementsEqual(Self.mark), try word(12) == 0x0403_0201 else { throw damaged }
        let number = try word(28), isColour = number >= 0x93D0, index = number - (isColour ? 0x93D0 : 0x93B0)
        guard Self.blocks.indices.contains(index) else { throw damaged }
        let block = Self.blocks[index]
        let width = try word(36), height = try word(40), count = try word(56)
        guard (1 ... 16384).contains(width), (1 ... 16384).contains(height), (1 ... 15).contains(count), max(width, height) >> (count - 1) >= 1 else { throw damaged }
        var place = try Self.headerSize + word(60)
        for level in 0 ..< count {
            let size = try word(place), start = place + 4
            let across = (max(1, width >> level) + block.width - 1) / block.width, down = (max(1, height >> level) + block.height - 1) / block.height
            guard size == across * down * 16, start + size <= data.count else { throw damaged }
            levels.append(start ..< start + size)
            place = start + (size + 3) & ~3
        }
        self.data = data
        self.block = block
        self.width = width
        self.height = height
        format = isColour ? block.colour : block.linear
    }

    public func region(_ level: Int) -> MTLRegion {
        MTLRegionMake2D(0, 0, max(1, width >> level), max(1, height >> level))
    }

    /// Bytes in one row of blocks.
    public func rowSize(_ level: Int) -> Int {
        (max(1, width >> level) + block.width - 1) / block.width * 16
    }

    public func texture(on device: MTLDevice, name: String) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
        descriptor.mipmapLevelCount = levels.count
        descriptor.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: descriptor) else { throw StageError.allocationFailed(name) }
        texture.label = name
        data.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return }
            for (level, range) in levels.enumerated() {
                texture.replace(region: region(level), mipmapLevel: level, withBytes: base + range.lowerBound, bytesPerRow: rowSize(level))
            }
        }
        return texture
    }
}
