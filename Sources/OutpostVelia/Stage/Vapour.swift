import SceneKit
import AppKit
import simd
import Forge

/// Everything without a hard edge: dust, smoke, fire, embers and light. Flat
/// sheets that turn to the camera by themselves, in the vertex shader.
enum Vapour {
    /// Turns the sheet to the viewer; `upright` keeps its feet on the ground.
    private static func facing(upright: Bool) -> String {
        """
        #pragma body
        float4 heart = scn_node.modelViewTransform * float4(0.0, 0.0, 0.0, 1.0);
        float3 sx = scn_node.modelTransform[0].xyz, sy = scn_node.modelTransform[1].xyz;
        float2 size = float2(length(sx), length(sy));
        float roll = \(upright ? "0.0" : "atan2(sx.y, sx.x)");
        float2 q = _geometry.position.xy * size;
        q = float2(q.x * cos(roll) - q.y * sin(roll), q.x * sin(roll) + q.y * cos(roll));
        \(upright ? "float3 rise = normalize((scn_frame.viewTransform * float4(0.0, 1.0, 0.0, 0.0)).xyz); heart.xyz += float3(1.0, 0.0, 0.0) * q.x + rise * q.y;" : "heart.xy += q;")
        _geometry.position = scn_node.inverseModelViewTransform * heart;
        """
    }

    private static func sheet(_ m: SCNMaterial, upright: Bool = false) -> SCNGeometry {
        let g = SCNPlane(width: 2, height: 2)
        m.lightingModel = .constant
        m.writesToDepthBuffer = false
        m.isDoubleSided = true
        var modifiers = m.shaderModifiers ?? [:]
        modifiers[.geometry] = facing(upright: upright)
        m.shaderModifiers = modifiers
        g.materials = [m]
        // The sheet turns, so it may reach anywhere in this box.
        g.boundingBox = (SCNVector3(-1.5, -1.5, -1.5), SCNVector3(1.5, 1.5, 1.5))
        return g
    }

    private static func node(_ g: SCNGeometry, order: Int = 20) -> SCNNode {
        let n = SCNNode(geometry: g)
        n.castsShadow = false
        n.renderingOrder = order
        return n
    }

    // MARK: Smoke and dust

