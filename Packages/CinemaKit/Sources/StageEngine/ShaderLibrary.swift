import Foundation
import Metal

public enum StageError: Error, CustomStringConvertible {
    case noGPU
    case missingShader(String)
    case missingAsset(String)
    case damagedAsset(String)
    case allocationFailed(String)
    /// Somebody wanted a picture while the game lay behind another one.
    case resting

    public var description: String {
        switch self {
        case .noGPU: "This device has no Metal GPU."
        case let .missingShader(name): "Shader not found: \(name)"
        case let .missingAsset(name): "Asset not found: \(name)"
        case let .damagedAsset(name): "Asset cannot be read: \(name)"
        case let .allocationFailed(name): "Out of graphics memory for \(name)"
        case .resting: "Nothing is drawn while the game is away"
        }
    }
}

/// Finds compiled shaders. The app ships them precompiled in its own library; command-line tools and tests build
/// the same sources when they start.
final class ShaderLibrary {
    private let device: MTLDevice
    private let compiled: MTLLibrary?
    private var fromSource: [MTLLibrary] = []
    private var render: [String: MTLRenderPipelineState] = [:]
    private var compute: [String: MTLComputePipelineState] = [:]

    static let sources = ["Surface", "Simulation", "Screen", "Lens", "Lab"]

    init(device: MTLDevice) throws {
        self.device = device
        if let library = device.makeDefaultLibrary(), library.functionNames.contains("surfaceVertex") {
            compiled = library
        } else {
            compiled = nil
            let options = MTLCompileOptions()
            options.languageVersion = .version3_0
            for name in Self.sources {
                try fromSource.append(device.makeLibrary(source: Self.expand("\(name).metal"), options: options))
            }
        }
    }

    /// Inlines local includes, which the run-time compiler cannot resolve.
    private static func expand(_ file: String) throws -> String {
        var seen = Set<String>()
        func load(_ name: String) throws -> String {
            let url = if name == "ShaderTypes.h" {
                URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                    .deletingLastPathComponent().appending(path: "StageShared/include/ShaderTypes.h")
            } else {
                Bundle.module.resourceURL!.appending(path: "Shaders/\(name)")
            }
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { throw StageError.missingShader(name) }
            return try text.split(separator: "\n", omittingEmptySubsequences: false).map { line in
                guard line.hasPrefix("#include \"") else { return String(line) }
                let include = String(line.split(separator: "\"")[1])
                return seen.insert(include).inserted ? try load(include) : ""
            }.joined(separator: "\n")
        }
        return try load(file)
    }

    private func function(_ name: String, constants: MTLFunctionConstantValues? = nil) throws -> MTLFunction {
        for library in [compiled].compactMap(\.self) + fromSource where library.functionNames.contains(name) {
            if let constants { return try library.makeFunction(name: name, constantValues: constants) }
            if let function = library.makeFunction(name: name) { return function }
        }
        throw StageError.missingShader(name)
    }

    func kernel(_ name: String) throws -> MTLComputePipelineState {
        if let state = compute[name] { return state }
        let state = try device.makeComputePipelineState(function: function(name))
        compute[name] = state
        return state
    }

    struct Blend {
        var source: MTLBlendFactor
        var destination: MTLBlendFactor

        static let glass = Blend(source: .one, destination: .oneMinusSourceAlpha)
        static let add = Blend(source: .one, destination: .one)
        /// Mixes by the encoder's blend colour.
        static let mix = Blend(source: .blendColor, destination: .oneMinusBlendColor)
    }

    /// A pass that covers the whole target.
    func screen(_ fragment: String, format: MTLPixelFormat, blend: Blend? = nil, depth: MTLPixelFormat = .invalid) throws -> MTLRenderPipelineState {
        let key = "\(fragment)-\(format.rawValue)-\(blend?.destination.rawValue ?? 99)-\(depth.rawValue)"
        if let state = render[key] { return state }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = fragment
        descriptor.vertexFunction = try function("fullScreenVertex")
        descriptor.fragmentFunction = try function(fragment)
        descriptor.colorAttachments[0].pixelFormat = format
        if let blend { Self.apply(blend, to: descriptor.colorAttachments[0]) }
        descriptor.depthAttachmentPixelFormat = depth
        let state = try device.makeRenderPipelineState(descriptor: descriptor)
        render[key] = state
        return state
    }

    struct SurfaceVariant: Hashable {
        var alphaTested = false
        var glass = false
        var capture = false
        /// Skin, hair and eyes need more code than everything else.
        var isBody = false
        /// For finished films and stills.
        var isCareful = false
    }

    func surface(_ variant: SurfaceVariant, colors: [MTLPixelFormat]) throws -> MTLRenderPipelineState {
        let key = "surface-\(variant.hashValue)-\(colors.map(\.rawValue))"
        if let state = render[key] { return state }
        let constants = MTLFunctionConstantValues()
        for (i, value) in [variant.alphaTested, variant.glass, variant.capture, variant.isBody, variant.isCareful].enumerated() {
            var value = value
            constants.setConstantValue(&value, type: .bool, index: i)
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "surface"
        descriptor.vertexFunction = try function("surfaceVertex")
        descriptor.fragmentFunction = try function("surfaceFragment", constants: constants)
        for (i, format) in colors.enumerated() { descriptor.colorAttachments[i].pixelFormat = format }
        if variant.glass { Self.apply(.glass, to: descriptor.colorAttachments[0]) }
        descriptor.depthAttachmentPixelFormat = .depth32Float
        let state = try device.makeRenderPipelineState(descriptor: descriptor)
        render[key] = state
        return state
    }

    func shadow(alphaTested: Bool) throws -> MTLRenderPipelineState {
        let key = "shadow-\(alphaTested)"
        if let state = render[key] { return state }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = key
        descriptor.vertexFunction = try function("shadowVertex")
        descriptor.fragmentFunction = alphaTested ? try function("shadowFragment") : nil
        descriptor.depthAttachmentPixelFormat = .depth32Float
        let state = try device.makeRenderPipelineState(descriptor: descriptor)
        render[key] = state
        return state
    }

    private static func apply(_ blend: Blend, to attachment: MTLRenderPipelineColorAttachmentDescriptor) {
        attachment.isBlendingEnabled = true
        attachment.sourceRGBBlendFactor = blend.source
        attachment.destinationRGBBlendFactor = blend.destination
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationAlphaBlendFactor = blend.destination
    }

    /// Bytes of a file stored next to the shaders.
    static func resource(_ name: String) throws -> Data {
        if let url = Bundle.module.resourceURL?.appending(path: "Shaders/\(name)"), let data = try? Data(contentsOf: url) {
            return data
        }
        throw StageError.missingAsset(name)
    }
}
