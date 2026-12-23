import SceneKit
import simd
import Forge
import GameCore

/// The lay of the land. One height function serves the ground mesh, the
/// settlers' feet and everything that stands on it.
enum Terrain3D {
    static let tile: Float = 5
    static let halfWidth: Float = 20, halfDepth: Float = 15
    static let townHalf: Float = 5

    static func centre(row: Int, col: Int) -> SIMD2<Float> {
        SIMD2((Float(col) - 3.5) * tile, (Float(row) - 2.5) * tile)
    }

    /// The cell under a point on the map; nil outside the 8 x 6 grid.
    static func cell(_ p: SIMD2<Float>) -> (row: Int, col: Int)? {
        let col = Int(((p.x + halfWidth) / tile).rounded(.down)), row = Int(((p.y + halfDepth) / tile).rounded(.down))
        return (0..<MapGen.columns).contains(col) && (0..<MapGen.rows).contains(row) ? (row, col) : nil
    }

    // MARK: Features

    private static let peaks: [(SIMD2<Float>, Float, Float)] = {
        var out: [(SIMD2<Float>, Float, Float)] = []
        for cell in MapGen.mountainCells.sorted() {
            let c = centre(row: cell / MapGen.columns, col: cell % MapGen.columns)
            let n = Float(cell)
            // Peaks stay near the edges of a plot, so a hauler fits between.
            out.append((c + SIMD2(-1.35, -1.45), 1.75, 1.9 + 0.5 * sin(n * 1.7)))
            out.append((c + SIMD2(1.45, -1.30), 1.50, 1.5 + 0.4 * cos(n * 2.3)))
            out.append((c + SIMD2(1.55, 1.55), 1.05, 0.65))
        }
        // The ridge carries on beyond the map.
        for (x, z, r, h) in [(Float(-23), Float(-14), Float(4), Float(3.2)), (-18, -19, 4.5, 4.2), (-25, -7, 3.5, 2.4), (-22, 13, 4, 3.0), (-16, 19, 4.5, 3.6),
                             (23, 13, 4, 3.4), (17, 19, 4.5, 4.0), (24, 6, 3, 2.0), (8, 21, 4, 2.4), (-30, -18, 7, 6), (30, 20, 7, 6), (-2, -27, 6, 3.2), (12, -24, 6, 3.6)] {
            out.append((SIMD2(x, z), r, h))
        }
        return out
    }()

    /// The stream runs from a spring in the hills to a lake in the north.
    static let stream: [SIMD2<Float>] = [SIMD2(13.6, 11.6), SIMD2(12.0, 8.6), SIMD2(13.2, 5.6), SIMD2(11.7, 2.4), SIMD2(13.1, -0.8), SIMD2(11.9, -3.8), SIMD2(12.5, -6.6)]
    private static let streamPath: [V3] = Clay.spline(stream.map { V3($0.x, 0, $0.y) }, steps: 5)

    /// Distance to the water's edge; negative is in the water.
    static func shore(_ p: SIMD2<Float>) -> Float {
        var d = simd_distance(p, SIMD2(12.6, -8.0)) - 1.75
        for i in 0..<(streamPath.count - 1) {
            let a = SIMD2(streamPath[i].x, streamPath[i].z), b = SIMD2(streamPath[i + 1].x, streamPath[i + 1].z)
            let ab = b - a, t = simd_clamp(simd_dot(p - a, ab) / simd_dot(ab, ab), 0, 1)
            let w = 0.62 + 0.30 * Float(i) / Float(streamPath.count)
            d = min(d, simd_distance(p, a + ab * t) - w)
        }
        return d + 0.10 * Noise.value(V3(p.x * 1.3, 0, p.y * 1.3))
    }

    static func rockiness(_ p: SIMD2<Float>) -> Float {
        var sum: Float = 0
        for (c, r, _) in peaks {
            let d = simd_distance(p, c) / r
            if d < 1.3 { sum = max(sum, 1 - smooth((d - 0.75) / 0.55)) }
        }
        return sum
    }

    static func planet(_ p: SIMD2<Float>) -> Float { -simd_length_squared(p) / 300 }
    static let waterLevel: Float = -0.16

