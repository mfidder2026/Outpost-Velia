import SceneKit
import AppKit
import simd
import Forge

/// The heavens, worked out per pixel: air, drifting cloud, Velia's big sister
/// with her ring, a moon and, at night, stars and aurora. Hangs on the camera
/// and is drawn before everything else.
enum Sky {
    /// Where the sister stands: degrees east of north, and above the horizon.
    private static let sister: (east: Float, up: Float) = (15.5, 8.2)

    static func dome(_ look: Light.Look) -> SCNNode {
        let ball = SCNSphere(radius: 24); ball.segmentCount = 32
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = NSColor.white
        m.cullMode = .front
        m.writesToDepthBuffer = false
        m.readsFromDepthBuffer = false
        m.shaderModifiers = [.fragment: shader]
        func color(_ v: UInt32, _ key: String) { let c = Paint.hex(v); m.setValue(NSValue(scnVector3: SCNVector3(c.x, c.y, c.z)), forKey: key) }
        color(look.zenith, "zenith"); color(look.middle, "middle"); color(look.horizon, "horizon"); color(look.sun, "sunlight")
        let d = Light.direction(look)
        m.setValue(NSValue(scnVector3: SCNVector3(d.x, d.y, d.z)), forKey: "sunward")
        m.setValue(NSNumber(value: Float(look.stars)), forKey: "stars")
        m.setValue(NSNumber(value: look.aurora ? Float(1) : 0), forKey: "curtain")
        m.setValue(NSNumber(value: look.cover), forKey: "cover")
        let a = sister.east / 180 * .pi, b = sister.up / 180 * .pi
        m.setValue(NSValue(scnVector3: SCNVector3(sin(a) * cos(b), sin(b), -cos(a) * cos(b))), forKey: "sister")
        ball.materials = [m]
        let n = SCNNode(geometry: ball)
        n.name = "dome"
        n.castsShadow = false
        n.renderingOrder = -1000
        return n
    }

