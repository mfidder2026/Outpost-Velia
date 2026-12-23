import SceneKit
import AppKit
import simd
import Forge
import GameCore

/// The colours of Velia, borrowed from old science-fiction paperbacks: sand,
/// sage and terracotta under a petrol sky, with enamel-bright machines on top.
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

    /// Vermilion, blue, amber and plum: easy to tell apart, also when colour-blind.
    static let players: [UInt32] = [0xC23B2A, 0x2A6FA8, 0xE09A22, 0x7A4C9C]
    static func player(_ id: Int) -> NSColor { ns(players[id % players.count]) }

    static func resource(_ r: Resource) -> UInt32 {
        switch r {
        case .grain: 0xD9A441
        case .voltite: 0x3CA6A2
        case .ferrite: 0xBF5F38
        case .lumite: 0x9A66C4
        }
    }

    static let ink = hex(0x1E2A33)
    static let white = hex(0xFFFFFF)
    static let cream = hex(0xF1E6CE)
    // What everything the settlers brought along is painted with.
    static let shell = hex(0xD3CBBB), steel = hex(0x7F898F), dark = hex(0x2F3A42), rust = hex(0x8F4A33), signal = hex(0xB85E33), bronze = hex(0x957043), concrete = hex(0xB5AB98)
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
    /// What a surface is made of; decides its grain, sheen and wear.
    enum Grain { case stone, hide, metal, paint, cloth, plain }

    /// A thin edge of sky light on whatever faces up, so shapes stand out.
    private static let rim = """
    #pragma body
    float3 n = normalize(_surface.normal);
    float3 v = normalize(_surface.view);
    float edge = pow(1.0 - saturate(dot(n, v)), 4.0);
    float rimlight = 0.35 + 0.65 * saturate((scn_frame.inverseViewTransform * float4(n, 0.0)).y * 0.5 + 0.5);
    _output.color.rgb += edge * rimlight * 0.11 * (_surface.diffuse.rgb * 0.7 + float3(0.10, 0.12, 0.13));
    """

    /// Solid noise in the model's own space, shared by every grain.
    static let noise = """
    #pragma declaration
    float grainHash(float3 p) {
        uint3 q = uint3(int3(floor(p)));
        uint h = q.x * 374761393u + q.y * 668265263u + q.z * 2147483647u;
        h = (h ^ (h >> 13)) * 1274126177u;
        return float((h ^ (h >> 16)) & 0xFFFFu) / 65535.0;
    }
    float grainNoise(float3 p) {
        float3 f = fract(p), u = f * f * (3.0 - 2.0 * f), o = floor(p) + 0.5;
        return mix(mix(mix(grainHash(o), grainHash(o + float3(1, 0, 0)), u.x), mix(grainHash(o + float3(0, 1, 0)), grainHash(o + float3(1, 1, 0)), u.x), u.y),
                   mix(mix(grainHash(o + float3(0, 0, 1)), grainHash(o + float3(1, 0, 1)), u.x), mix(grainHash(o + float3(0, 1, 1)), grainHash(o + float3(1, 1, 1)), u.x), u.y), u.z);
    }
    // Leans a normal by the slope of a height, measured between neighbouring pixels.
    float3 grainBump(float3 n, float3 at, float h) {
        float3 px = dfdx(at), py = dfdy(at), a = cross(py, n), b = cross(n, px);
        float det = dot(px, a);
        return normalize(abs(det) * n - sign(det) * (dfdx(h) * a + dfdy(h) * b));
    }
    #pragma body
    float3 mp = (scn_node.inverseModelViewTransform * float4(_surface.position, 1.0)).xyz;
    float3 skyward = (scn_frame.inverseViewTransform * float4(_surface.normal, 0.0)).xyz;
    float foot = max(length(dfdx(mp)), length(dfdy(mp)));
    float near = 1.0 - smoothstep(0.004, 0.022, foot), close = 1.0 - smoothstep(0.0015, 0.007, foot);
    """

    private static func surface(_ grain: Grain) -> String? {
        switch grain {
        case .plain: return nil
        case .stone:
            return noise + """
            float a = grainNoise(mp * 9.0), b = grainNoise(mp * 27.0 + 3.0), c = grainNoise(mp * 70.0);
            _surface.normal = grainBump(_surface.normal, _surface.position, (a * 0.016 + b * 0.008 * near + c * 0.003 * close));
            _surface.diffuse.rgb *= 0.84 + 0.20 * a + 0.14 * b * near;
            _surface.roughness = clamp(_surface.roughness + 0.12 * (b - 0.5), 0.05, 1.0);
            """
        case .hide:
            // Wrinkles that run across the body, and pores.
            return noise + """
            float fold = grainNoise(float3(mp.x * 11.0, mp.y * 34.0 + grainNoise(mp * 7.0) * 5.0, mp.z * 11.0));
            float pores = grainNoise(mp * 88.0), patch = grainNoise(mp * 6.0 + 9.0);
            float crease = smoothstep(0.30, 0.0, abs(fold - 0.5));
            _surface.normal = grainBump(_surface.normal, _surface.position, (-crease * 0.0018 + fold * 0.0024) * near + pores * 0.0016 * close);
            _surface.diffuse.rgb *= (0.86 + 0.26 * patch) * (1.0 - 0.14 * crease * near) * (0.95 + 0.10 * pores * close);
            _surface.roughness = clamp(_surface.roughness + 0.22 * (patch - 0.5) + 0.10 * (pores - 0.5) * close, 0.08, 1.0);
            """
        case .metal:
            // Brushed, scratched, and dusty on top: nothing stays new on Velia.
            return noise + """
            float stain = grainNoise(mp * 4.5 + 2.0), brush = grainNoise(float3(mp.x * 22.0, mp.y * 190.0, mp.z * 22.0)), nick = grainNoise(float3(mp.x * 60.0, mp.y * 9.0, mp.z * 60.0) + 5.0);
            float scratch = smoothstep(0.86, 0.93, nick) * near;
            _surface.diffuse.rgb *= (0.82 + 0.30 * stain) * (1.0 - 0.10 * (brush - 0.5) * close);
            _surface.diffuse.rgb = mix(_surface.diffuse.rgb, _surface.diffuse.rgb * 1.35 + 0.05, scratch * 0.5);
            _surface.roughness = clamp(_surface.roughness + 0.36 * (stain - 0.45) + 0.12 * (brush - 0.5) * close - 0.10 * scratch, 0.10, 1.0);
            float dust = smoothstep(0.45, 0.95, skyward.y) * (0.30 + 0.70 * stain) * 0.42;
            _surface.diffuse.rgb = mix(_surface.diffuse.rgb, float3(0.52, 0.36, 0.20), dust);
            _surface.roughness = mix(_surface.roughness, 0.95, dust); _surface.metalness *= 1.0 - dust;
            """
        case .paint:
            // Enamel over steel, chipped where it has been knocked.
            return noise + """
            float stain = grainNoise(mp * 3.2 + 2.0), fine = grainNoise(mp * 42.0), run = grainNoise(float3(mp.x * 13.0, mp.y * 1.6, mp.z * 13.0) + 4.0);
            float chip = smoothstep(0.835, 0.865, grainNoise(mp * 30.0 + 11.0) * 0.70 + fine * 0.30) * near * 0.8;
            _surface.normal = grainBump(_surface.normal, _surface.position, -chip * 0.004 + fine * 0.0010 * close);
            _surface.diffuse.rgb *= (0.88 + 0.16 * stain) * (1.0 - 0.16 * smoothstep(0.62, 0.85, run) * (1.0 - abs(skyward.y)));
            _surface.diffuse.rgb = mix(_surface.diffuse.rgb, float3(0.13, 0.12, 0.11), chip * 0.8);
            _surface.metalness = mix(_surface.metalness, 0.6, chip);
            float dust = smoothstep(0.40, 0.95, skyward.y) * (0.25 + 0.75 * stain) * 0.40;
            _surface.diffuse.rgb = mix(_surface.diffuse.rgb, float3(0.52, 0.36, 0.20), dust);
            _surface.roughness = clamp(mix(_surface.roughness + 0.30 * (stain - 0.5), 0.95, dust), 0.10, 1.0);
            """
        case .cloth:
            // A coarse weave with worn folds.
            return noise + """
            float wear = grainNoise(mp * 6.0), crumple = grainNoise(mp * 17.0 + 4.0);
            float3 w = mp * 260.0;
            float weave = sin(w.x + w.z) * sin(w.y) * 0.5 + 0.5;
            _surface.normal = grainBump(_surface.normal, _surface.position, crumple * 0.0060 * near + weave * 0.0007 * close);
            _surface.diffuse.rgb *= (0.80 + 0.28 * wear) * (0.94 + 0.10 * weave * close);
            _surface.roughness = clamp(0.80 + 0.2 * crumple, 0.0, 1.0);
            """
        }
    }

    static func clay(_ tint: NSColor = .white, rough: CGFloat = 0.62, metal: CGFloat = 0, glow: NSColor? = nil, grain: Grain = .plain) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = tint
        m.roughness.contents = rough
        m.metalness.contents = metal
        if let glow { m.emission.contents = glow }
        m.shaderModifiers = [.fragment: rim]
        if let detail = surface(grain) { m.shaderModifiers?[.surface] = detail }
        return m
    }

    /// Painted sheet metal.
    static func enamel() -> SCNMaterial { clay(.white, rough: 0.44, metal: 0.12, grain: .paint) }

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
                     material: () -> SCNMaterial = { Materials.clay(.white, rough: 0.72, grain: .stone) },
                     _ build: (inout Clay) -> Void) -> SCNNode {
        let id = key + "/" + finish + (coarseness == 1 ? "" : "~\(coarseness)")
        lock.lock()
        let ready = geometries[id]
        lock.unlock()
        let geometry = ready ?? mesh(key, cell: cell, build).geometry(material())
        if ready == nil { lock.lock(); geometries[id] = geometry; lock.unlock() }
        let n = SCNNode(geometry: geometry)
        n.name = key
        return n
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

/// The two typefaces of the game, as used for signs in the world.
enum Lettering {
    static func sign(_ size: CGFloat) -> NSFont { NSFont(name: "Futura-Bold", size: size) ?? .systemFont(ofSize: size, weight: .heavy) }
    /// Plates in the world: lighter, with air between the letters.
    static func plate(_ size: CGFloat) -> NSFont { NSFont(name: "AvenirNext-DemiBold", size: size) ?? .systemFont(ofSize: size, weight: .semibold) }
}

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

    /// As `paint`, but the values are written down as they are.
    static func raw(_ width: Int, _ height: Int, _ color: (Int, Int) -> V3) -> CGImage {
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height { for x in 0..<width {
            let c = simd_clamp(color(x, y), V3(0, 0, 0), V3(1, 1, 1))
            for k in 0..<3 { pixels[(y * width + x) * 4 + k] = UInt8((c[k] * 255).rounded()) }
        } }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: CGDataProvider(data: Data(pixels) as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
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

    static func gradient(_ c: CGContext, _ stops: [(CGFloat, NSColor)], from: CGPoint, to: CGPoint, within: CGRect) {
        c.saveGState(); c.clip(to: within); gradient(c, stops, from: from, to: to); c.restoreGState()
    }

    static func gradient(_ c: CGContext, _ stops: [(CGFloat, NSColor)], from: CGPoint, to: CGPoint) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map { $0.1.cgColor } as CFArray,
                           locations: stops.map(\.0))!
        c.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
}
