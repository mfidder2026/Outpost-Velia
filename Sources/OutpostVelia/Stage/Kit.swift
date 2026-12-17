import SceneKit
import AppKit
import simd
import Forge
import GameCore

/// The colours of Velia: bright, warm and a little bit candy.
enum Paint {
    static func hex(_ value: UInt32) -> V3 {
        // Vertex colours are linear; palettes are picked in sRGB.
        func channel(_ shift: UInt32) -> Float {
            let c = Float((value >> shift) & 0xFF) / 255
            return c <= 0.04045 ? c / 12.92 : powf((c + 0.055) / 1.055, 2.4)
        }
        return V3(channel(16), channel(8), channel(0))
    }

    static func ns(_ value: UInt32, _ alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255, alpha: alpha)
    }

    /// Coral, blue, gold and violet: easy to tell apart, also when colour-blind.
    static let players: [UInt32] = [0xFF5A4F, 0x2F8FFF, 0xFFB800, 0x9B5CFF]
    static func player(_ id: Int) -> NSColor { ns(players[id % players.count]) }

    static func resource(_ r: Resource) -> UInt32 {
        switch r {
        case .grain: 0xFFC83D
        case .voltite: 0x2FD6C3
        case .ferrite: 0xE8703A
        case .lumite: 0xC86BFF
        }
    }

    static let ink = hex(0x2B2140)
    static let white = hex(0xFFFFFF)
    static let cream = hex(0xFFF3DC)
}

extension Mesh {
    /// Uploads the mesh. Vertex colours multiply the material's own colour.
    func geometry(_ material: SCNMaterial) -> SCNGeometry {
        func source(_ values: [V3], _ semantic: SCNGeometrySource.Semantic) -> SCNGeometrySource {
            let data = values.withUnsafeBytes { Data($0) }
            return SCNGeometrySource(data: data, semantic: semantic, vectorCount: values.count,
                                     usesFloatComponents: true, componentsPerVector: 3, bytesPerComponent: 4,
                                     dataOffset: 0, dataStride: MemoryLayout<V3>.stride)
        }
        let element = SCNGeometryElement(data: indices.withUnsafeBytes { Data($0) }, primitiveType: .triangles,
                                         primitiveCount: indices.count / 3, bytesPerIndex: 4)
        let g = SCNGeometry(sources: [source(positions, .vertex), source(normals, .normal), source(colors, .color)],
                            elements: [element])
        g.materials = [material]
        return g
    }

    /// As above, with a wind weight per vertex (0 at the root of a plant).
    func swayingGeometry(_ material: SCNMaterial) -> SCNGeometry {
        let plain = geometry(material)
        guard sway.count == positions.count else { return plain }
        let wind = SCNGeometrySource(textureCoordinates: sway.map { CGPoint(x: CGFloat($0), y: 0) })
        let g = SCNGeometry(sources: plain.sources + [wind], elements: plain.elements)
        g.materials = [material]
        return g
    }
}

enum Materials {
    /// Soft light around the edges, as on felt and modelling clay.
    private static let rim = """
    #pragma body
    float3 n = normalize(_surface.normal);
    float3 v = normalize(_surface.view);
    float rim = pow(1.0 - saturate(dot(n, v)), 3.0);
    _output.color.rgb += rim * 0.20 * (_surface.diffuse.rgb + 0.15);
    """

    static func clay(_ tint: NSColor = .white, rough: CGFloat = 0.62, metal: CGFloat = 0, glow: NSColor? = nil) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = tint
        m.roughness.contents = rough
        m.metalness.contents = metal
        if let glow { m.emission.contents = glow }
        m.shaderModifiers = [.fragment: rim]
        return m
    }

    static func glow(_ color: NSColor, _ strength: CGFloat = 1) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = color
        m.diffuse.intensity = strength
        return m
    }

    /// A lamp: bright, but still shaded, so it keeps its shape in daylight.
    static func lamp(_ color: UInt32, _ strength: CGFloat = 0.55) -> SCNMaterial {
        let m = clay(Paint.ns(color), rough: 0.25, glow: Paint.ns(color))
        m.emission.intensity = strength
        return m
    }

    static func glass(_ color: NSColor, _ opacity: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.roughness.contents = 0.05
        m.metalness.contents = 0.0
        m.transparency = opacity
        m.transparencyMode = .dualLayer
        m.isDoubleSided = true
        return m
    }
}

/// Sculpts each model once and hands out cheap copies.
enum Workshop {
    private static var meshes: [String: Mesh] = [:]
    private static var geometries: [String: SCNGeometry] = [:]
    private static let lock = NSLock()
    /// Raised while building extras that are only seen from afar.
    static var coarseness: Float = 1
    static func coarse<T>(_ factor: Float, _ build: () -> T) -> T {
        let before = coarseness
        coarseness = factor
        defer { coarseness = before }
        return build()
    }