    static func height(_ x: Float, _ z: Float) -> Float {
        let p = SIMD2(x, z)
        var h = Noise.fbm(V3(x * 0.16, 0, z * 0.16), 3) * 0.42
        // Haven stands on level ground.
        let town = max(abs(x), abs(z))
        h *= smooth((town - 4.6) / 2.2)
        let far = max(0, simd_length(p) - 24)
        h += Noise.fbm(V3(x * 0.07, 4, z * 0.07), 3) * min(5, far * 0.22)
        for (c, r, top) in peaks {
            let d = simd_distance(p, c) / r
            if d < 1.15 {
                // Table mountains: stepped sides and a worn top. On the map they
                // are gentler, so a hauler can still work between them.
                let wild = smooth((r - 1.9) / 1.2)
                let ragged = mix(0.22, 0.24, wild) * Noise.fbm(V3(x * 0.62, top, z * 0.62), 3) * smooth((1.15 - d) / 0.25)
                let k = max(0, 1 - d / 1.15 + ragged)
                let worn = 1 + (0.10 + 0.14 * wild) * Noise.fbm(V3(x * 0.45, top + 5, z * 0.45), 2)
                h = max(h, h * 0.4 + worn * mix(top * smooth(min(1, k * mix(1.25, 1.55, wild))), terrace(top * smooth(min(1, k * mix(1.45, 1.75, wild))), top * 0.32), 0.35 + 0.5 * wild))
            }
        }
        let s = shore(p)
        if s < 0.9 { h = mix(min(h, waterLevel - 0.05 + s * 0.55), h, smooth((s + 0.15) / 1.05)) }
        if s > 0.25 { h = max(h, waterLevel + 0.10) } // no puddles outside the stream
        return h + planet(p)
    }

    /// Turns a slope into steps, the way wind leaves layered stone behind.
    private static func terrace(_ h: Float, _ step: Float) -> Float {
        let q = h / step, f = q.rounded(.down)
        return (f + mix(q - f, smooth((q - f - 0.2) / 0.6), 0.85)) * step
    }

    static func ground(_ p: SIMD2<Float>) -> V3 { V3(p.x, height(p.x, p.y), p.y) }

    /// Wading and climbing are slow work.
    static func isRough(_ p: SIMD2<Float>) -> Bool { shore(p) < 0.1 || rockiness(p) > 0.55 }

    // MARK: Mesh

    /// How much of the ground here is bare rock.
    private static func bare(_ x: Float, _ z: Float, _ slope: Float) -> Float {
        let p = SIMD2(x, z), rock = rockiness(p)
        return rock > 0 && shore(p) > 0.2 ? simd_clamp((rock - 0.12) * 2.0 + (slope - 0.35) * 0.8, 0, 1) : 0
    }

    /// Dry steppe: ochre and pale dust, with sage in the hollows.
    static func steppe(_ x: Float, _ z: Float, _ patch: Float) -> V3 {
        var c = mix(Paint.hex(0xB98C57), Paint.hex(0xD9BC8A), smooth(patch * 1.4 + 0.5))
        c = mix(c, Paint.hex(0xA8663F), smooth((Noise.fbm(V3(x * 0.11 + 21, 8, z * 0.11), 3) - 0.06) * 4) * 0.45)
        c = mix(c, Paint.hex(0x8B936C), smooth((Noise.fbm(V3(x * 0.16 + 9, 3, z * 0.16), 3) + 0.02) * 2.8) * 0.80)
        return mix(c, Paint.hex(0x66785A), smooth((Noise.fbm(V3(x * 0.24 + 3, 6, z * 0.24), 2) - 0.12) * 3) * 0.50)
    }

    private static func colour(_ x: Float, _ z: Float, _ h: Float, _ slope: Float) -> V3 {
        let p = SIMD2(x, z)
        let patch = Noise.fbm(V3(x * 0.33, 1, z * 0.33), 3), fine = Noise.value(V3(x * 1.9, 2, z * 1.9))
        var c = steppe(x, z, patch) * (1 + fine * 0.05)
        let s = shore(p)
        if s < 0.85 { c = mix(mix(Paint.hex(0x2E5F63), Paint.hex(0xCDB588), smooth((s + 0.30) / 0.32)), c, smooth((s - 0.22) / 0.45)) }
        // The trodden earth around Haven's landing field and along its paths.
        let r = max(abs(x), abs(z))
        if r < 6.2 {
            let plaza = simd_length(SIMD2(x * 0.92, (z - 0.4))) - 3.6 + 0.25 * Noise.value(V3(x, 8, z))
            let path = min(abs(x + 0.2 * sin(z)), abs(z - 0.6 + 0.2 * sin(x))) - 0.55
            let paved = min(plaza, max(path, r - 5.2))
            if paved < 0.5 {
                c = mix(Paint.hex(0xB49B74), c, smooth(paved / 0.35))
            }
        }
        return simd_clamp(c, .zero, V3(1, 1, 1))
    }