    /// A billow: broken up by noise, lit from the upper right.
    private static let billows: [CGImage] = (0..<5).map { k in
        let seed = Float(k) * 13.7, n = 192
        var pixels = [UInt8](repeating: 0, count: n * n * 4)
        func body(_ x: Float, _ y: Float) -> Float {
            let r = simd_length(SIMD2(x, y)), warp = Noise.fbm(V3(x * 1.6 + seed, y * 1.6, 2), 3)
            return simd_clamp((1 - r) * 1.75 + warp * 0.75 + Noise.fbm(V3(x * 4.2, y * 4.2 + seed, 7), 3) * 0.40 - 0.18, 0, 1) * smooth((1 - r) * 3)
        }
        for j in 0..<n { for i in 0..<n {
            let x = (Float(i) + 0.5) / Float(n) * 2 - 1, y = 1 - (Float(j) + 0.5) / Float(n) * 2
            let a = body(x, y), lit = simd_clamp(0.80 + (a - body(x + 0.13, y + 0.17)) * 0.9, 0.58, 1)
            let alpha = smooth(a * 1.35), at = (j * n + i) * 4
            for c in 0..<3 { pixels[at + c] = UInt8(lit * alpha * 255) }
            pixels[at + 3] = UInt8(alpha * 255)
        } }
        return CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: CGDataProvider(data: Data(pixels) as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }

    private static var ready: [String: SCNGeometry] = [:]
    private static func cached(_ key: String, _ make: () -> SCNGeometry) -> SCNGeometry {
        if let g = ready[key] { return g }
        let g = make(); ready[key] = g; return g
    }

    /// One billow of smoke or dust, about one unit in radius. Turn it round z
    /// to make it roll; fade it with `opacity`.
    static func smoke(_ color: UInt32, _ variant: Int = 0) -> SCNNode {
        let k = abs(variant) % billows.count
        return node(cached("smoke\(color)-\(k)") {
            let m = SCNMaterial()
            m.diffuse.contents = billows[k]
            m.multiply.contents = Paint.ns(color)
            m.blendMode = .alpha
            return sheet(m)
        })
    }

    // MARK: Fire and light

    /// Only with a picture on it does a sheet know where its corners are.
    private static let blank = Canvas.image(4, 4) { c, size in c.setFillColor(.white); c.fill(CGRect(origin: .zero, size: size)) }
    private static let flicker = """
    #pragma declaration
    float flameHash(float2 p) {
        uint2 q = uint2(int2(floor(p)));
        uint h = q.x * 374761393u + q.y * 668265263u;
        h = (h ^ (h >> 13)) * 1274126177u;
        return float((h ^ (h >> 16)) & 0xFFFFu) / 65535.0;
    }
    float flameNoise(float2 p) {
        float2 f = fract(p), u = f * f * (3.0 - 2.0 * f), o = floor(p) + 0.5;
        return mix(mix(flameHash(o), flameHash(o + float2(1, 0)), u.x), mix(flameHash(o + float2(0, 1)), flameHash(o + float2(1, 1)), u.x), u.y);
    }
    #pragma body
    float2 uv = _surface.diffuseTexcoord;
    float seed = fract(dot(scn_node.modelTransform[3].xz, float2(0.371, 0.713))) * 40.0;
    float t = scn_frame.time * 1.9 + seed, y = 1.0 - uv.y, x = (uv.x - 0.5) * 2.0;
    float n = flameNoise(float2(x * 2.4 + seed, y * 2.6 - t * 1.5)) * 0.6 + flameNoise(float2(x * 5.6 - seed, y * 5.2 - t * 2.7)) * 0.4;
    float lean = (flameNoise(float2(seed, y * 1.4 - t)) - 0.5) * 1.3 * y;
    float body = 1.0 - smoothstep(0.0, 1.0, abs(x + lean) * mix(1.45, 4.2, y * y));
    float heat = body * (1.28 - y * 1.12) * (0.35 + n * 1.15) * smoothstep(0.0, 0.07, y);
    float a = smoothstep(0.16, 0.52, heat);
    float3 tone = mix(float3(0.62, 0.07, 0.01), float3(1.05, 0.30, 0.035), smoothstep(0.18, 0.62, heat));
    tone = mix(tone, float3(1.35, 0.78, 0.22), smoothstep(0.62, 1.15, heat));
    _output.color = float4(tone * a, 0.0);
    """

    /// A tongue of fire, two units tall, standing on its own origin.
    static func fire() -> SCNNode {
        let n = SCNNode()
        let f = node(cached("fire") {
            let m = SCNMaterial()
            m.diffuse.contents = blank
            m.blendMode = .add
            m.shaderModifiers = [.fragment: flicker]
            return sheet(m, upright: true)
        }, order: 22)
        n.add(f, at: V3(0, 0.95, 0))
        return n
    }

    /// The fire of a rocket engine: wide at its origin, pointing down.
    static func jet() -> SCNNode {
        let n = SCNNode()
        let f = node(cached("jet") {
            let m = SCNMaterial()
            m.diffuse.contents = blank
            m.blendMode = .add
            m.shaderModifiers = [.fragment: flicker.replacingOccurrences(of: "y = 1.0 - uv.y", with: "y = uv.y")]
            return sheet(m, upright: true)
        }, order: 22)
        n.add(f, at: V3(0, -0.95, 0))
        return n
    }

    /// A soft, round light. `core` makes the middle hard, as for a spark.
    static func glow(_ color: UInt32, core: Bool = false) -> SCNNode {
        node(cached("glow\(color)\(core)") {
            let m = SCNMaterial()
            m.diffuse.contents = Canvas.image(128, 128) { c, _ in
                let hot = Paint.ns(color).blended(withFraction: core ? 0.75 : 0, of: .white)!
                Canvas.gradient(c, [(0, hot), (core ? 0.22 : 0.10, Paint.ns(color, core ? 0.85 : 0.75)), (0.45, Paint.ns(color, 0.18)), (1, Paint.ns(color, 0))], radial: CGPoint(x: 64, y: 64), 64)
            }
            m.diffuse.intensity = core ? 1.6 : 1.0
            m.blendMode = .add
            return sheet(m)
        }, order: 24)
    }

    /// A shaft of light, open at both ends, brightest at the foot.
    static func shaft(_ color: UInt32, top: CGFloat, bottom: CGFloat, height: CGFloat, strength: Float = 0.5) -> SCNNode {
        let g = SCNCone(topRadius: top, bottomRadius: bottom, height: height)
        g.radialSegmentCount = 64
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = Canvas.image(4, 4) { c, size in c.setFillColor(Paint.ns(color).cgColor); c.fill(CGRect(origin: .zero, size: size)) }
        m.blendMode = .add
        m.isDoubleSided = true
        m.writesToDepthBuffer = false
        m.shaderModifiers = [.surface: """
        #pragma body
        float y = 1.0 - _surface.diffuseTexcoord.y;
        float face = abs(dot(normalize(_surface.normal), normalize(_surface.view)));
        float bands = 0.82 + 0.18 * sin(y * 26.0 - scn_frame.time * 3.0);
        _surface.diffuse.rgb *= pow(saturate(1.0 - y), 1.6) * pow(saturate(face), 1.4) * bands * \(strength);
        """]
        let clear = SCNMaterial(); clear.colorBufferWriteMask = []; clear.writesToDepthBuffer = false
        g.materials = [m, clear, clear]
        return node(g, order: 18)
    }
}
