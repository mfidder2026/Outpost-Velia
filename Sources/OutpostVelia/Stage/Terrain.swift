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
                let k = max(0, 1 - d / 1.15)
                let ridge = 1 + 0.28 * Noise.fbm(V3(x * 1.1, top, z * 1.1), 3)
                h = max(h, h * 0.4 + top * ridge * pow(smooth(k), 0.85))
            }
        }
        let s = shore(p)
        if s < 0.9 { h = mix(min(h, waterLevel - 0.05 + s * 0.55), h, smooth((s + 0.15) / 1.05)) }
        if s > 0.25 { h = max(h, waterLevel + 0.10) } // no puddles outside the stream
        return h + planet(p)
    }

    static func ground(_ p: SIMD2<Float>) -> V3 { V3(p.x, height(p.x, p.y), p.y) }

    /// Wading and climbing are slow work.
    static func isRough(_ p: SIMD2<Float>) -> Bool { shore(p) < 0.1 || rockiness(p) > 0.55 }

    // MARK: Mesh

    private static func colour(_ x: Float, _ z: Float, _ h: Float, _ slope: Float) -> V3 {
        let p = SIMD2(x, z)
        let patch = Noise.fbm(V3(x * 0.33, 1, z * 0.33), 3), fine = Noise.value(V3(x * 1.9, 2, z * 1.9))
        var c = mix(Paint.hex(0x74C94F), Paint.hex(0xA9E05E), smooth(patch * 1.3 + 0.5))
        c = mix(c, Paint.hex(0x4FB562), smooth((Noise.fbm(V3(x * 0.2 + 9, 3, z * 0.2), 2) - 0.05) * 3) * 0.55)
        c *= 1 + fine * 0.05
        // Rock, warm below and pale mauve on top.
        let rock = rockiness(p)
        if rock > 0 {
            let up = h - planet(p)
            var stone = mix(Paint.hex(0xD79A78), Paint.hex(0xC59ACF), smooth(up / 1.6))
            stone = mix(stone, Paint.hex(0xFFF2F2), smooth((up - 1.55) / 0.5))
            stone *= 1 + 0.16 * sin(up * 11 + fine * 1.5) * (1 - smooth((up - 1.5) / 0.4))
            c = mix(c, stone, smooth((rock - 0.12) * 2.0 + (slope - 0.35) * 0.8))
        }
        let s = shore(p)
        if s < 0.85 { c = mix(mix(Paint.hex(0x3FA7C9), Paint.hex(0xFFE3A6), smooth((s + 0.30) / 0.32)), c, smooth((s - 0.22) / 0.45)) }
        // Haven's cobbled square and the paths out of it.
        let r = max(abs(x), abs(z))
        if r < 6.2 {
            let plaza = simd_length(SIMD2(x * 0.92, (z - 0.4))) - 3.6 + 0.25 * Noise.value(V3(x, 8, z))
            let path = min(abs(x + 0.2 * sin(z)), abs(z - 0.6 + 0.2 * sin(x))) - 0.55
            let paved = min(plaza, max(path, r - 5.2))
            if paved < 0.5 {
                c = mix(Paint.hex(0xEBC594), c, smooth(paved / 0.35))
            }
        }
        return simd_clamp(c, .zero, V3(1, 1, 1))
    }

    static let mesh: Mesh = {
        let n = 341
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
        mesh.normals = mesh.positions; mesh.colors = mesh.positions
        var positions = mesh.positions, normals = mesh.normals, colors = mesh.colors
        positions.withUnsafeMutableBufferPointer { pb in normals.withUnsafeMutableBufferPointer { nb in colors.withUnsafeMutableBufferPointer { cb in
            nonisolated(unsafe) let po = pb, no = nb, co = cb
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
                }
            }
        } } }
        mesh.positions = positions; mesh.normals = normals; mesh.colors = colors
        mesh.indices.reserveCapacity((n - 1) * (n - 1) * 6)
        for j in 0..<(n - 1) { for i in 0..<(n - 1) {
            let a = UInt32(j * n + i), b = a + 1, c = a + UInt32(n), d = c + 1
            mesh.indices += [a, c, b, b, c, d]
        } }
        return mesh
    }()

    /// Little brush strokes in the paint, so big lawns stay lively.
    static func groundMaterial() -> SCNMaterial {
        let m = Materials.clay(.white, rough: 0.95)
        m.shaderModifiers = [.surface: """
        #pragma body
        float3 wp = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).xyz;
        float2 q = wp.xz * 5.5;
        float2 cell = floor(q);
        float2 f = fract(q) - 0.5;
        float rnd = fract(sin(dot(cell, float2(127.1, 311.7))) * 43758.5);
        float a = rnd * 6.283;
        float2 r = float2(f.x * cos(a) - f.y * sin(a), f.x * sin(a) + f.y * cos(a));
        float dab = smoothstep(0.42, 0.10, length(float2(r.x * 2.6, r.y)));
        _surface.diffuse.rgb *= 1.0 + dab * (rnd - 0.42) * 0.22;
        """]
        return m
    }

    /// Haven's hand-laid cobbles, worn away toward the grass.
    static func plaza() -> SCNNode {
        let size = 1600
        let image = Canvas.image(size, size) { c, s in
            var rng = RNG(seed: 3)
            func r(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * CGFloat(rng.next(int: 1000)) / 1000 }
            let mid = s.width / 2, unit = s.width / 12.4
            var radius: CGFloat = 0.5 * unit
            let stones: [UInt32] = [0xFFE9C4, 0xF8D9AC, 0xF3CDA0, 0xFFF1D6, 0xEFC6A2, 0xF6D3B8]
            while radius < 5.6 * unit {
                let count = max(6, Int(2 * .pi * radius / (0.46 * unit)))
                for i in 0..<count {
                    let a = (CGFloat(i) + r(0, 0.22)) / CGFloat(count) * 2 * .pi + radius
                    let p = CGPoint(x: mid + sin(a) * radius, y: mid + cos(a) * radius * 0.97)
                    let x = Float((p.x - mid) / unit), z = Float((p.y - mid) / unit) + 0.6
                    let plaza = simd_length(SIMD2(x * 0.92, z - 0.4)) - 3.75
                    let path = min(abs(x + 0.2 * sin(z)), abs(z - 0.6 + 0.2 * sin(x))) - 0.5
                    let out = min(plaza, path)
                    if out > 0.15 || (out > -0.25 && rng.next(int: 3) == 0) { continue }
                    let w = 2 * .pi * radius / CGFloat(count) * r(0.78, 0.92), h = 0.40 * unit * r(0.82, 0.96)
                    c.saveGState()
                    c.translateBy(x: p.x, y: p.y); c.rotate(by: -a + r(-0.06, 0.06))
                    let rect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
                    let shape = { (q: CGRect) in CGPath(roundedRect: q, cornerWidth: min(q.width, q.height) * 0.38, cornerHeight: min(q.width, q.height) * 0.38, transform: nil) }
                    c.setFillColor(Paint.ns(0xB98A62, 0.75).cgColor); c.addPath(shape(rect.offsetBy(dx: 1.5, dy: 5))); c.fillPath()
                    let color = Paint.ns(stones[rng.next(int: stones.count)])
                    c.setFillColor(color.cgColor); c.addPath(shape(rect)); c.fillPath()
                    c.setFillColor(color.blended(withFraction: 0.45, of: .white)!.cgColor); c.addPath(shape(rect.insetBy(dx: w * 0.14, dy: h * 0.2).offsetBy(dx: -1, dy: -h * 0.07))); c.fillPath()
                    c.restoreGState()
                }
                radius += 0.43 * unit
            }
        }
        let plane = SCNPlane(width: 12.4, height: 12.4)
        plane.widthSegmentCount = 24; plane.heightSegmentCount = 24
        let m = Materials.clay(.white, rough: 0.9)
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

    /// Dashed lines between the plots, like stitching.
    static func gridLines() -> SCNNode {
        var mesh = Mesh()
        func dash(_ a: SIMD2<Float>, _ b: SIMD2<Float>) {
            let d = simd_normalize(b - a), s = SIMD2(-d.y, d.x) * 0.05, base = UInt32(mesh.positions.count)
            let steps = 3
            for i in 0...steps {
                let p = a + (b - a) * Float(i) / Float(steps)
                let h = max(height(p.x, p.y), waterLevel + planet(p) + 0.03) + 0.045
                for o in [p - s, p + s] { mesh.positions.append(V3(o.x, h, o.y)); mesh.normals.append(V3(0, 1, 0)); mesh.colors.append(V3(1, 1, 1)) }
                if i < steps { let q = base + UInt32(i * 2); mesh.indices += [q, q + 1, q + 2, q + 1, q + 3, q + 2] }
            }
        }
        func line(_ a: SIMD2<Float>, _ b: SIMD2<Float>) {
            let n = 7
            for i in 0..<n { let t = (Float(i) + 0.22) / Float(n), u = (Float(i) + 0.78) / Float(n); dash(a + (b - a) * t, a + (b - a) * u) }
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
        let m = Materials.glow(Paint.ns(0xFFFDF0)); m.isDoubleSided = true; m.transparency = 0.8
        let n = SCNNode(geometry: mesh.geometry(m)); n.castsShadow = false
        return n
    }

    static func water() -> SCNNode {
        let plane = SCNPlane(width: 9, height: 26)
        plane.widthSegmentCount = 40; plane.heightSegmentCount = 110
        let m = Materials.clay(Paint.ns(0x39C2EA), rough: 0.08)
        m.transparency = 0.74
        m.shaderModifiers = [.geometry: """
        #pragma body
        float2 w = _geometry.position.xy;
        _geometry.position.z = -(w.x + 12.5) * (w.x + 12.5) / 300.0 - w.y * w.y / 300.0 + 0.012 * sin(w.x * 5.0 + scn_frame.time * 1.6) + 0.012 * sin(w.y * 4.0 - scn_frame.time * 2.1);
        """, .surface: """
        #pragma body
        float3 wp = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).xyz;
        float t = scn_frame.time;
        float a = sin(wp.x * 3.1 + sin(wp.z * 2.0 + t) * 1.2 + t * 0.6) + sin(wp.z * 4.3 - t * 1.5 + sin(wp.x * 2.7) * 1.4);
        float foam = smoothstep(1.45, 1.8, a);
        _surface.diffuse.rgb = mix(_surface.diffuse.rgb, float3(0.85, 1.0, 1.0), foam * 0.75);
        """]
        plane.materials = [m]
        let node = SCNNode(geometry: plane)
        node.simdEulerAngles = V3(-.pi / 2, 0, 0)
        node.simdPosition = V3(12.5, waterLevel, 0.5)
        node.castsShadow = false
        return node
    }
}