    static func mesh(_ name: String, cell size: Float, _ build: (inout Clay) -> Void) -> Mesh {
        let key = coarseness == 1 ? name : "\(name)~\(coarseness)"
        let cell = size * coarseness
        lock.lock()
        if let ready = meshes[key] { lock.unlock(); return ready }
        lock.unlock()
        var clay = Clay()
        build(&clay)
        let made = clay.mesh(cell: cell)
        lock.lock(); meshes[key] = made; lock.unlock()
        return made
    }

    /// A node with the sculpted model. `material` is only made the first time
    /// for each `key` + `finish`.
    static func node(_ key: String, cell: Float = 0.016, finish: String = "clay",
                     material: () -> SCNMaterial = { Materials.clay() },
                     _ build: (inout Clay) -> Void) -> SCNNode {
        let id = key + "/" + finish + (coarseness == 1 ? "" : "~\(coarseness)")
        lock.lock()
        let ready = geometries[id]
        lock.unlock()
        if let ready { return SCNNode(geometry: ready) }
        let geometry = mesh(key, cell: cell, build).geometry(material())
        lock.lock(); geometries[id] = geometry; lock.unlock()
        return SCNNode(geometry: geometry)
    }
}

extension SCNNode {
    @discardableResult
    func add(_ child: SCNNode, at p: V3 = .zero) -> SCNNode {
        child.simdPosition = p
        addChildNode(child)
        return child
    }
    @discardableResult
    func add(to parent: SCNNode, at p: V3 = .zero) -> Self {
        simdPosition = p
        parent.addChildNode(self)
        return self
    }
    func turned(_ x: Float = 0, _ y: Float = 0, _ z: Float = 0) -> Self {
        simdEulerAngles = V3(x, y, z)
        return self
    }
    /// Looks at a point with the horizon level.
    func gaze(_ p: V3) { simdLook(at: p, up: V3(0, 1, 0), localFront: V3(0, 0, -1)) }
    func scaled(_ s: Float) -> Self { simdScale = V3(repeating: s); return self }
    func casting(_ on: Bool) -> Self {
        castsShadow = on
        enumerateChildNodes { child, _ in child.castsShadow = on }
        return self
    }
}

func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
func mix(_ a: V3, _ b: V3, _ t: Float) -> V3 { a + (b - a) * t }
func smooth(_ t: Float) -> Float { let x = min(1, max(0, t)); return x * x * (3 - 2 * x) }
/// Frame-rate independent easing toward a target.
func follow(_ value: Float, _ target: Float, _ rate: Float, _ dt: Float) -> Float { mix(target, value, exp(-rate * dt)) }
func follow(_ value: V3, _ target: V3, _ rate: Float, _ dt: Float) -> V3 { mix(target, value, exp(-rate * dt)) }

enum Canvas {
    /// Computes every pixel from its place (0...1), on all cores at once.
    static func paint(_ width: Int, _ height: Int, _ color: @escaping (Float, Float) -> V3) -> CGImage {
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        pixels.withUnsafeMutableBufferPointer { out in
            nonisolated(unsafe) let base = out.baseAddress!
            DispatchQueue.concurrentPerform(iterations: height) { y in
                for x in 0..<width {
                    let c = simd_clamp(color((Float(x) + 0.5) / Float(width), (Float(y) + 0.5) / Float(height)), V3(0, 0, 0), V3(1, 1, 1))
                    let i = (y * width + x) * 4
                    for k in 0..<3 { base[i + k] = UInt8(powf(c[k], 1 / 2.2) * 255) } // from linear light to sRGB
                }
            }
        }
        let data = CGDataProvider(data: Data(pixels) as CFData)!
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }

    static func image(_ width: Int, _ height: Int, flipped: Bool = true, _ draw: (CGContext, CGSize) -> Void) -> NSImage {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            .retagging(with: .sRGB)!
        let context = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        if flipped {
            context.cgContext.translateBy(x: 0, y: CGFloat(height))
            context.cgContext.scaleBy(x: 1, y: -1)
        }
        draw(context.cgContext, CGSize(width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: NSSize(width: width, height: height))
        image.addRepresentation(rep)
        return image
    }

    static func gradient(_ c: CGContext, _ stops: [(CGFloat, NSColor)], radial centre: CGPoint, _ radius: CGFloat) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map { $0.1.cgColor } as CFArray,
                           locations: stops.map(\.0))!
        c.drawRadialGradient(g, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: radius, options: [])
    }

    static func gradient(_ c: CGContext, _ stops: [(CGFloat, NSColor)], from: CGPoint, to: CGPoint) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map { $0.1.cgColor } as CFArray,
                           locations: stops.map(\.0))!
        c.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
}
