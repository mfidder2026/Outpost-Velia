import Foundation
import simd

public typealias V3 = SIMD3<Float>

/// A triangle mesh with per-vertex colour, ready to hand to a renderer.
public struct Mesh: Sendable {
    public var positions: [V3] = []
    public var normals: [V3] = []
    public var colors: [V3] = []
    public var indices: [UInt32] = []
    /// How much each vertex moves in the wind; empty for solid things.
    public var sway: [Float] = []
    public init() {}

    /// Presses a copy of another mesh into this one, to draw a whole meadow
    /// at once.
    public mutating func add(_ other: Mesh, at p: V3, heading: Float = 0, scale: Float = 1, stiff: Float? = nil, tint: V3 = V3(1, 1, 1)) {
        let base = UInt32(positions.count)
        let s = sin(heading), c = cos(heading)
        func turn(_ v: V3) -> V3 { V3(v.x * c + v.z * s, v.y, v.z * c - v.x * s) }
        positions.reserveCapacity(positions.count + other.positions.count)
        for v in other.positions { positions.append(turn(v) * scale + p) }
        for n in other.normals { normals.append(turn(n)) }
        for k in other.colors { colors.append(k * tint) }
        for i in other.indices { indices.append(i + base) }
        if let stiff { for v in other.positions { sway.append(max(0, v.y) * scale * stiff) } }
    }
}

/// Digital modelling clay. Shapes are pressed together, carved and painted as
/// signed distance fields and then skinned into one smooth mesh, so bodies
/// flow into limbs instead of looking like stacked balls and cylinders.
public struct Clay: Sendable {

    enum Shape: UInt8, Sendable { case ellipsoid, limb, box, torus, cylinder }
    enum Action: UInt8, Sendable { case add, carve, paint }

    struct Lump: Sendable {
        var shape: Shape
        var action: Action
        var a: V3               // centre, or start of a limb
        var b: V3               // radii, half size, or end of a limb
        var r: Float            // radius / rounding
        var r2: Float
        var turn: simd_float3x3 // world -> local
        var turned: Bool
        var blend: Float
        var color: V3
        var reach: Float        // bounding radius around `a`
    }

    private var lumps: [Lump] = []
    private var mottle: (amount: Float, scale: Float) = (0, 1)
    private var bump: (amount: Float, scale: Float) = (0, 1)

    /// Default softness with which new lumps melt into the rest.
    public var blend: Float = 0.06
    public var color: V3 = V3(1, 1, 1)

    public init(color: V3 = V3(1, 1, 1), blend: Float = 0.06) {
        self.color = color
        self.blend = blend
    }

    public var isEmpty: Bool { lumps.isEmpty }

    // MARK: Shapes

    public mutating func ball(_ c: V3, _ r: Float, _ color: V3? = nil, blend: Float? = nil) {
        egg(c, V3(r, r, r), color, blend: blend)
    }

    public mutating func egg(_ c: V3, _ radii: V3, _ color: V3? = nil, turn: V3 = .zero, blend: Float? = nil) {
        push(.ellipsoid, .add, c, radii, 0, 0, turn, color, blend, simd_reduce_max(radii))
    }

    /// A tapering limb from `a` (radius `ra`) to `b` (radius `rb`).
    public mutating func limb(_ a: V3, _ b: V3, _ ra: Float, _ rb: Float, _ color: V3? = nil, blend: Float? = nil) {
        push(.limb, .add, a, b, ra, rb, .zero, color, blend, simd_distance(a, b) + max(ra, rb))
    }

    /// A limb through several points, e.g. a tail or tentacle.
    public mutating func tube(_ points: [V3], _ from: Float, _ to: Float, _ color: V3? = nil, blend: Float? = nil) {
        guard points.count > 1 else { return }
        let smooth = Self.spline(points, steps: 4)
        let n = Float(smooth.count - 1)
        for i in 0..<(smooth.count - 1) {
            let r0 = from + (to - from) * Float(i) / n
            let r1 = from + (to - from) * Float(i + 1) / n
            limb(smooth[i], smooth[i + 1], r0, r1, color, blend: i == 0 ? blend : min(blend ?? self.blend, r0 * 0.4))
        }
    }