    private static let shader = """
    #pragma arguments
    float3 zenith;
    float3 middle;
    float3 horizon;
    float3 sunlight;
    float3 sunward;
    float3 sister;
    float stars;
    float curtain;
    float cover;
    #pragma declaration
    float skyHash(float2 p) {
        uint2 q = uint2(int2(floor(p)));
        uint h = q.x * 374761393u + q.y * 668265263u;
        h = (h ^ (h >> 13)) * 1274126177u;
        return float((h ^ (h >> 16)) & 0xFFFFu) / 65535.0;
    }
    float skyNoise(float2 p) {
        float2 f = fract(p), u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
        return mix(mix(skyHash(p), skyHash(p + float2(1, 0)), u.x), mix(skyHash(p + float2(0, 1)), skyHash(p + float2(1, 1)), u.x), u.y);
    }
    float skyCloud(float2 p, int octaves) {
        float sum = 0.0, w = 0.5;
        for (int i = 0; i < octaves; i++) { sum += skyNoise(p) * w; p = float2(p.x * 1.62 + p.y * 1.18, p.y * 1.62 - p.x * 1.18) + 3.7; w *= 0.5; }
        return sum;
    }
    #pragma body
    float3 d = normalize((scn_frame.inverseViewTransform * float4(normalize(_surface.position), 0.0)).xyz);
    float up = max(0.0, d.y), t = scn_frame.time;
    float3 air = mix(horizon, middle, smoothstep(-0.02, 0.12, up));
    air = mix(air, zenith, smoothstep(0.04, 0.62, up));
    float toSun = max(0.0, dot(d, normalize(sunward)));
    air += sunlight * (0.10 * pow(toSun, 6.0) + 0.25 * pow(toSun, 60.0));
    if (d.y > -0.03) {
        // Stars, thinning out towards the haze.
        if (stars > 0.0) {
            float2 g = float2(atan2(d.x, -d.z) * 70.0, asin(d.y) * 80.0);
            float2 cell = floor(g), at = float2(skyHash(cell), skyHash(cell + 71.3)) * 0.7 + 0.15;
            float bright = skyHash(cell + 19.7);
            float spark = smoothstep(0.09, 0.0, length(fract(g) - at)) * step(0.62, bright) * (0.35 + 0.65 * bright);
            air += stars * spark * smoothstep(0.02, 0.30, up) * (0.8 + 0.2 * sin(t * 2.0 + bright * 90.0));
        }
        if (curtain > 0.0) {
            float az = atan2(d.x, -d.z), el = asin(up);
            for (int i = 0; i < 3; i++) {
                float k = float(i), foot = 0.16 + k * 0.07 + 0.05 * sin(az * (2.3 + k) + t * 0.05 + k * 2.1) + 0.03 * sin(az * 6.1 - t * 0.08 + k);
                float ray = 0.45 + 0.55 * skyNoise(float2(az * 26.0 + t * 0.25 + k * 9.0, k));
                float h = el - foot;
                float glow = smoothstep(-0.012, 0.015, h) * exp(-max(0.0, h) * (7.0 + 2.5 * k)) * ray;
                air += mix(float3(0.10, 0.62, 0.42), float3(0.34, 0.22, 0.60), smoothstep(0.02, 0.22, h)) * glow * 0.55 * curtain;
            }
        }
        // The sister: a gas giant, lit from the same side as everything else.
        {
            float size = 0.132;
            float3 c = normalize(sister), right = normalize(cross(c, float3(0, 1, 0))), over = cross(right, c);
            float2 q = float2(dot(d, right), dot(d, over)) / size;
            float s = sin(0.24), k = cos(0.24);
            float2 w = float2(q.x * k - q.y * s, q.x * s + q.y * k);
            float ahead = step(0.0, dot(d, c)), rr = dot(q, q);
            float3 lamp = normalize(float3(0.62, 0.42, 0.55));
            float edge = fwidth(length(q)) * 1.5;
            float2 ringAt = float2(w.x, w.y / 0.20);
            float rho = length(ringAt);
            float grooves = 0.55 + 0.45 * skyNoise(float2(rho * 17.0, 4.0)) ;
            float ring = smoothstep(1.32, 1.36, rho) * (1.0 - smoothstep(2.12, 2.20, rho)) * grooves * (1.0 - 0.85 * smoothstep(0.03, 0.0, abs(rho - 1.78))) * ahead;
            float dusk = w.x < 0.0 && w.y > 0.0 ? smoothstep(0.75, 1.15, length(float2(w.y / 0.20, w.x * 0.25))) : 1.0;
            float3 ringTone = mix(float3(0.80, 0.60, 0.40), float3(0.93, 0.82, 0.64), grooves);
            if (w.y > 0.0) air = mix(air, mix(air, ringTone, 0.35 + 0.65 * dusk), ring * 0.62);
            if (rr < 1.1) {
                float z = sqrt(max(0.0, 1.0 - rr));
                float3 n = float3(q, z);
                float lat = w.y + 0.05 * z, around = w.x * (1.4 - 0.4 * z);
                float flow = skyCloud(float2(around * 2.6 + t * 0.004, lat * 9.0), 4);
                float band = skyNoise(float2(3.0, lat * 8.5 + flow * 1.3)) * 0.6 + skyNoise(float2(9.0, lat * 21.0 + flow * 2.2)) * 0.4;
                float3 tone = mix(float3(0.52, 0.20, 0.10), float3(0.90, 0.62, 0.38), smoothstep(0.25, 0.75, band));
                tone = mix(tone, float3(0.97, 0.86, 0.68), smoothstep(0.62, 0.86, band + flow * 0.12));
                float lit = smoothstep(-0.12, 0.75, dot(n, lamp));
                float shade = 1.0 - 0.45 * smoothstep(0.10, 0.0, abs(w.y + 0.17 + 0.05 * z)) * step(w.y, 0.1);
                float3 face = mix(air * 0.86, tone * shade * (0.55 + 0.6 * lit), 0.16 + 0.74 * lit);
                face = mix(face, air, 0.12 + 0.35 * pow(1.0 - z, 3.0));
                air = mix(air, face, (1.0 - smoothstep(1.0 - edge, 1.0, length(q))) * ahead);
            }
            if (w.y <= 0.0) air = mix(air, ringTone, ring * 0.72);
        }
        // Her moon.
        {
            float3 c = normalize(float3(sin(-0.15), 0.21, -cos(-0.15))), right = normalize(cross(c, float3(0, 1, 0))), over = cross(right, c);
            float2 q = float2(dot(d, right), dot(d, over)) / 0.017;
            float rr = dot(q, q), edge = fwidth(length(q)) * 1.5;
            if (rr < 1.2 && dot(d, c) > 0.0) {
                float z = sqrt(max(0.0, 1.0 - rr)), lit = smoothstep(-0.05, 0.6, dot(float3(q, z), normalize(float3(0.62, 0.42, 0.35))));
                float3 tone = float3(0.90, 0.86, 0.78) * (0.78 + 0.35 * skyCloud(q * 1.7 + 8.0, 4));
                air = mix(air, mix(air, tone, 0.10 + 0.72 * lit), 1.0 - smoothstep(1.0 - edge, 1.0, length(q)));
            }
        }
        // Two decks of cloud: long banks over the horizon, ice high up.
        float el = asin(clamp(d.y, -1.0, 1.0)), az = atan2(d.x, -d.z);
        float3 sunTone = mix(sunlight, float3(1.0), 0.45), underside = mix(middle, horizon, 0.45) * 0.80;
        if (cover > 0.0 && el < 0.62 && el > -0.02) {
            float2 p = float2(az * 4.2 + t * 0.0035, el * 15.0);
            float2 warp = float2(skyNoise(p * 1.4 + 5.0), skyNoise(p * 1.4 + 31.0)) - 0.5;
            float bank = 0.5 + 0.5 * sin(az * 3.0 + 1.1) * sin(el * 23.0 + az * 1.7);
            float body = skyCloud(p * float2(1.0, 1.25) + warp * 0.55, 6);
            float above = skyCloud((p + float2(0.10, 0.34)) * float2(1.0, 1.25) + warp * 0.55, 4);
            float need = 0.60 - 0.13 * cover - 0.07 * bank + smoothstep(0.20, 0.60, el) * 0.30;
            float dens = smoothstep(need, need + 0.16, body);
            float lit = clamp(0.62 + (body - above) * 3.4, 0.0, 1.0);
            float3 tone = mix(underside, sunTone * 1.06, lit);
            tone = mix(tone, horizon, 0.55 * (1.0 - smoothstep(0.0, 0.16, el)));
            air = mix(air, tone, dens * 0.92 * smoothstep(-0.01, 0.05, el));
        }
        if (up > 0.10) {
            float2 p = d.xz / (up + 0.12) * 0.75 + float2(t * 0.0018, 0.0);
            float veil = skyCloud(float2(p.x * 1.2 + p.y * 0.5, p.y * 4.6 - p.x) + skyNoise(p * 1.6) * 1.1, 5);
            air = mix(air, sunTone, smoothstep(0.50, 0.86, veil) * 0.42 * cover * smoothstep(0.10, 0.32, up));
        }
        // Haze swallows the foot of it all.
        air = mix(air, horizon, exp(-max(0.0, d.y) * 46.0) * 0.75);
    } else {
        air = horizon;
    }
    _output.color = float4(air * 1.22, 1.0);
    """
}