    static let mesh: Mesh = {
        let n = 421
        func place(_ i: Int) -> Float {
            let u = Float(i) / Float(n - 1) * 2 - 1
            return 27 * u + 43 * u * u * u * u * u
        }
        let axis = (0..<n).map(place)
        var mesh = Mesh()
        var heights = [Float](repeating: 0, count: n * n)
        heights.withUnsafeMutableBufferPointer { buffer in
            nonisolated(unsafe) let out = buffer
            DispatchQueue.concurrentPerform(iterations: n) { j in for i in 0..<n { out[j * n + i] = height(axis[i], axis[j]) } }
        }
        mesh.positions = [V3](repeating: .zero, count: n * n)
        mesh.normals = mesh.positions; mesh.colors = mesh.positions; mesh.sway = heights
        var positions = mesh.positions, normals = mesh.normals, colors = mesh.colors, stone = mesh.sway
        positions.withUnsafeMutableBufferPointer { pb in normals.withUnsafeMutableBufferPointer { nb in colors.withUnsafeMutableBufferPointer { cb in stone.withUnsafeMutableBufferPointer { sb in
            nonisolated(unsafe) let po = pb, no = nb, co = cb, so = sb
            let all = heights
            DispatchQueue.concurrentPerform(iterations: n) { j in
                for i in 0..<n {
                    let a = max(0, i - 1), b = min(n - 1, i + 1), c = max(0, j - 1), d = min(n - 1, j + 1)
                    let h = all[j * n + i]
                    let dx = (all[j * n + b] - all[j * n + a]) / (axis[b] - axis[a]), dz = (all[d * n + i] - all[c * n + i]) / (axis[d] - axis[c])
                    let hollow = (all[j * n + b] + all[j * n + a] + all[d * n + i] + all[c * n + i]) / 4 - h
                    po[j * n + i] = V3(axis[i], h, axis[j])
                    no[j * n + i] = simd_normalize(V3(-dx, 1, -dz))
                    co[j * n + i] = colour(axis[i], axis[j], h, simd_length(SIMD2(dx, dz))) * (1 - simd_clamp(hollow * 3.5, 0, 0.35))
                    so[j * n + i] = bare(axis[i], axis[j], simd_length(SIMD2(dx, dz)))
                }
            }
        } } } }
        mesh.positions = positions; mesh.normals = normals; mesh.colors = colors; mesh.sway = stone
        mesh.indices.reserveCapacity((n - 1) * (n - 1) * 6)
        for j in 0..<(n - 1) { for i in 0..<(n - 1) {
            let a = UInt32(j * n + i), b = a + 1, c = a + UInt32(n), d = c + 1
            mesh.indices += [a, c, b, b, c, d]
        } }
        return mesh
    }()