    public mutating func box(_ c: V3, _ half: V3, round: Float = 0.03, _ color: V3? = nil, turn: V3 = .zero, blend: Float? = nil) {
        push(.box, .add, c, half, round, 0, turn, color, blend, simd_length(half) + round)
    }

    /// Ring around the local y axis.
    public mutating func ring(_ c: V3, _ radius: Float, _ thickness: Float, _ color: V3? = nil, turn: V3 = .zero, blend: Float? = nil) {
        push(.torus, .add, c, V3(radius, 0, 0), thickness, 0, turn, color, blend, radius + thickness)
    }

    /// Upright cylinder (or cone, with a different top radius).
    public mutating func drum(_ c: V3, radius: Float, top: Float? = nil, height: Float, round: Float = 0.02,
                              _ color: V3? = nil, turn: V3 = .zero, blend: Float? = nil) {
        push(.cylinder, .add, c, V3(radius, height / 2, top ?? radius), round, 0, turn, color, blend,
             simd_length(V3(max(radius, top ?? radius), height / 2, 0)) + round)
    }

    // MARK: Carving & painting

    /// Turns the lump added last into a hole (or a coat of paint).
    public mutating func carve(_ c: V3, _ radii: V3, _ color: V3? = nil, turn: V3 = .zero, blend: Float = 0.015) {
        push(.ellipsoid, .carve, c, radii, 0, 0, turn, color, blend, simd_reduce_max(radii))
    }

    public mutating func carveBox(_ c: V3, _ half: V3, round: Float = 0.01, _ color: V3? = nil, turn: V3 = .zero, blend: Float = 0.015) {
        push(.box, .carve, c, half, round, 0, turn, color, blend, simd_length(half) + round)
    }

    public mutating func paint(_ c: V3, _ radii: V3, _ color: V3, turn: V3 = .zero, soft: Float = 0.02) {
        push(.ellipsoid, .paint, c, radii, 0, 0, turn, color, soft, simd_reduce_max(radii))
    }

    public mutating func paintBox(_ c: V3, _ half: V3, _ color: V3, turn: V3 = .zero, soft: Float = 0.01) {
        push(.box, .paint, c, half, 0, 0, turn, color, soft, simd_length(half))
    }

    public mutating func paintRing(_ c: V3, _ radius: Float, _ thickness: Float, _ color: V3, turn: V3 = .zero, soft: Float = 0.01) {
        push(.torus, .paint, c, V3(radius, 0, 0), thickness, 0, turn, color, soft, radius + thickness)
    }

    /// Uneven pigment, so nothing looks like plastic.
    public mutating func speckle(_ amount: Float, scale: Float) { mottle = (amount, scale) }
    /// Uneven surface: warts, bark, rock.
    public mutating func roughen(_ amount: Float, scale: Float) { bump = (amount, scale) }

    /// Adds the same lumps mirrored in x.
    public mutating func mirrored(_ build: (inout Clay, Float) -> Void) {
        build(&self, 1)
        build(&self, -1)
    }

    private mutating func push(_ shape: Shape, _ action: Action, _ a: V3, _ b: V3, _ r: Float, _ r2: Float,
                               _ turn: V3, _ color: V3?, _ blend: Float?, _ reach: Float) {
        let turned = turn != .zero
        let m = turned ? Self.rotation(turn).transpose : matrix_identity_float3x3
        lumps.append(Lump(shape: shape, action: action, a: a, b: b, r: r, r2: r2, turn: m, turned: turned,
                          blend: max(0.0005, blend ?? self.blend), color: color ?? self.color, reach: reach))
    }

    public static func rotation(_ e: V3) -> simd_float3x3 {
        let x = simd_quatf(angle: e.x, axis: V3(1, 0, 0))
        let y = simd_quatf(angle: e.y, axis: V3(0, 1, 0))
        let z = simd_quatf(angle: e.z, axis: V3(0, 0, 1))
        return simd_float3x3(y * x * z)
    }

    public static func spline(_ p: [V3], steps: Int) -> [V3] {
        guard p.count > 2 else { return p }
        var out: [V3] = []
        for i in 0..<(p.count - 1) {
            let p0 = p[max(0, i - 1)], p1 = p[i], p2 = p[i + 1], p3 = p[min(p.count - 1, i + 2)]
            for s in 0..<steps {
                let t = Float(s) / Float(steps), t2 = t * t, t3 = t2 * t
                let a = 2 * p1 + (p2 - p0) * t
                let b = (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                let c = (3 * p1 - p0 - 3 * p2 + p3) * t3
                out.append(0.5 * (a + b + c))
            }
        }
        out.append(p[p.count - 1])
        return out
    }

    // MARK: Distance field

    @inline(__always)
    private static func distance(_ l: Lump, _ p: V3) -> Float {
        switch l.shape {
        case .ellipsoid:
            let q = l.turned ? l.turn * (p - l.a) : p - l.a
            if l.b.x == l.b.y && l.b.y == l.b.z { return simd_length(q) - l.b.x }
            let k0 = simd_length(q / l.b)
            let k1 = simd_length(q / (l.b * l.b))
            return k1 < 1e-6 ? -simd_reduce_min(l.b) : k0 * (k0 - 1) / k1
        case .limb:
            let ba = l.b - l.a, pa = p - l.a
            let h = simd_clamp(simd_dot(pa, ba) / max(1e-8, simd_dot(ba, ba)), 0, 1)
            return simd_length(pa - ba * h) - (l.r + (l.r2 - l.r) * h)
        case .box:
            let q = simd_abs(l.turned ? l.turn * (p - l.a) : p - l.a) - l.b
            return simd_length(simd_max(q, V3.zero)) + min(simd_reduce_max(q), 0) - l.r
        case .torus:
            let q = l.turned ? l.turn * (p - l.a) : p - l.a
            let ringward = simd_length(SIMD2(q.x, q.z)) - l.b.x
            return simd_length(SIMD2(ringward, q.y)) - l.r
        case .cylinder:
            let q = l.turned ? l.turn * (p - l.a) : p - l.a
            let t = simd_clamp(q.y / (2 * l.b.y) + 0.5, 0, 1)
            let radius = l.b.x + (l.b.z - l.b.x) * t
            let d = SIMD2(simd_length(SIMD2(q.x, q.z)) - radius, abs(q.y) - l.b.y)
            return simd_length(simd_max(d, SIMD2<Float>.zero)) + min(max(d.x, d.y), 0) - l.r
        }
    }

    private func field(_ p: V3, _ use: [Int]) -> Float {
        var d: Float = 1e3
        lumps.withUnsafeBufferPointer { all in
            for i in use where all[i].action != .paint {
                let l = all[i]
                let e = Self.distance(l, p)
                if l.action == .add {
                    let h = max(l.blend - abs(d - e), 0) / l.blend
                    d = min(d, e) - h * h * l.blend * 0.25
                } else {
                    let h = max(l.blend - abs(d + e), 0) / l.blend
                    d = max(d, -e) + h * h * l.blend * 0.25
                }
            }
        }
        if bump.amount > 0 { d += bump.amount * Noise.fbm(p * bump.scale, 3) }
        return d
    }

    private func pigment(_ p: V3, _ use: [Int]) -> V3 {
        var d: Float = 1e3
        var c = V3(1, 1, 1)
        for i in use {
            let l = lumps[i]
            let e = Self.distance(l, p)
            switch l.action {
            case .add:
                let t = simd_clamp(0.5 + 0.5 * (d - e) / max(l.blend * 0.5, 0.002), 0, 1)
                c = simd_mix(c, l.color, V3(repeating: t))
                d = min(d, e)
            case .carve:
                if -e > d - l.blend * 0.5 {
                    let t = simd_clamp((-e - d + l.blend * 0.5) / l.blend, 0, 1)
                    c = simd_mix(c, l.color, V3(repeating: t))
                }
                d = max(d, -e)
            case .paint:
                let t = simd_clamp(0.5 - e / (2 * l.blend), 0, 1)
                c = simd_mix(c, l.color, V3(repeating: t * t * (3 - 2 * t)))
            }
        }
        if mottle.amount > 0 { c *= 1 + mottle.amount * Noise.fbm(p * mottle.scale, 3) }
        return simd_clamp(c, V3.zero, V3(1, 1, 1))
    }

    // MARK: Skinning

    /// Surface nets on a sparse grid. `cell` is the edge length in model units.
    public func mesh(cell: Float) -> Mesh {
        let solid = lumps.filter { $0.action == .add }
        guard !solid.isEmpty else { return Mesh() }
        var lo = V3(repeating: 1e9), hi = V3(repeating: -1e9)
        for l in solid {
            if l.shape == .limb {
                lo = simd_min(lo, simd_min(l.a - l.r, l.b - l.r2)); hi = simd_max(hi, simd_max(l.a + l.r, l.b + l.r2))
            } else {
                lo = simd_min(lo, l.a - l.reach); hi = simd_max(hi, l.a + l.reach)
            }
        }
        let margin = cell * 2.5 + bump.amount
        lo -= margin; hi += margin

        // Work in blocks; most of them are entirely inside or outside.
        let block = 8
        let size = hi - lo
        let bx = Int(size.x / (cell * Float(block))) + 1
        let by = Int(size.y / (cell * Float(block))) + 1
        let bz = Int(size.z / (cell * Float(block))) + 1
        let total = bx * by * bz
        let half = cell * Float(block) / 2
        let reach = half * 1.7321 + cell * 2 + bump.amount

        struct Piece { var positions: [V3] = []; var normals: [V3] = []; var colors: [V3] = []; var quads: [(Int64, Int64, Int64, Int64)] = []; var keys: [Int64] = [] }
        let pieces = UnsafeMutablePointer<Piece>.allocate(capacity: total)
        pieces.initialize(repeating: Piece(), count: total)
        defer { pieces.deinitialize(count: total); pieces.deallocate() }
        nonisolated(unsafe) let out = pieces
        let all = Array(lumps.indices)
        let base = lo
        let maxBlend = lumps.reduce(Float(0)) { $1.action == .paint ? $0 : max($0, $1.blend) }
        let nx = Int64(bx * block + 4), ny = Int64(by * block + 4)

        DispatchQueue.concurrentPerform(iterations: total) { n in
            let ix = n % bx, iy = (n / bx) % by, iz = n / (bx * by)
            let origin = base + V3(Float(ix), Float(iy), Float(iz)) * (cell * Float(block))
            let centre = origin + half
            if abs(field(centre, all)) > reach + maxBlend * 0.3 { return }
            // Only the lumps near this block matter.
            let near = all.filter { i in
                let l = lumps[i]
                return Self.distance(l, centre) < reach + l.blend + maxBlend
            }
            guard !near.isEmpty else { return }

            // One extra layer on every side so neighbouring blocks agree.
            let m = block + 2
            var d = [Float](repeating: 0, count: m * m * m)
            for k in 0..<m { for j in 0..<m { for i in 0..<m {
                let p = origin + V3(Float(i) - 1, Float(j) - 1, Float(k) - 1) * cell
                d[i + m * (j + m * k)] = field(p, near)
            } } }
            func key(_ i: Int, _ j: Int, _ k: Int) -> Int64 {
                let x = Int64(ix * block + i), y = Int64(iy * block + j), z = Int64(iz * block + k)
                return x + nx * (y + ny * z)
            }
            var piece = Piece()
            // Cells are numbered by their lower corner; this block owns 0..<block.
            for k in 1...block { for j in 1...block { for i in 1...block {
                let at = i + m * (j + m * k)
                let here = d[at] < 0

                // Faces across each of the three edges leaving this corner.
                if i + 1 < m, (d[at + 1] < 0) != here {
                    let q = (key(i, j - 1, k - 1), key(i, j, k - 1), key(i, j, k), key(i, j - 1, k))
                    piece.quads.append(here ? q : (q.3, q.2, q.1, q.0))
                }
                if j + 1 < m, (d[at + m] < 0) != here {
                    let q = (key(i - 1, j, k - 1), key(i - 1, j, k), key(i, j, k), key(i, j, k - 1))
                    piece.quads.append(here ? q : (q.3, q.2, q.1, q.0))
                }
                if k + 1 < m, (d[at + m * m] < 0) != here {
                    let q = (key(i - 1, j - 1, k), key(i, j - 1, k), key(i, j, k), key(i - 1, j, k))
                    piece.quads.append(here ? q : (q.3, q.2, q.1, q.0))
                }

                guard i + 1 < m, j + 1 < m, k + 1 < m else { continue }
                var mask = 0
                var sum = V3.zero
                var count: Float = 0
                var corner = [Float](repeating: 0, count: 8)
                for c in 0..<8 {
                    let v = d[at + (c & 1) + m * ((c >> 1) & 1) + m * m * ((c >> 2) & 1)]
                    corner[c] = v
                    if v < 0 { mask |= 1 << c }
                }
                if mask == 0 || mask == 255 { continue }
                for (a, b) in Self.edges where (corner[a] < 0) != (corner[b] < 0) {
                    let t = corner[a] / (corner[a] - corner[b])
                    let pa = V3(Float(a & 1), Float((a >> 1) & 1), Float((a >> 2) & 1))
                    let pb = V3(Float(b & 1), Float((b >> 1) & 1), Float((b >> 2) & 1))
                    sum += pa + (pb - pa) * t
                    count += 1
                }
                var p = origin + (V3(Float(i) - 1, Float(j) - 1, Float(k) - 1) + sum / count) * cell
                var normal = V3(0, 1, 0)
                for _ in 0..<2 {
                    let e = cell * 0.35
                    let g = V3(field(p + V3(e, 0, 0), near) - field(p - V3(e, 0, 0), near),
                               field(p + V3(0, e, 0), near) - field(p - V3(0, e, 0), near),
                               field(p + V3(0, 0, e), near) - field(p - V3(0, 0, e), near))
                    let length = simd_length(g)
                    if length > 1e-7 { normal = g / length }
                    let step = simd_clamp(field(p, near), -cell * 0.5, cell * 0.5)
                    p -= normal * step
                }
                // Baked contact shadow: how crowded is the space in front?
                var shade: Float = 0
                for s in 1...4 {
                    let h = Float(s) * 0.045
                    shade += max(0, h - field(p + normal * h, all)) / (h * Float(s + 1))
                }
                let light = 1 - simd_clamp(shade * 0.55, 0, 0.6)
                piece.keys.append(key(i, j, k))
                piece.positions.append(p)
                piece.normals.append(normal)
                piece.colors.append(pigment(p, near) * light)
            } } }
            out[n] = piece
        }

        var mesh = Mesh()
        var index: [Int64: UInt32] = [:]
        for n in 0..<total {
            let piece = pieces[n]
            for (i, key) in piece.keys.enumerated() { index[key] = UInt32(mesh.positions.count + i) }
            mesh.positions += piece.positions
            mesh.normals += piece.normals
            mesh.colors += piece.colors
        }
        for n in 0..<total {
            for q in pieces[n].quads {
                guard let a = index[q.0], let b = index[q.1], let c = index[q.2], let e = index[q.3] else { continue }
                mesh.indices += [a, b, c, a, c, e]
            }
        }
        return mesh
    }

    private static let edges: [(Int, Int)] = [
        (0, 1), (2, 3), (4, 5), (6, 7), (0, 2), (1, 3), (4, 6), (5, 7), (0, 4), (1, 5), (2, 6), (3, 7),
    ]
}

/// Smooth value noise, deterministic everywhere.
public enum Noise {
    @inline(__always)
    static func hash(_ x: Int32, _ y: Int32, _ z: Int32) -> Float {
        var h = UInt32(bitPattern: x) &* 374_761_393 &+ UInt32(bitPattern: y) &* 668_265_263 &+ UInt32(bitPattern: z) &* 2_147_483_647
        h = (h ^ (h >> 13)) &* 1_274_126_177
        return Float((h ^ (h >> 16)) & 0xFFFF) / 32767.5 - 1
    }

    /// -1...1
    public static func value(_ p: V3) -> Float {
        let f = p.rounded(.down), t = p - f
        let u = t * t * (3 - 2 * t)
        let x = Int32(f.x), y = Int32(f.y), z = Int32(f.z)
        func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
        return lerp(lerp(lerp(hash(x, y, z), hash(x + 1, y, z), u.x), lerp(hash(x, y + 1, z), hash(x + 1, y + 1, z), u.x), u.y),
                    lerp(lerp(hash(x, y, z + 1), hash(x + 1, y, z + 1), u.x), lerp(hash(x, y + 1, z + 1), hash(x + 1, y + 1, z + 1), u.x), u.y), u.z)
    }

    public static func fbm(_ p: V3, _ octaves: Int) -> Float {
        var sum: Float = 0, weight: Float = 0.5, q = p
        for _ in 0..<octaves { sum += value(q) * weight; q = q * 2.03 + 7.1; weight *= 0.5 }
        return sum
    }
}