    /// Sand with ripples, gravel and cracked crust; and, where the mesh says so,
    /// layered rock. All of it is worked out per pixel, so it stays crisp from
    /// the ground up to the overview.
    static func groundMaterial(layered: Bool = false) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = NSColor.white
        m.roughness.contents = 0.95
        func rgb(_ v: UInt32) -> String { let c = Paint.hex(v); return "float3(\(c.x), \(c.y), \(c.z))" }
        let layers = [0x97553A, 0xB5764D, 0x7C4330, 0xC79A72, 0x9D5E41, 0xD1B086, 0x874A35].map { rgb(UInt32($0)) }.joined(separator: ", ")
        m.shaderModifiers = [.geometry: """
        #pragma varyings
        float rock;
        #pragma body
        out.rock = \(layered ? "_geometry.texcoords[0].x" : "0.0");
        """, .surface: """
        #pragma varyings
        float rock;
        #pragma declaration
        float landHash(float2 p) {
            uint2 q = uint2(int2(floor(p)));
            uint h = q.x * 374761393u + q.y * 668265263u;
            h = (h ^ (h >> 13)) * 1274126177u;
            return float((h ^ (h >> 16)) & 0xFFFFu) / 65535.0;
        }
        float landNoise(float2 p) {
            float2 f = fract(p), u = f * f * (3.0 - 2.0 * f), o = floor(p) + 0.5;
            return mix(mix(landHash(o), landHash(o + float2(1, 0)), u.x), mix(landHash(o + float2(0, 1)), landHash(o + float2(1, 1)), u.x), u.y);
        }
        float landFbm(float2 p) {
            return landNoise(p) * 0.52 + landNoise(p * 2.07 + 3.1) * 0.28 + landNoise(p * 4.21 + 7.7) * 0.20;
        }
        // Distance to the nearest stone, to the crack between plates, and which one it is.
        float3 landCells(float2 p) {
            float2 o = floor(p);
            float a = 9.0, b = 9.0, id = 0.0;
            for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
                float2 c = o + float2(i, j) + 0.5;
                float2 at = c - 0.5 + float2(landHash(c), landHash(c + 37.2));
                float d = distance(p, at);
                if (d < a) { b = a; a = d; id = landHash(c + 91.4); } else if (d < b) { b = d; }
            }
            return float3(a, b - a, id);
        }
        float3 landBump(float3 n, float3 at, float h) {
            float3 px = dfdx(at), py = dfdy(at), a = cross(py, n), b = cross(n, px);
            float det = dot(px, a);
            return normalize(abs(det) * n - sign(det) * (dfdx(h) * a + dfdy(h) * b));
        }
        #pragma body
        float3 wp = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).xyz;
        float3 up = normalize((scn_frame.inverseViewTransform * float4(_surface.normal, 0.0)).xyz);
        float foot = max(length(dfdx(wp)), length(dfdy(wp)));
        float near = 1.0 - smoothstep(0.02, 0.09, foot), close = 1.0 - smoothstep(0.006, 0.025, foot);
        float rock = smoothstep(0.25, 0.75, in.rock);
        float broad = landFbm(wp.xz * 0.8), mid = landFbm(wp.xz * 3.3 + 11.0), fine = landNoise(wp.xz * 19.0) * 0.6 + landNoise(wp.xz * 47.0) * 0.4;
        float lift = 0.0;
        if (rock < 0.99) {
            float3 land = _surface.diffuse.rgb;
            float green = smoothstep(-0.02, 0.06, land.g - land.r * 0.80);
            // Wind ripples on open sand.
            float calm = smoothstep(0.42, 0.60, broad) * (1.0 - green);
            float wave = sin((wp.x * 0.86 + wp.z * 0.5) * 17.0 + mid * 7.0 + broad * 12.0);
            lift += (0.5 + 0.5 * wave) * 0.016 * calm * near;
            land *= 1.0 + wave * 0.045 * calm * near;
            // A dry crust, split into plates.
            float3 crust = landCells(wp.xz * 1.7 + mid * 0.35);
            float dry = smoothstep(0.50, 0.36, broad) * (1.0 - 0.6 * green) * near;
            float split = (1.0 - smoothstep(0.0, 0.055, crust.y)) * dry;
            land *= (1.0 - 0.34 * split) * (1.0 + (crust.z - 0.5) * 0.10 * dry);
            lift -= split * 0.007;
            // Gravel.
            float3 grit = landCells(wp.xz * 7.5 + 5.0);
            float stone = step(0.80, grit.z) * (1.0 - smoothstep(0.16, 0.24, grit.x)) * smoothstep(0.35, 0.62, mid) * near;
            lift += stone * (0.013 - grit.x * 0.04);
            land = mix(land, mix(\(rgb(0x7C5A44)), \(rgb(0xC2AA86)), fract(grit.z * 17.0)), stone * 0.85);
            // Tufts of low growth where it is green.
            float moss = smoothstep(0.30, 0.86, landFbm(wp.xz * 8.5 + 2.0)) * green;
            land = mix(land, land * float3(0.80, 0.90, 0.70), moss * 0.8);
            lift += moss * 0.006 * near + fine * 0.006 * close + mid * 0.02 * near;
            land *= (0.80 + 0.30 * broad + 0.12 * mid) * (0.95 + 0.10 * fine * close);
            _surface.diffuse.rgb = land;
        }
        if (rock > 0.01) {
            float high = wp.y + dot(wp.xz, wp.xz) / 300.0;
            float wave = (landFbm(wp.xz * 0.45) - 0.5) * 0.55 + sin(wp.x * 0.7 + sin(wp.z * 0.5) * 1.3) * 0.06;
            float rough = landNoise(float2(wp.x + wp.z, high * 3.0) * 3.1);
            float at = high * 3.0 + wave * 3.0 + (rough - 0.5) * 0.16 + 21.0;
            float3 bands[7] = { \(layers) };
            int k = int(floor(at));
            float s = at - floor(at);
            float3 stone = mix(bands[k % 7], bands[(k + 1) % 7], smoothstep(0.80, 1.0, s));
            float thin = landNoise(float2(high * 34.0 + wave * 30.0, floor((wp.x - wp.z) * 0.4)));
            stone *= 0.86 + 0.26 * thin;
            float ledge = smoothstep(0.12, 0.0, abs(s - 0.80));
            stone *= 1.0 - 0.34 * ledge;
            // Gullies worn by what little rain there is, and varnish running down.
            float side = wp.x * 0.8 + wp.z * 0.6, across = wp.z * 0.8 - wp.x * 0.6;
            float gully = landFbm(float2(side * 2.3 + across * 1.1, high * 0.55));
            stone *= 0.74 + 0.48 * gully;
            stone = mix(stone, stone * float3(0.50, 0.46, 0.48), smoothstep(0.60, 0.78, landFbm(float2((side - across) * 3.1, high * 0.35 + 9.0))) * 0.6);
            float flatness = smoothstep(0.78, 0.95, up.y);
            stone = mix(stone, mix(\(rgb(0xB98A5E)), \(rgb(0xD2B68C)), mid), flatness * 0.85);
            stone *= 0.86 + 0.28 * fine * near + 0.06;
            float far = 1.0 - smoothstep(0.025, 0.11, foot);
            float relief = (s * 0.05 - ledge * 0.03 + gully * 0.16) * (1.0 - flatness) * far + mid * 0.05 * far + fine * 0.012 * close;
            lift = mix(lift, relief, rock);
            _surface.diffuse.rgb = mix(_surface.diffuse.rgb, stone, rock);
        }
        _surface.normal = landBump(_surface.normal, _surface.position, lift);
        // Clouds pass over the plain.
        float shade = smoothstep(0.50, 0.70, landFbm(wp.xz * 0.040 + float2(scn_frame.time * 0.010, scn_frame.time * 0.004)));
        _surface.diffuse.rgb *= 1.0 - 0.30 * shade;
        """]
        return m
    }

    /// Haven's landing field: cast concrete plates with painted markings.
    static func plaza() -> SCNNode {
        let size = 2048
        let image = Canvas.image(size, size) { c, s in
            var rng = RNG(seed: 3)
            func r(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * CGFloat(rng.next(int: 1000)) / 1000 }
            let unit = s.width / 12.4
            c.translateBy(x: s.width / 2, y: s.height / 2 - 0.2 * unit)
            let tones: [UInt32] = [0xA89C87, 0x9F937E, 0xB1A590, 0x978B77, 0xABA08B]
            let seam = Paint.ns(0x57503F)
            func wedge(_ r0: CGFloat, _ r1: CGFloat, _ a0: CGFloat, _ a1: CGFloat) -> CGPath {
                let p = CGMutablePath()
                p.addArc(center: .zero, radius: r1 * unit, startAngle: a0, endAngle: a1, clockwise: false)
                p.addArc(center: .zero, radius: max(0.001, r0) * unit, startAngle: a1, endAngle: a0, clockwise: true)
                p.closeSubpath(); return p
            }
            func slab(_ path: CGPath) {
                c.setFillColor(Paint.ns(tones[rng.next(int: tones.count)]).cgColor); c.addPath(path); c.fillPath()
                c.setStrokeColor(seam.cgColor); c.setLineWidth(5); c.addPath(path); c.strokePath()
            }
            // Four causeways, then the round field over them.
            for k in 0..<4 {
                c.saveGState(); c.rotate(by: CGFloat(k) * .pi / 2)
                var y: CGFloat = 3.3
                while y < 5.7 { slab(CGPath(rect: CGRect(x: -0.56 * unit, y: y * unit, width: 1.12 * unit, height: 0.78 * unit), transform: nil)); y += 0.8 }
                c.restoreGState()
            }
            c.setFillColor(Paint.ns(0x7A705E).cgColor); c.fillEllipse(in: CGRect(x: -3.95 * unit, y: -3.95 * unit, width: 7.9 * unit, height: 7.9 * unit))
            for (r0, r1, n, turn) in [(CGFloat(0), CGFloat(1.15), 6, CGFloat(0)), (1.15, 2.05, 12, 0.13), (2.05, 2.95, 18, 0), (2.95, 3.82, 24, 0.08)] {
                for i in 0..<n { slab(wedge(r0, r1, CGFloat(i) / CGFloat(n) * 2 * .pi + turn, CGFloat(i + 1) / CGFloat(n) * 2 * .pi + turn)) }
            }
            // Wear, oil and scorch marks.
            for _ in 0..<900 {
                let a = r(0, 2 * .pi), q = 3.75 * sqrt(r(0, 1)) * unit, w = r(2, 10)
                c.setFillColor(Paint.ns(rng.next(int: 2) == 0 ? 0x7D725E : 0xF4ECDA, 0.22).cgColor); c.fillEllipse(in: CGRect(x: cos(a) * q, y: sin(a) * q, width: w, height: w * r(0.5, 1)))
            }
            for _ in 0..<9 { let a = r(0, 2 * .pi), q = r(0.5, 3.2) * unit; Canvas.gradient(c, [(0, Paint.ns(0x6B5F4C, 0.20)), (1, Paint.ns(0x6B5F4C, 0))], radial: CGPoint(x: cos(a) * q, y: sin(a) * q), r(0.3, 0.8) * unit) }
            // Painted rings, ticks like a compass and the name of the place.
            let paint = Paint.ns(0xB8532A, 0.80)
            c.setStrokeColor(paint.cgColor)
            c.setLineWidth(0.10 * unit); c.strokeEllipse(in: CGRect(x: -3.45 * unit, y: -3.45 * unit, width: 6.9 * unit, height: 6.9 * unit))
            c.setLineWidth(0.035 * unit); c.strokeEllipse(in: CGRect(x: -3.28 * unit, y: -3.28 * unit, width: 6.56 * unit, height: 6.56 * unit))
            for i in 0..<48 {
                let a = CGFloat(i) / 48 * 2 * .pi, long: CGFloat = i % 4 == 0 ? 0.30 : 0.14
                c.setLineWidth((i % 4 == 0 ? 0.06 : 0.03) * unit)
                c.move(to: CGPoint(x: cos(a) * 3.28 * unit, y: sin(a) * 3.28 * unit)); c.addLine(to: CGPoint(x: cos(a) * (3.28 - long) * unit, y: sin(a) * (3.28 - long) * unit)); c.strokePath()
            }
            c.saveGState()
            c.scaleBy(x: 1, y: -1)
            let name = NSAttributedString(string: "HAVEN", attributes: [.font: Lettering.sign(0.46 * unit), .foregroundColor: Paint.ns(0xEFE6D0, 0.75), .kern: 0.12 * unit])
            let w = name.size()
            name.draw(at: CGPoint(x: -w.width / 2, y: -2.82 * unit))
            c.restoreGState()
        }
        let plane = SCNPlane(width: 12.4, height: 12.4)
        plane.widthSegmentCount = 24; plane.heightSegmentCount = 24
        let m = Materials.clay(.white, rough: 0.82, grain: .stone)
        m.diffuse.contents = image
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 8
        m.shaderModifiers?[.geometry] = """
        #pragma body
        _geometry.position.z = -dot(_geometry.position.xy, _geometry.position.xy) / 300.0;
        """
        plane.materials = [m]
        let n = SCNNode(geometry: plane)
        n.simdEulerAngles = V3(-.pi / 2, 0, 0)
        n.simdPosition = V3(0, 0.025, 0.6)
        n.castsShadow = false
        return n
    }

    /// Survey lines between the plots, with a cross at every corner.
    static func gridLines() -> SCNNode {
        var mesh = Mesh()
        func strip(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ width: Float, _ steps: Int) {
            let d = simd_normalize(b - a), s = SIMD2(-d.y, d.x) * width, base = UInt32(mesh.positions.count)
            for i in 0...steps {
                let p = a + (b - a) * Float(i) / Float(steps)
                let h = max(height(p.x, p.y), waterLevel + planet(p) + 0.03) + 0.045
                for o in [p - s, p + s] { mesh.positions.append(V3(o.x, h, o.y)); mesh.normals.append(V3(0, 1, 0)); mesh.colors.append(V3(1, 1, 1)) }
                if i < steps { let q = base + UInt32(i * 2); mesh.indices += [q, q + 1, q + 2, q + 1, q + 3, q + 2] }
            }
        }
        func line(_ a: SIMD2<Float>, _ b: SIMD2<Float>) {
            strip(a, b, 0.012, 30)
            let d = simd_normalize(b - a) * 0.34
            strip(a, a + d, 0.030, 4); strip(b - d, b, 0.030, 4)
        }
        for row in 0...MapGen.rows { for col in 0..<MapGen.columns {
            if row == 3 && MapGen.townCols.contains(col) { continue }
            let a = centre(row: row, col: col) - tile / 2
            line(a, a + SIMD2(tile, 0))
        } }
        for col in 0...MapGen.columns { for row in 0..<MapGen.rows {
            if col == 4 && MapGen.townRows.contains(row) { continue }
            let a = centre(row: row, col: col) - tile / 2
            line(a, a + SIMD2(0, tile))
        } }
        let m = Materials.glow(Paint.ns(0xFFF3D6), 0.95); m.isDoubleSided = true; m.transparency = 0.55
        let n = SCNNode(geometry: mesh.geometry(m)); n.castsShadow = false
        return n
    }

    static func water() -> SCNNode {
        let plane = SCNPlane(width: 9, height: 26)
        plane.widthSegmentCount = 40; plane.heightSegmentCount = 110
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = Paint.ns(0x1E5C64)
        m.roughness.contents = 0.10
        m.metalness.contents = 0.0
        m.transparency = 0.82
        m.shaderModifiers = [.geometry: """
        #pragma body
        float2 w = _geometry.position.xy;
        _geometry.position.z = -(w.x + 12.5) * (w.x + 12.5) / 300.0 - w.y * w.y / 300.0;
        """, .surface: """
        #pragma declaration
        float pondHash(float2 p) {
            uint2 q = uint2(int2(floor(p)));
            uint h = q.x * 374761393u + q.y * 668265263u;
            h = (h ^ (h >> 13)) * 1274126177u;
            return float((h ^ (h >> 16)) & 0xFFFFu) / 65535.0;
        }
        float pondNoise(float2 p) {
            float2 f = fract(p), u = f * f * (3.0 - 2.0 * f), o = floor(p) + 0.5;
            return mix(mix(pondHash(o), pondHash(o + float2(1, 0)), u.x), mix(pondHash(o + float2(0, 1)), pondHash(o + float2(1, 1)), u.x), u.y);
        }
        float pond(float2 p, float t) {
            return pondNoise(p * 2.2 + float2(t * 0.25, -t * 0.80)) * 0.55 + pondNoise(p * 5.1 + float2(-t * 0.45, -t * 1.20)) * 0.30 + pondNoise(p * 11.0 + float2(t * 0.6, -t * 1.6)) * 0.15;
        }
        #pragma body
        float3 wp = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).xyz;
        float t = scn_frame.time;
        float e = 0.03, h = pond(wp.xz, t);
        float3 tilt = normalize(float3(h - pond(wp.xz + float2(e, 0), t), e * 5.5, h - pond(wp.xz + float2(0, e), t)));
        _surface.normal = normalize((scn_frame.viewTransform * float4(tilt, 0.0)).xyz);
        float glint = smoothstep(0.66, 0.80, h);
        _surface.diffuse.rgb = mix(_surface.diffuse.rgb * (0.65 + 0.7 * h), float3(0.62, 0.74, 0.72), glint * 0.35);
        """]
        plane.materials = [m]
        let node = SCNNode(geometry: plane)
        node.simdEulerAngles = V3(-.pi / 2, 0, 0)
        node.simdPosition = V3(12.5, waterLevel, 0.5)
        node.castsShadow = false
        return node
    }
}
