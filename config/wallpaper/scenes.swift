// Generates the ray-shaded Catppuccin Mocha wallpapers, designed and written by
// GPT Astra: silk (a sheet of blue silk folding over itself), arete (a faceted
// mountain, one ridge lit), and two about driving: apex (the racing line as a
// ribbon of light) and paint (light along a car's shoulder line). The flat, layered designs are in generate.swift.
// Each format (desktop, phone, tablet) has a composition of its own, so none is a
// crop of another; "-home" is the dimmer, softer version for home screens.
// Shaded per pixel in linear light. Deterministic and resolution independent: a
// small render shows what the full one will look like.
//
// Usage (via the `wallpaper` script):
//   scenes <scene>[-home] <width> <height> <out.png>
//   scenes --list

import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import simd
import Dispatch

typealias V2 = SIMD2<Float>
typealias RGB = SIMD3<Float>
typealias Pixel = SIMD4<UInt8>

// MARK: - Mathematics

@inline(__always)
func saturate(_ x: Float) -> Float {
    return min(1.0, max(0.0, x))
}

@inline(__always)
func square(_ x: Float) -> Float {
    return x * x
}

@inline(__always)
func gaussian(_ x: Float) -> Float {
    return expf(-x * x)
}

@inline(__always)
func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
    let t = saturate((x - a) / (b - a))
    return t * t * (3.0 - 2.0 * t)
}

@inline(__always)
func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float {
    return a + (b - a) * t
}

@inline(__always)
func blend(_ a: RGB, _ b: RGB, _ t: Float) -> RGB {
    return a + (b - a) * t
}

@inline(__always)
func fifth(_ x: Float) -> Float {
    let x2 = x * x
    return x2 * x2 * x
}

@inline(__always)
func eighth(_ x: Float) -> Float {
    let x2 = x * x
    let x4 = x2 * x2
    return x4 * x4
}

// MARK: - Deterministic texture

@inline(__always)
func hash32(_ input: UInt32) -> UInt32 {
    var x = input
    x ^= x >> 16
    x = x &* 0x7feb352d
    x ^= x >> 15
    x = x &* 0x846ca68b
    x ^= x >> 16
    return x
}

@inline(__always)
func unitHash(_ input: UInt32) -> Float {
    let bits = hash32(input) >> 8
    return Float(bits) * (1.0 / 16777216.0)
}

@inline(__always)
func lattice(_ x: Int, _ y: Int, _ seed: UInt32) -> Float {
    let a = UInt32(truncatingIfNeeded: x) &* 0x9e3779b1
    let b = UInt32(truncatingIfNeeded: y) &* 0x85ebca77
    return unitHash(a ^ b ^ seed)
}

@inline(__always)
func noise(_ x: Float, _ y: Float, _ seed: UInt32) -> Float {
    let fx = floorf(x)
    let fy = floorf(y)

    let ix = Int(fx)
    let iy = Int(fy)

    let tx = x - fx
    let ty = y - fy

    let u = tx * tx * (3.0 - 2.0 * tx)
    let v = ty * ty * (3.0 - 2.0 * ty)

    let a = lattice(ix, iy, seed)
    let b = lattice(ix + 1, iy, seed)
    let c = lattice(ix, iy + 1, seed)
    let d = lattice(ix + 1, iy + 1, seed)

    let low = lerp(a, b, u)
    let high = lerp(c, d, u)

    return lerp(low, high, v) * 2.0 - 1.0
}

struct Generator {
    var state: UInt32

    init(_ seed: UInt32) {
        state = seed
    }

    mutating func next() -> Float {
        state = state &+ 0x9e3779b9
        return unitHash(state)
    }

    mutating func signed() -> Float {
        return next() * 2.0 - 1.0
    }
}

// MARK: - Catppuccin Mocha

func decodeChannel(_ byte: Int) -> Float {
    let c = Float(byte) / 255.0

    if c <= 0.04045 {
        return c / 12.92
    }

    return powf((c + 0.055) / 1.055, 2.4)
}

func linearColor(_ hex: Int) -> RGB {
    let r = decodeChannel((hex >> 16) & 255)
    let g = decodeChannel((hex >> 8) & 255)
    let b = decodeChannel(hex & 255)

    return RGB(r, g, b)
}

enum M {
    static let base     = linearColor(0x1e1e2e)
    static let mantle   = linearColor(0x181825)
    static let crust    = linearColor(0x11111b)

    static let blue     = linearColor(0x89b4fa)
    static let sapphire = linearColor(0x74c7ec)
    static let sky      = linearColor(0x89dceb)
    static let teal     = linearColor(0x94e2d5)
    static let lavender = linearColor(0xb4befe)
    static let text     = linearColor(0xcdd6f4)

    // Mixtures of the palette above, not additional colors.
    static let ink = blend(crust, mantle, 0.39)
    static let ice = blend(sky, teal, 0.58)
    static let azure = blend(blue, sapphire, 0.48)
    static let deep = blend(mantle, base, 0.48)
    static let bluePearl = blend(blue, lavender, 0.135)
}

// MARK: - Canvas and composition

enum Format: Sendable {
    case phone
    case tablet
    case laptop
    case wide
}

struct Canvas: Sendable {
    let width: Int
    let height: Int

    let iw: Float
    let ih: Float

    let format: Format

    init(_ width: Int, _ height: Int) {
        self.width = width
        self.height = height

        self.iw = 1.0 / Float(width)
        self.ih = 1.0 / Float(height)

        let aspect = Float(width) / Float(height)

        if aspect < 0.78 {
            self.format = .phone
        } else if aspect < 1.25 {
            self.format = .tablet
        } else if aspect < 1.65 {
            self.format = .laptop
        } else {
            self.format = .wide
        }
    }

    // Broad optical falloff and quiet areas for system furniture.
    // No hard masks are used anywhere in the composition.
    @inline(__always)
    func finish(_ color: RGB, _ x: Float, _ y: Float) -> RGB {
        let dx = (x - 0.49) * 2.0
        let dy = (y - 0.54) * 2.0

        let falloff = square(dx) * 0.095 + square(dy) * 0.045
        var transmission = 1.0 - falloff

        switch format {
        case .wide, .laptop:
            // Preserve the original desktop lighting.
            let right = smooth(0.82, 1.04, x)
            let bottom = smooth(0.87, 1.035, y)
            let top = 1.0 - smooth(0.018, 0.155, y)

            transmission *= 1.0 - 0.30 * right
            transmission *= 1.0 - 0.29 * bottom
            transmission *= 1.0 - 0.53 * top

        case .phone:
            // The upper third is reserved for the clock.
            // Let the light gradually open below it.
            let clock = 1.0 - smooth(0.275, 0.465, y)
            let bottom = smooth(0.815, 1.025, y)

            transmission *= 1.0 - 0.51 * clock
            transmission *= 1.0 - 0.32 * bottom

        case .tablet:
            let top = 1.0 - smooth(0.075, 0.255, y)
            transmission *= 1.0 - 0.30 * top
        }

        return blend(M.crust * 0.80, color, transmission)
    }
}

// MARK: - Image storage

// Workers share the allocation but always own disjoint destination
// rows or columns. Each parallel pass completes before the next begins.

final class Raster<Element>: @unchecked Sendable {
    let width: Int
    let height: Int
    let pixels: UnsafeMutablePointer<Element>

    init(_ width: Int, _ height: Int, _ initial: Element) {
        self.width = width
        self.height = height

        let count = width * height
        let storage = UnsafeMutablePointer<Element>.allocate(capacity: count)

        storage.initialize(repeating: initial, count: count)
        self.pixels = storage
    }

    deinit {
        pixels.deinitialize(count: width * height)
        pixels.deallocate()
    }

    @inline(__always)
    func row(_ y: Int) -> UnsafeMutablePointer<Element> {
        return pixels.advanced(by: y * width)
    }
}

typealias FloatImage = Raster<RGB>
typealias ByteImage = Raster<Pixel>

// MARK: - Silk

struct SilkScene: Sendable {
    let canvas: Canvas

    let xScale: Float
    let yScale: Float
    let xShift: Float
    let yShift: Float
    let tilt: Float

    let edgeAA: Float

    init(_ canvas: Canvas) {
        self.canvas = canvas

        switch canvas.format {
        case .wide:
            // The original 16:9 projection.
            xScale = 1.0
            yScale = 1.0
            xShift = 0.50
            yShift = 0.50
            tilt = 0.0

        case .laptop:
            xScale = 0.95
            yScale = 1.035
            xShift = 0.494
            yShift = 0.492
            tilt = 0.035

        case .tablet:
            // The centered 1668 x 2420 and 2420 x 1668 crops
            // intersect over approximately [0.155, 0.845]^2.
            //
            // The principal turn sits near (0.52, 0.42).
            // Its upper shoulder sits near (0.66, 0.33).
            // Both are comfortably within the common crop.
            xScale = 0.890
            yScale = 1.210
            xShift = 0.520
            yShift = 0.492
            tilt = 0.105

        case .phone:
            // Portrait has its own geometry, rather than a compressed
            // projection of the three desktop folds.
            xScale = 1.0
            yScale = 1.0
            xShift = 0.50
            yShift = 0.50
            tilt = 0.0
        }

        if canvas.format == .phone {
            let pixelX = canvas.iw * 0.50
            let pixelY = canvas.ih

            edgeAA = max(0.00007, 0.43 * (pixelX + pixelY))
        } else {
            let pixelX = canvas.iw * xScale
            let pixelY = canvas.ih * yScale

            edgeAA = max(0.00013, 0.43 * (pixelX + pixelY))
        }
    }

    // MARK: Desktop and tablet atmosphere

    @inline(__always)
    func background(_ x: Float, _ y: Float) -> RGB {
        let depth = smooth(0.035, 0.90, y)
        var c = blend(M.crust, M.base, depth * 0.75)

        let a = (x - 0.536) / 0.444
        let b = (y - 0.498) / 0.275
        let glow = expf(-a * a - b * b)

        let d = (x - 0.180) / 0.420
        let e = (y - 0.548) / 0.300
        let reflected = expf(-d * d - e * e)

        c += M.sapphire * (0.047 * glow)
        c += M.blue * (0.030 * reflected)

        let bottom = smooth(0.74, 1.15, y)

        return blend(c, M.crust, bottom * 0.62)
    }

    // MARK: Rear fold

    @inline(__always)
    func farFold(_ input: RGB, _ x: Float, _ y: Float) -> RGB {
        let u = x + 0.205 * (y - 0.50)

        let bend = gaussian((u - 0.105) / 0.362)
        let edge = 0.754 - 0.389 * bend

        let width = 0.215 + 0.071 * bend
        let d = y - edge
        let t = d / width

        let visibility = gaussian((u - 0.265) / 0.337)
        let turning = gaussian((u - 0.365) / 0.169)

        let rim = gaussian(t / 0.034)
        let broad = gaussian((t - 0.223) / 0.409)
        let pearl = gaussian((t - 0.068) / 0.122)
        let shadow = gaussian((t - 1.08) / 0.45)

        let reflection = gaussian((t - 0.76) / 0.17)
        let color = blend(M.blue, M.lavender, 0.185 * bend)

        var material = M.ink + M.blue * 0.011

        let diffuse = 0.111 * broad + 0.083 * pearl
        let fine = 0.116 * rim + 0.032 * reflection

        material += color * ((diffuse + fine) * visibility)
        material += M.sapphire * (0.068 * turning * broad)
        material = blend(material, M.crust, 0.33 * shadow)

        let aa = edgeAA * 2.5
        let coverage = smooth(-aa, aa, d)

        var c = blend(input, material, coverage * 0.89)

        let haze = gaussian(d / 0.051)
        c += M.blue * (0.028 * visibility * haze)

        return c
    }

    // MARK: Shared silk material
    //
    // Both the standing desktop curl and the portrait sweep use this
    // material. Their geometry differs, but their optical character
    // is the same: blue depth, a sapphire body, a polished teal edge
    // and a softer cool reflection beneath the turn.
    //
    // u: distance along the material
    // d: signed distance through its projected edge
    // thickness: projected depth of the material
    // flare: how widely the material opens at the shoulder

    @inline(__always)
    func illuminatedSilk(
        _ input: RGB,
        _ u: Float,
        _ d: Float,
        _ thickness: Float,
        _ flare: Float,
        _ airScale: Float
    ) -> RGB {
        let t = d / thickness

        let along = gaussian((u - 0.603) / 0.247)
        let high = gaussian((u - 0.692) / 0.154)
        let foot = gaussian((u - 0.330) / 0.172)

        let strength = 0.145 + 0.855 * along

        let turn = gaussian((u - 0.600) / 0.171)

        let azureMix = 0.42 + 0.51 * turn
        let rimMix = 0.28 + 0.56 * turn

        let azure = blend(M.blue, M.sapphire, azureMix)
        let rimColor = blend(M.sky, M.teal, rimMix)

        // A fine polished edge with a wider satin highlight.
        let rim = gaussian((t - 0.012) / 0.022)
        let rimSoft = gaussian((t - 0.053) / 0.104)

        let body = gaussian((t - 0.191) / 0.333)
        let bodyWide = gaussian((t - 0.381) / 0.608)

        // Light returning from inside the fold.
        let innerPosition = 0.825 + 0.147 * flare
        let inner = gaussian((t - innerPosition) / 0.188)
        let innerSoft = gaussian((t - 1.105) / 0.396)

        let absorption = gaussian((t - 0.676) / 0.225)
        let lower = smooth(0.65, 1.95, t)

        var material = blend(M.mantle, M.crust, lower * 0.80)

        let blueDepth = 0.023 + 0.083 * bodyWide
        material += M.blue * blueDepth * (0.44 + 0.56 * high)

        let key = 0.232 * body + 0.089 * bodyWide
        material += azure * (key * strength)

        let satin = 0.231 * rimSoft + 0.280 * rim
        material += rimColor * (satin * strength)

        let reflected = 0.079 * inner + 0.038 * innerSoft
        let reflectedStrength = 0.32 + 0.68 * flare

        material += M.blue * (reflected * reflectedStrength)

        // A restrained violet backing keeps the body cool where
        // the broader blue and sapphire fields meet.
        material += M.lavender * (0.020 * inner * high)
        material += M.teal * (0.046 * foot * body)

        let extinction = 0.255 * absorption
        material = blend(material, M.ink, extinction)

        // Fine irregular variation follows the fabric, not the screen.
        let weaveA = noise(t * 15.0, u * 2.8, 0x3a2ef149)
        let weaveB = noise(t * 42.0, u * 5.1, 0x319ca635)

        let weave = 0.017 * weaveA + 0.008 * weaveB
        let threadLight = weave * bodyWide * strength

        material += azure * threadLight

        let coverage = smooth(-edgeAA, edgeAA, d)
        let glass = 0.994 - 0.075 * lower

        var c = blend(input, material, coverage * glass)

        // Forward scattering just beyond the physical edge.
        let nearWidth = 0.016 * airScale
        let wideWidth = 0.079 * airScale

        let glowNear = gaussian(d / nearWidth)
        let glowWide = gaussian(d / wideWidth)

        let air = 0.036 * glowNear + 0.039 * glowWide

        c += rimColor * (air * strength)

        return c
    }

    // MARK: Standing desktop curl

    @inline(__always)
    func standingFold(_ input: RGB, _ x: Float, _ y: Float) -> RGB {
        let dy = y - 0.52

        // Coordinate shear gives the leading edge its upright turn.
        let roll = 0.425 * dy + 0.034 * tanhf(dy * 7.0)
        let u = x - roll

        let bend = gaussian((u - 0.766) / 0.351)
        let edge = 0.851 - 0.566 * bend

        let flare = smooth(0.477, 0.866, u)
        let thickness = 0.146 + 0.180 * flare
        let d = y - edge

        return illuminatedSilk(
            input,
            u,
            d,
            thickness,
            flare,
            1.0
        )
    }

    // MARK: Foreground return

    @inline(__always)
    func returnFold(_ input: RGB, _ x: Float, _ y: Float) -> RGB {
        let u = x + 0.115 * (y - 0.70)

        let left = gaussian((u + 0.096) / 0.353)
        let right = gaussian((u - 0.999) / 0.286)

        let edge = 0.817 - 0.251 * left - 0.181 * right
        let d = y - edge

        let width = 0.202 + 0.082 * left
        let t = d / width

        let key = gaussian((u - 0.308) / 0.306)
        let echo = gaussian((u - 0.819) / 0.273)

        let lip = gaussian(t / 0.032)
        let softLip = gaussian((t - 0.093) / 0.168)
        let body = gaussian((t - 0.316) / 0.464)
        let underside = gaussian((t - 1.03) / 0.414)

        let color = blend(M.blue, M.sapphire, 0.42 * key)

        var material = M.crust * 0.97
        material += M.blue * (0.013 + 0.023 * body)

        let primary = 0.108 * softLip + 0.063 * body
        let sharp = 0.128 * lip

        material += color * ((primary + sharp) * key)
        material += M.sapphire * (0.062 * softLip * echo)
        material += M.lavender * (0.013 * body * key)

        let dim = 0.38 * underside
        material = blend(material, M.crust, dim)

        let aa = edgeAA * 1.6
        let coverage = smooth(-aa, aa, d)

        // The old constant opacity of 0.957 transmitted the hidden
        // standing edge even deep inside the foreground material.
        // Its far-left asymptote is almost exactly y = 0.851, which
        // produced the faint horizontal seam in the dark underside.
        //
        // Retain the original translucency at the illuminated lip,
        // then smoothly extinguish transmission through the fabric.
        let interior = smooth(0.040, 0.360, t)
        let opacity = lerp(0.957, 1.0, interior)

        var c = blend(input, material, opacity * coverage)

        let glow = gaussian(d / 0.031)
        c += M.blue * (0.018 * glow * key)

        return c
    }

    // MARK: Portrait composition

    @inline(__always)
    func portraitBackground(_ x: Float, _ y: Float) -> RGB {
        // A quiet ink field at the top, opening into displaced pools
        // of blue light. The reflected light suggests more material
        // outside the frame without drawing another visible ridge.

        let depth = smooth(0.105, 0.710, y)
        var c = blend(M.crust, M.base, 0.67 * depth)

        let a = (x - 0.535) / 0.630
        let b = (y - 0.575) / 0.205
        let sapphireGlow = expf(-a * a - b * b)

        let reflectedY = 0.574 + 0.052 * x
        let p = (x - 0.025) / 0.545
        let q = (y - reflectedY) / 0.134
        let blueReflection = expf(-p * p - q * q)

        c += M.sapphire * (0.052 * sapphireGlow)
        c += M.bluePearl * (0.078 * blueReflection)

        let bottom = smooth(0.675, 1.065, y)

        return blend(c, M.crust, bottom * 0.82)
    }

    @inline(__always)
    func portraitFold(_ x: Float, _ y: Float) -> RGB {
        let backgroundColor = portraitBackground(x, y)

        // A single open-ended sweep, rather than any crop or squeeze
        // of the desktop's two opposing peaks.
        //
        // The leading edge enters near y = 0.74 on the left,
        // rolls through the center and leaves near y = 0.43 on
        // the right. Both ends continue beyond the canvas.
        //
        // The mild depth shear lets the softer inner reflection
        // follow a different trajectory from the polished edge.

        let depth = y - 0.585
        let q = x - 0.355 * depth

        let turn = tanhf((q - 0.468) / 0.310)
        let slope = 0.040 * (q - 0.50)

        let edge = 0.585 - 0.139 * turn - slope
        let d = y - edge

        // A longer run of fabric across the open shoulder.
        // Its changing thickness separates the reflected blue
        // from the upper highlight instead of repeating the edge.
        let opening = smooth(-0.100, 1.060, q)
        let thickness = 0.148 + 0.135 * opening

        // Map the sweep onto the desktop material's illuminated
        // portion. The strongest turn falls just right of center.
        let u = 0.335 + 0.460 * q
        let flare = smooth(0.477, 0.866, u)

        let silk = illuminatedSilk(
            backgroundColor,
            u,
            d,
            thickness,
            flare,
            0.83
        )

        // Let the lower reflection settle back into ink, leaving
        // breathing room around the bottom controls.
        let settle = smooth(0.835, 1.055, y)
        let quiet = blend(M.crust, M.mantle, 0.30)

        return blend(silk, quiet, 0.40 * settle)
    }

    // MARK: Sampling

    @inline(__always)
    func sample(_ px: Float, _ py: Float) -> RGB {
        if canvas.format == .phone {
            return portraitFold(px, py)
        }

        let y = yShift + (py - 0.5) * yScale
        let x0 = xShift + (px - 0.5) * xScale
        let x = x0 + tilt * (y - 0.535)

        var c = background(x, y)
        c = farFold(c, x, y)
        c = standingFold(c, x, y)
        c = returnFold(c, x, y)

        return c
    }

    func drawRow(
        _ row: Int,
        _ destination: UnsafeMutablePointer<RGB>
    ) {
        let py = (Float(row) + 0.5) * canvas.ih

        let dx = 0.25 * canvas.iw
        let dy = 0.25 * canvas.ih

        for i in 0..<canvas.width {
            let px = (Float(i) + 0.5) * canvas.iw

            // Analytic edge coverage plus a diagonal sample pair.
            let a = sample(px - dx, py - dy)
            let b = sample(px + dx, py + dy)

            let color = (a + b) * 0.5
            destination[i] = canvas.finish(color, px, py)
        }
    }
}

func renderSilk(_ canvas: Canvas) -> FloatImage {
    let scene = SilkScene(canvas)
    let output = FloatImage(canvas.width, canvas.height, RGB.zero)

    DispatchQueue.concurrentPerform(iterations: canvas.height) { y in
        scene.drawRow(y, output.row(y))
    }

    return output
}

// MARK: - Arête
//
// A small, deterministic, irregular terrain mesh. The triangulation is
// generated in design space, not at output resolution.
//
// The summit, silhouette and principal arris are explicitly drawn.
// Interior samples are progressively farther apart away from the summit.
// Heights give every triangle a real geometric normal.

struct CircleTriangle {
    let a: Int
    let b: Int
    let c: Int
    let cx: Double
    let cy: Double
    let radius2: Double

    init?(_ a: Int, _ b: Int, _ c: Int, _ points: [V2]) {
        let ax = Double(points[a].x) * 1.7
        let ay = Double(points[a].y)
        let bx = Double(points[b].x) * 1.7
        let by = Double(points[b].y)
        let cx0 = Double(points[c].x) * 1.7
        let cy0 = Double(points[c].y)

        let x1 = bx - ax
        let y1 = by - ay
        let x2 = cx0 - ax
        let y2 = cy0 - ay

        let determinant = 2.0 * (x1 * y2 - y1 * x2)
        if abs(determinant) < 1.0e-13 {
            return nil
        }

        let q1 = x1 * x1 + y1 * y1
        let q2 = x2 * x2 + y2 * y2

        let ux = (q1 * y2 - q2 * y1) / determinant
        let uy = (x1 * q2 - x2 * q1) / determinant

        self.a = a
        self.b = b
        self.c = c
        self.cx = ax + ux
        self.cy = ay + uy
        self.radius2 = ux * ux + uy * uy
    }

    func contains(_ p: V2) -> Bool {
        let x = Double(p.x) * 1.7 - cx
        let y = Double(p.y) - cy
        return x * x + y * y < radius2
    }
}

struct MeshEdge {
    let a: Int
    let b: Int

    init(_ i: Int, _ j: Int) {
        a = min(i, j)
        b = max(i, j)
    }
}

func toggleEdge(_ i: Int, _ j: Int, _ edges: inout [MeshEdge]) {
    let e = MeshEdge(i, j)

    if let index = edges.firstIndex(where: {
        $0.a == e.a && $0.b == e.b
    }) {
        edges.remove(at: index)
    } else {
        edges.append(e)
    }
}

// Bowyer-Watson triangulation. The input size is only a few hundred
// vertices per mountain, independent of the output dimensions.
func triangulate(_ source: [V2]) -> [CircleTriangle] {
    let n = source.count
    var points = source

    points.append(V2(-12.0, -8.0))
    points.append(V2(13.0, -8.0))
    points.append(V2(0.5, 18.0))

    guard let initial = CircleTriangle(n, n + 1, n + 2, points) else {
        return []
    }

    var triangles = [initial]

    for i in 0..<n {
        var boundary = [MeshEdge]()
        var remaining = [CircleTriangle]()
        remaining.reserveCapacity(triangles.count + 6)

        for t in triangles {
            if t.contains(points[i]) {
                toggleEdge(t.a, t.b, &boundary)
                toggleEdge(t.b, t.c, &boundary)
                toggleEdge(t.c, t.a, &boundary)
            } else {
                remaining.append(t)
            }
        }

        for e in boundary {
            if let t = CircleTriangle(e.a, e.b, i, points) {
                remaining.append(t)
            }
        }

        triangles = remaining
    }

    return triangles.filter {
        $0.a < n && $0.b < n && $0.c < n
    }
}

// A polyline represented as monotone (argument, value) pairs.
func pathValue(_ knots: [V2], _ x: Float) -> Float {
    if x <= knots[0].x {
        return knots[0].y
    }

    for i in 1..<knots.count {
        let b = knots[i]
        if x <= b.x {
            let a = knots[i - 1]
            let t = (x - a.x) / (b.x - a.x)
            return lerp(a.y, b.y, t)
        }
    }

    return knots[knots.count - 1].y
}

@inline(__always)
func designDistance2(_ a: V2, _ b: V2) -> Float {
    let x = (a.x - b.x) * 1.70
    let y = a.y - b.y
    return x * x + y * y
}

struct MountainCamera {
    let anchor: V2
    let scale: V2

    init(_ canvas: Canvas) {
        switch canvas.format {
        case .wide:
            anchor = V2(0.582, 0.262)
            scale = V2(1.00, 1.00)

        case .laptop:
            anchor = V2(0.567, 0.286)
            scale = V2(1.075, 0.958)

        case .tablet:
            anchor = V2(0.557, 0.347)
            scale = V2(1.205, 0.805)

        case .phone:
            anchor = V2(0.602, 0.462)
            scale = V2(2.035, 0.759)
        }
    }

    @inline(__always)
    func project(_ p: V2) -> V2 {
        return anchor + (p - V2(0.582, 0.262)) * scale
    }

    @inline(__always)
    func unproject(_ p: V2) -> V2 {
        return (p - anchor) / scale + V2(0.582, 0.262)
    }
}

struct Terrain {
    // 0: distant range
    // 1: illuminated massif
    // 2: near ridge on the right
    // 3: dark foreground on the left
    let kind: Int
    let profile: [V2]
    let spine: [V2]
    let seed: UInt32

    init(_ kind: Int) {
        self.kind = kind

        switch kind {
        case 0:
            seed = 0x641ac23d

            profile = [
                V2(-0.22, 0.563),
                V2(-0.10, 0.486),
                V2( 0.013, 0.457),
                V2( 0.068, 0.408),
                V2( 0.103, 0.424),
                V2( 0.164, 0.369),
                V2( 0.206, 0.404),
                V2( 0.239, 0.409),
                V2( 0.304, 0.481),
                V2( 0.349, 0.452),
                V2( 0.413, 0.472),
                V2( 0.512, 0.526),
                V2( 0.595, 0.489),
                V2( 0.668, 0.438),
                V2( 0.728, 0.404),
                V2( 0.755, 0.412),
                V2( 0.802, 0.376),
                V2( 0.839, 0.408),
                V2( 0.879, 0.428),
                V2( 0.935, 0.479),
                V2( 0.993, 0.465),
                V2( 1.105, 0.515),
                V2( 1.220, 0.547)
            ]

            spine = [
                V2(0.369, 0.164),
                V2(0.520, 0.225),
                V2(0.780, 0.360),
                V2(1.400, 0.470)
            ]

        case 1:
            seed = 0x9f0e1357

            profile = [
                V2(-0.220, 0.875),
                V2(-0.085, 0.805),
                V2( 0.029, 0.733),
                V2( 0.105, 0.653),
                V2( 0.151, 0.625),
                V2( 0.192, 0.608),
                V2( 0.222, 0.565),
                V2( 0.276, 0.499),
                V2( 0.306, 0.514),
                V2( 0.353, 0.477),
                V2( 0.396, 0.462),
                V2( 0.432, 0.427),
                V2( 0.480, 0.376),
                V2( 0.505, 0.368),
                V2( 0.536, 0.331),
                V2( 0.558, 0.296),
                V2( 0.582, 0.262),
                V2( 0.603, 0.291),
                V2( 0.623, 0.346),
                V2( 0.652, 0.378),
                V2( 0.672, 0.430),
                V2( 0.700, 0.472),
                V2( 0.742, 0.503),
                V2( 0.774, 0.476),
                V2( 0.796, 0.496),
                V2( 0.832, 0.538),
                V2( 0.889, 0.569),
                V2( 0.935, 0.618),
                V2( 1.008, 0.666),
                V2( 1.125, 0.735),
                V2( 1.220, 0.748)
            ]

            // In this table the argument is y, and the value is x.
            spine = [
                V2(0.262, 0.582),
                V2(0.305, 0.574),
                V2(0.352, 0.558),
                V2(0.402, 0.527),
                V2(0.456, 0.515),
                V2(0.499, 0.490),
                V2(0.557, 0.447),
                V2(0.626, 0.423),
                V2(0.706, 0.351),
                V2(0.792, 0.321),
                V2(0.887, 0.247),
                V2(1.045, 0.174),
                V2(1.400, 0.045)
            ]

        case 2:
            seed = 0xe384af61

            profile = [
                V2(-0.220, 1.309),
                V2( 0.045, 1.116),
                V2( 0.177, 1.015),
                V2( 0.269, 0.970),
                V2( 0.338, 0.900),
                V2( 0.406, 0.851),
                V2( 0.491, 0.804),
                V2( 0.545, 0.747),
                V2( 0.609, 0.716),
                V2( 0.651, 0.672),
                V2( 0.706, 0.645),
                V2( 0.749, 0.595),
                V2( 0.786, 0.581),
                V2( 0.818, 0.550),
                V2( 0.849, 0.572),
                V2( 0.903, 0.601),
                V2( 0.957, 0.655),
                V2( 1.036, 0.691),
                V2( 1.119, 0.752),
                V2( 1.220, 0.776)
            ]

            spine = [
                V2(0.550, 0.818),
                V2(0.650, 0.794),
                V2(0.744, 0.733),
                V2(0.853, 0.694),
                V2(0.960, 0.579),
                V2(1.400, 0.395)
            ]

        default:
            seed = 0x392ce3f7

            profile = [
                V2(-0.220, 0.674),
                V2(-0.093, 0.651),
                V2(-0.018, 0.692),
                V2( 0.031, 0.676),
                V2( 0.079, 0.700),
                V2( 0.134, 0.747),
                V2( 0.177, 0.757),
                V2( 0.225, 0.795),
                V2( 0.283, 0.823),
                V2( 0.342, 0.875),
                V2( 0.417, 0.901),
                V2( 0.512, 0.951),
                V2( 0.634, 1.032),
                V2( 0.780, 1.127),
                V2( 0.937, 1.225),
                V2( 1.220, 1.309)
            ]

            spine = [
                V2(0.651, -0.093),
                V2(0.756, 0.010),
                V2(0.885, 0.089),
                V2(1.046, 0.219),
                V2(1.400, 0.361)
            ]
        }
    }

    func spacing(_ p: V2) -> Float {
        if kind == 1 {
            let dx = (p.x - 0.563) * 1.45
            let dy = p.y - 0.328
            let distance = sqrtf(dx * dx + dy * dy)
            let spread = smooth(0.0, 0.60, distance)
            return 0.027 + 0.077 * spread
        }

        if kind == 0 {
            return 0.094
        }

        if kind == 2 {
            return 0.079 + 0.033 * smooth(0.6, 1.08, p.y)
        }

        return 0.113
    }

    func makePoints() -> [V2] {
        var points = profile

        // Retain the sharp silhouette, without creating long skinny
        // triangles along the deliberately quieter stretches.
        for i in 1..<profile.count {
            let a = profile[i - 1]
            let b = profile[i]
            let distance = sqrtf(designDistance2(a, b))
            let middle = (a + b) * 0.5
            let interval = spacing(middle) * 1.60
            let count = max(1, Int(ceilf(distance / interval)))

            if count > 1 {
                for j in 1..<count {
                    let t = Float(j) / Float(count)
                    points.append(a + (b - a) * t)
                }
            }
        }

        // Explicitly seed the principal crest.
        for i in 1..<spine.count {
            let a = V2(spine[i - 1].y, spine[i - 1].x)
            let b = V2(spine[i].y, spine[i].x)
            let length = sqrtf(designDistance2(a, b))
            let middle = (a + b) * 0.5
            let spacingHere = spacing(middle) * 1.4
            let count = max(1, Int(ceilf(length / spacingHere)))

            for j in 1...count {
                let t = Float(j) / Float(count)
                let p = a + (b - a) * t
                let limit = spacing(p) * 0.42

                if p.y >= pathValue(profile, p.x) {
                    var clear = true

                    for q in points {
                        if designDistance2(p, q) < limit * limit {
                            clear = false
                            break
                        }
                    }

                    if clear {
                        points.append(p)
                    }
                }
            }
        }

        var rng = Generator(seed)
        let candidates = kind == 1 ? 5600 : 2300

        for _ in 0..<candidates {
            let x = -0.22 + rng.next() * 1.44
            let y = 0.24 + rng.next() * 1.16
            let p = V2(x, y)

            if y < pathValue(profile, x) {
                continue
            }

            let distance = spacing(p)
            let minimum = distance * distance
            var accepted = true

            for q in points {
                if designDistance2(p, q) < minimum {
                    accepted = false
                    break
                }
            }

            if accepted {
                points.append(p)
            }
        }

        // Support vertices keep the bottom and lateral edges outside
        // every intended composition.
        for i in 0...18 {
            let x = -0.22 + Float(i) * 0.080
            points.append(V2(x, 1.46))
        }

        for i in 0...6 {
            let y = 0.85 + Float(i) * 0.105

            if y > pathValue(profile, -0.22) {
                points.append(V2(-0.22, y))
            }

            if y > pathValue(profile, 1.22) {
                points.append(V2(1.22, y))
            }
        }

        return points
    }

    func height(_ p: V2, _ random: Float) -> Float {
        let ridge = pathValue(spine, p.y)
        let d = (p.x - ridge) * 1.70
        let size = spacing(p)

        let n1 = noise(p.x * 7.3, p.y * 4.8, seed)
        let n2 = noise(p.x * 15.1, p.y * 9.1, seed ^ 0xaca761c3)

        if kind == 1 {
            // An asymmetric triangular section, with a second, lower
            // rib on the unlit face.
            let slope: Float = d < 0.0 ? 0.77 : 0.87
            let section = 0.58 * p.y - abs(d) * slope

            let secondaryCenter = 0.26 + 0.22 * p.y
            let secondary = gaussian((d - secondaryCenter) / 0.125)
            let shoulder = 0.105 * secondary * smooth(0.36, 0.66, p.y)

            let roughness = 0.027 * n1 + 0.016 * n2
            let crest = gaussian(d / 0.035)

            let irregularity = random * size * (0.55 - 0.29 * crest)
            return section + shoulder + roughness + irregularity
        }

        if kind == 0 {
            let broad = 0.41 * p.y - 0.25 * abs(d)
            return broad + 0.078 * n1 + random * size * 0.60
        }

        let base = 0.48 * p.y - 0.62 * abs(d)
        let folds = 0.035 * n1 + 0.025 * n2
        return base + folds + random * size * 0.55
    }

    // A face has one normal, but the atmospheric light and the color
    // of the reflected environment vary across it.
    func shade(
        _ p: V2,
        _ normal: RGB,
        _ sun: Float,
        _ specular: Float,
        _ bounce: Float,
        _ variation: Float
    ) -> RGB {
        let x = p.x
        let y = p.y

        if kind == 0 {
            let airX = gaussian((x - 0.445) / 0.46)
            let airY = gaussian((y - 0.480) / 0.22)
            let haze = airX * airY

            var c = blend(M.mantle, M.base, 0.62)
            c += M.blue * (0.011 + 0.023 * bounce)
            c += M.sapphire * (0.048 * haze)
            c += M.azure * (0.010 + 0.036 * sun) * variation

            let depth = smooth(0.47, 0.91, y)
            return blend(c, M.deep, depth * 0.62)
        }

        if kind == 1 {
            let dx = (x - 0.544) / 0.285
            let dy = (y - 0.348) / 0.320
            let envelope = expf(-(dx * dx + dy * dy))

            let crestX = pathValue(spine, y)
            let crestDistance = abs(x - crestX)
            let crest = gaussian(crestDistance / 0.073)

            let high = 1.0 - smooth(0.30, 0.70, y)
            let cool = saturate(0.18 + 0.59 * high + 0.21 * crest)
            let mineral = blend(M.blue, M.sapphire, cool)

            let mintAmount = crest * high * 0.79
            let lightColor = blend(mineral, M.ice, mintAmount)

            let depth = smooth(0.28, 0.995, y)
            let air = 0.13 + 0.87 * envelope

            // Cold ambient sky on the shadow side.
            let ambientStrength = 0.011 + 0.043 * bounce
            var shadow = blend(M.crust, M.base, 0.43)
            shadow += M.blue * ambientStrength * (1.0 - 0.56 * depth)

            let sideLight = gaussian((x - 0.685) / 0.235)
            shadow += M.sapphire * (0.014 * sideLight * high)

            let direct = sun * (0.68 + 0.16 * crest)
            let diffuseIntensity = direct * air * variation
            var c = shadow + lightColor * diffuseIntensity

            // Broad glints on the facets tilted back towards the sky.
            let glint = specular * air * (0.118 + 0.110 * crest)
            c += blend(M.sky, M.text, 0.22) * glint

            // A trace of violet-blue from the opposite horizon.
            let reflected = saturate(normal.x * 0.84 - normal.y * 0.33)
            let violet = square(reflected) * (1.0 - sun)
            c += M.lavender * (0.009 * violet * high)

            let lowHaze = smooth(0.665, 1.04, y)
            let fog = M.deep + M.blue * 0.016
            return blend(c, fog, lowHaze * 0.73)
        }

        if kind == 2 {
            let top = 1.0 - smooth(0.545, 1.028, y)
            let local = gaussian((x - 0.681) / 0.34)

            let wash = 0.009 + 0.017 * bounce
            var c = M.ink + M.blue * wash * top

            let incident = sun * 0.105 + specular * 0.023
            let strength = incident * top * (0.38 + 0.62 * local)
            c += M.azure * strength * variation

            let low = smooth(0.775, 1.10, y)
            return blend(c, M.crust * 0.89, low * 0.62)
        }

        let top = 1.0 - smooth(0.650, 1.10, y)
        let light = sun * 0.040 + bounce * 0.012

        var c = M.crust * 0.91
        c += M.blue * (0.006 + light * top) * variation
        c += M.lavender * (0.005 * specular * top)

        return c
    }
}

// MARK: - Linear-light triangle scan converter

struct ScreenVertex {
    let x: Float
    let y: Float
    let color: RGB
}

struct ScreenTriangle {
    let a: ScreenVertex
    let b: ScreenVertex
    let c: ScreenVertex

    init(_ p: ScreenVertex, _ q: ScreenVertex, _ r: ScreenVertex) {
        var a0 = p
        var b0 = q
        var c0 = r

        if a0.y > b0.y { swap(&a0, &b0) }
        if b0.y > c0.y { swap(&b0, &c0) }
        if a0.y > b0.y { swap(&a0, &b0) }

        a = a0
        b = b0
        c = c0
    }
}

@inline(__always)
func edgeSample(
    _ a: ScreenVertex,
    _ b: ScreenVertex,
    _ y: Float
) -> ScreenVertex {
    let t = (y - a.y) / (b.y - a.y)
    let x = lerp(a.x, b.x, t)
    let color = blend(a.color, b.color, t)
    return ScreenVertex(x: x, y: y, color: color)
}

struct MountainScene {
    let canvas: Canvas
    let camera: MountainCamera
    let bins: [[ScreenTriangle]]

    // Nine subpixel coverage samples. This is inexpensive here because
    // the expensive lighting is evaluated once per mesh vertex/face.
    static let samples = 3
    static let binCount = 96

    init(_ canvas: Canvas) {
        self.canvas = canvas

        let camera = MountainCamera(canvas)
        self.camera = camera

        let binCount = MountainScene.binCount
        let samples = Float(MountainScene.samples)

        let sw = Float(canvas.width) * samples
        let sh = Float(canvas.height) * samples

        var result = [[ScreenTriangle]](
            repeating: [],
            count: binCount
        )

        let key = simd_normalize(RGB(-0.79, -0.46, -0.39))
        let halfVector = simd_normalize(RGB(-0.57, -0.58, 0.63))
        let skyDirection = simd_normalize(RGB(0.39, -0.89, 0.25))

        for layer in 0...3 {
            let terrain = Terrain(layer)
            let points = terrain.makePoints()
            let faces = triangulate(points)

            var rng = Generator(terrain.seed ^ 0x184eafb9)
            var space = [RGB]()
            space.reserveCapacity(points.count)

            for p in points {
                let z = terrain.height(p, rng.signed())
                space.append(RGB(p.x * 1.70, p.y, z))
            }

            for face in faces {
                let p0 = points[face.a]
                let p1 = points[face.b]
                let p2 = points[face.c]

                let center = (p0 + p1 + p2) / Float(3.0)

                if center.y < pathValue(terrain.profile, center.x) {
                    continue
                }

                let a = space[face.a]
                let b = space[face.b]
                let c = space[face.c]

                var geometric = simd_cross(b - a, c - a)
                let length2 = simd_dot(geometric, geometric)

                if length2 < 1.0e-14 {
                    continue
                }

                if geometric.z < 0.0 {
                    geometric = -geometric
                }

                let normal = geometric / sqrtf(length2)

                let nl = max(0.0, simd_dot(normal, key))
                let direct = powf(saturate(nl * 1.39), 1.67)

                let nh = saturate(simd_dot(normal, halfVector))
                let specular = powf(nh, 25.0)

                let nb = saturate(simd_dot(normal, skyDirection))
                let bounce = nb * nb

                let variation = 0.90 + 0.19 * rng.next()

                func vertex(_ point: V2) -> ScreenVertex {
                    let position = camera.project(point)

                    let color = terrain.shade(
                        point,
                        normal,
                        direct,
                        specular,
                        bounce,
                        variation
                    )

                    return ScreenVertex(
                        x: position.x * sw,
                        y: position.y * sh,
                        color: color
                    )
                }

                let triangle = ScreenTriangle(
                    vertex(p0),
                    vertex(p1),
                    vertex(p2)
                )

                if triangle.c.y <= 0.0 || triangle.a.y >= sh {
                    continue
                }

                if triangle.c.y - triangle.a.y < 0.0001 {
                    continue
                }

                let binScale = Float(binCount) / sh

                let first = max(
                    0,
                    Int(floorf(triangle.a.y * binScale))
                )

                let last = min(
                    binCount - 1,
                    Int(floorf(triangle.c.y * binScale))
                )

                if first <= last {
                    for i in first...last {
                        result[i].append(triangle)
                    }
                }
            }
        }

        bins = result
    }

    @inline(__always)
    func sky(_ x: Float, _ y: Float) -> RGB {
        let p = camera.unproject(V2(x, y))
        let altitude = smooth(-0.105, 0.61, p.y)

        var c = blend(M.crust * 0.95, M.deep, altitude)

        let broadX = (p.x - 0.470) / 0.535
        let broadY = (p.y - 0.515) / 0.317
        let broadGlow = expf(-square(broadX) - square(broadY))

        let localX = (p.x - 0.477) / 0.225
        let localY = (p.y - 0.395) / 0.205
        let localGlow = expf(-square(localX) - square(localY))

        let eastern = gaussian((p.x - 0.738) / 0.25)
        let highGlow = gaussian((p.y - 0.291) / 0.236)

        c += M.blue * (0.041 * broadGlow)
        c += M.sapphire * (0.093 * localGlow)
        c += M.teal * (0.018 * eastern * highGlow)

        // Barely visible large-scale variation in the atmosphere.
        let air = noise(p.x * 4.1, p.y * 3.1, 0x3e7c98a1)
        c += M.blue * (0.0025 * air * altitude)

        return c
    }

    func drawRow(_ row: Int, _ destination: UnsafeMutablePointer<RGB>) {
        let width = canvas.width
        let height = canvas.height

        let samples = MountainScene.samples
        let subWidth = width * samples
        let subHeight = height * samples

        let py = (Float(row) + 0.5) * canvas.ih

        var skyLine = [RGB](repeating: RGB.zero, count: width)

        for x in 0..<width {
            let px = (Float(x) + 0.5) * canvas.iw
            skyLine[x] = sky(px, py)
        }

        var line = [RGB](repeating: RGB.zero, count: subWidth)

        for sy in 0..<samples {
            let sampleY = row * samples + sy
            let y = Float(sampleY) + 0.5

            let index = sampleY * MountainScene.binCount / subHeight
            let triangles = bins[min(index, MountainScene.binCount - 1)]

            line.withUnsafeMutableBufferPointer { buffer in
                guard let pixels = buffer.baseAddress else { return }

                for x in 0..<width {
                    let start = x * 3
                    let c = skyLine[x]
                    pixels[start] = c
                    pixels[start + 1] = c
                    pixels[start + 2] = c
                }

                // The half-open scanline convention makes adjacent
                // triangles meet without bright or dark cracks.
                for t in triangles {
                    if y < t.a.y || y >= t.c.y {
                        continue
                    }

                    var left = edgeSample(t.a, t.c, y)
                    var right: ScreenVertex

                    if y < t.b.y {
                        right = edgeSample(t.a, t.b, y)
                    } else {
                        right = edgeSample(t.b, t.c, y)
                    }

                    if left.x > right.x {
                        swap(&left, &right)
                    }

                    let span = right.x - left.x

                    if span < 0.00001 {
                        continue
                    }

                    let first = max(0, Int(ceilf(left.x - 0.5)))
                    let last = min(subWidth, Int(ceilf(right.x - 0.5)))

                    if first >= last {
                        continue
                    }

                    let derivative = (right.color - left.color) / span
                    let offset = Float(first) + 0.5 - left.x
                    let initial = left.color + derivative * offset

                    var position = first

                    while position < last {
                        let delta = Float(position - first)
                        pixels[position] = initial + derivative * delta
                        position += 1
                    }
                }

                for x in 0..<width {
                    let i = x * 3
                    let sum = pixels[i] + pixels[i + 1] + pixels[i + 2]
                    destination[x] += sum
                }
            }
        }

        for x in 0..<width {
            let px = (Float(x) + 0.5) * canvas.iw
            let c = destination[x] * (1.0 / 9.0)
            destination[x] = canvas.finish(c, px, py)
        }
    }
}

func renderArete(_ canvas: Canvas) -> FloatImage {
    let scene = MountainScene(canvas)
    let output = FloatImage(canvas.width, canvas.height, RGB.zero)

    DispatchQueue.concurrentPerform(iterations: canvas.height) { y in
        scene.drawRow(y, output.row(y))
    }

    return output
}

// MARK: - Paint
//
// A rolled, clear-coated metal surface. The transverse normal turns
// slowly across the crown, rapidly through the pressed shoulder,
// then opens into a larger radius on the flank.
//
// The studio is described in reflected half-angle coordinates.
// The lights therefore change width and separation with the metal.

struct PaintLayout: Sendable {
    let canvas: Canvas

    let turn: Float
    let span: Float
    let middle: Float
    let lift: Float
    let rake: Float
    let recovery: Float

    let focus: Float
    let focusWidth: Float
    let upperScale: Float
    let lowerScale: Float
    let roundingScale: Float

    let textureX: Float
    let textureY: Float
    let mediumDetail: Float
    let fineDetail: Float

    init(_ canvas: Canvas) {
        self.canvas = canvas

        let short = Float(min(canvas.width, canvas.height))

        textureX = Float(canvas.width) / short
        textureY = Float(canvas.height) / short
        mediumDetail = smooth(430.0, 1420.0, short)
        fineDetail = smooth(1190.0, 2840.0, short)

        switch canvas.format {
        case .wide:
            turn = 0.490
            span = 0.176
            middle = 0.493
            lift = 0.215
            rake = 0.112
            recovery = 0.218

            focus = 0.584
            focusWidth = 0.202
            upperScale = 1.000
            lowerScale = 1.000
            roundingScale = 1.000

        case .laptop:
            turn = 0.477
            span = 0.190
            middle = 0.501
            lift = 0.215
            rake = 0.098
            recovery = 0.203

            focus = 0.575
            focusWidth = 0.219
            upperScale = 0.970
            lowerScale = 0.982
            roundingScale = 0.950

        case .tablet:
            // Place the turning point and the principal bank
            // inside the common area of both centered crops.
            turn = 0.451
            span = 0.235
            middle = 0.531
            lift = 0.201
            rake = 0.066
            recovery = 0.167

            focus = 0.552
            focusWidth = 0.248
            upperScale = 0.904
            lowerScale = 0.942
            roundingScale = 0.858

        case .phone:
            // The ceiling ends below the clock. A longer return
            // reflection carries the lower sweep toward the dock.
            turn = 0.463
            span = 0.354
            middle = 0.647
            lift = 0.185
            rake = 0.024
            recovery = 0.069

            focus = 0.597
            focusWidth = 0.307
            upperScale = 0.673
            lowerScale = 0.921
            roundingScale = 0.670
        }
    }
}

struct PaintSection: Sendable {
    let edge: Float
    let pixel: Float

    let upperRadius: Float
    let lowerRadius: Float

    let pressure: Float
    let rounding: Float

    let key: Float
    let crown: Float
    let haunch: Float

    let ceilingHeight: Float
    let ceilingPower: Float

    let horizon: Float
    let returnPower: Float
    let returnCenter: Float
    let returnWidth: Float

    let upperTint: RGB
    let lipTint: RGB
    let lowerTint: RGB

    init(_ x: Float, _ layout: PaintLayout) {
        let canvas = layout.canvas

        let u = x - layout.turn
        let bend = tanhf(u / layout.span)

        let line = layout.middle - layout.lift * bend
        edge = line + layout.rake * u + layout.recovery * u * u

        let tangent = (1.0 - bend * bend) / layout.span
        let slope = layout.rake + 2.0 * layout.recovery * u
            - layout.lift * tangent

        // A diagonal edge traverses more of a pixel than a
        // horizontal edge. All sharp reflections use this footprint.
        let dx = canvas.iw * slope
        pixel = sqrtf(canvas.ih * canvas.ih + dx * dx)

        let phone = canvas.format == .phone

        let fx = (x - layout.focus) / layout.focusWidth
        let main = gaussian(fx)

        let crownCenter = layout.focus - 0.042
        let crownWidth: Float = phone ? 0.352 : 0.235
        let high = gaussian((x - crownCenter) / crownWidth)

        let rearCenter = layout.focus + 0.155
        let rearWidth: Float = phone ? 0.453 : 0.309
        let rear = gaussian((x - rearCenter) / rearWidth)

        let front = gaussian((x - 0.122) / 0.251)
        let reach = gaussian((x - 0.373) / 0.472)

        crown = high
        haunch = rear

        // Different radii on either side of the shoulder are
        // essential: the two reflected banks must not be parallel.
        let top = 0.413 + 0.296 * high + 0.154 * front
        let side = 0.364 + 0.424 * rear + 0.051 * front

        upperRadius = top * layout.upperScale
        lowerRadius = side * layout.lowerScale

        pressure = 0.074 - 0.025 * main
        rounding = (0.0067 + 0.0065 * high) * layout.roundingScale

        key = 0.105 + 0.236 * reach + 0.704 * main

        // A second, much wider overhead diffuser turns away from
        // the key. Its reflected upper edge crosses the crown.
        let roofTurn = smooth(0.084, 0.622, x)
        ceilingHeight = 0.810 - 0.451 * roofTurn

        let roofCenter: Float = phone ? 0.266 : 0.184
        let roofWidth: Float = phone ? 0.397 : 0.296

        ceilingPower = gaussian((x - roofCenter) / roofWidth)

        // A black studio flag separates the overhead and floor
        // banks. It becomes wider as the haunch rolls away.
        let fan = smooth(0.301, 0.914, x)

        horizon = 0.121 + 0.043 * fan - 0.012 * main

        let left = gaussian((x - 0.275) / 0.304)
        returnPower = 0.318 + 0.537 * left + 0.535 * rear

        returnCenter = 0.102 + 0.145 * fan
        returnWidth = 0.116 + 0.121 * fan

        let mint = gaussian((x - layout.focus - 0.031) / 0.216)

        upperTint = blend(M.blue, M.sapphire, 0.19 + 0.69 * main)
        lipTint = blend(M.sky, M.teal, 0.23 + 0.74 * mint)
        lowerTint = blend(M.bluePearl, M.sapphire, 0.51 * rear)
    }
}

struct PaintScene: Sendable {
    let layout: PaintLayout
    let sections: [PaintSection]

    // A second pass through the blue pigment deepens the blue
    // without introducing an unrelated hue into the palette.
    let enamel: RGB
    let midnight: RGB

    init(_ canvas: Canvas) {
        let design = PaintLayout(canvas)
        layout = design

        enamel = blend(M.blue * M.blue, M.blue, 0.217)
        midnight = blend(M.crust, M.mantle, 0.385)

        var table = [PaintSection]()
        table.reserveCapacity(canvas.width)

        for i in 0..<canvas.width {
            let x = (Float(i) + 0.5) * canvas.iw
            table.append(PaintSection(x, design))
        }

        sections = table
    }

    @inline(__always)
    func filtered(
        _ distance: Float,
        _ width: Float,
        _ footprint: Float
    ) -> Float {
        let w = sqrtf(width * width + footprint * footprint)
        return gaussian(distance / w) * (width / w)
    }

    @inline(__always)
    func sample(
        _ s: PaintSection,
        _ x: Float,
        _ y: Float
    ) -> RGB {
        let d = y - s.edge

        let e = s.rounding
        let root = sqrtf(d * d + e * e)
        let invRoot = 1.0 / root

        let radius: Float = d < 0.0 ? s.upperRadius : s.lowerRadius

        // The transverse slope of a quadratic crown with a
        // rounded press line. For an orthographic view this is
        // tan(half the reflected elevation).
        let rolled = s.pressure * d * invRoot
        let slope = d / radius + rolled

        let curvature = s.pressure * e * e
            * invRoot * invRoot * invRoot

        let angularRate = 1.0 / radius + curvature
        let angularAA = 0.408 * s.pixel * angularRate
        let spatialAA = 0.408 * s.pixel

        // The cut between the studio ceiling and its black flag.
        // Small but finite roughness keeps the clear coat polished
        // rather than producing a mathematically hard silhouette.
        let edgeSoft = 0.00110 * layout.roundingScale
        let edgeWidth = sqrtf(square(edgeSoft) + square(0.73 * s.pixel))

        let overhead = 1.0 - smooth(-edgeWidth, edgeWidth, d)
        let below = 1.0 - overhead

        var color = midnight
        var flakeLight: Float = 0.0

        if overhead > 0.0 {
            let u = max(0.0, -slope)

            // Deep blue pigment remains visible between the
            // reflected sources, including the broad upper plane.
            let wash = gaussian((u - 0.209) / 0.446)
            let washPower = 0.012 + 0.084 * wash
                * (0.665 + 0.335 * s.crown)

            var upper = enamel * washPower

            // The long ceiling bank has a relatively clean far
            // edge and a generous feather toward the shoulder.
            let roof = s.ceilingHeight - u
            let roofSoft = 0.065 + 0.55 * angularAA

            let roofEdge = smooth(-roofSoft, 1.35 * roofSoft, roof)
            let roofBody = gaussian((roof - 0.127) / 0.306)

            let roofPower = 0.105 * s.ceilingPower * roofEdge * roofBody

            upper += M.bluePearl * roofPower

            // The finite end of the key turns back across the crown
            // at higher elevations. This prevents a constant-width
            // band following the shoulder.
            let shear = x + 0.226 * u
            let lateral = gaussian((shear - layout.focus) / 0.365)

            let key = s.key * (0.694 + 0.306 * lateral)

            // One large luminous diffuser, its satin face and a
            // cooler opal lip. Their widths are angular, not pixels.
            let body = filtered(u - 0.064, 0.224, angularAA)
            let face = filtered(u - 0.045, 0.116, angularAA)
            let opal = filtered(u - 0.020, 0.055, angularAA)

            let bodyGain = 0.214 * body * key
            let faceGain = 0.252 * face * key
            let opalGain = 0.253 * opal * key

            upper += s.upperTint * bodyGain
            upper += M.sapphire * faceGain
            upper += s.lipTint * opalGain

            // Very small polished bevel. The resolved face of
            // the diffuser, not this glint, carries most of the light.
            let bevelWidth = 0.0039 * layout.roundingScale
            let bevelOffset = 0.0028 * layout.roundingScale

            let bevel = filtered(d + bevelOffset, bevelWidth, spatialAA)
            let pearl = blend(s.lipTint, M.text, 0.542)

            upper += pearl * (0.157 * bevel * key)

            color += upper * overhead

            let lit = bodyGain + 0.67 * faceGain + roofPower
            flakeLight += overhead * lit
        }

        if below > 0.0 {
            let v = max(0.0, slope)
            let a = v - s.horizon

            // A dark horizon in the reflected environment. A little
            // residual blue survives in the paint underneath it.
            let flag = gaussian((v - 0.083) / 0.055)
            let pigment = 0.012 + 0.012 * (1.0 - flag)

            var side = enamel * pigment

            let rolledEdge = gaussian((v - 0.022) / 0.043)
            side += M.azure * (0.018 * rolledEdge * s.key)

            // The upper cut of the low studio bank is crisp.
            // Its illuminated face is much broader and opens
            // progressively as the lower radius increases.
            let edgeBlur = 0.012 + 0.005 * s.haunch
            let cutoff = sqrtf(square(edgeBlur) + square(1.55 * angularAA))

            let bankEdge = smooth(-cutoff, cutoff, a)

            let floorWash = gaussian((a - 0.171) / 0.378)
            let floorOpen = smooth(-0.040, 0.156, a)

            let floorPower = (0.046 + 0.048 * s.haunch)
                * floorWash * floorOpen

            side += enamel * floorPower

            let bank = filtered(
                a - s.returnCenter,
                s.returnWidth,
                angularAA
            )

            let skirt = filtered(a - 0.045, 0.291, angularAA)
            let lip = filtered(a - 0.023, 0.055, angularAA)

            let gain = s.returnPower * bankEdge

            let bluePower = gain * (0.112 * bank + 0.039 * skirt)
            let lipPower = gain * (0.027 * lip)

            side += s.lowerTint * bluePower
            side += M.azure * lipPower

            // A very broad, oblique reflection from the end wall.
            // It reaches farther down the haunch than the floor bank.
            let endWall = gaussian((x - 0.807) / 0.286)
            let wallHeight = 0.682 - 0.226 * (x - 0.680)
            let wall = gaussian((v - wallHeight) / 0.221)

            let wallPower = 0.049 * wall * endWall * floorOpen
            side += M.blue * wallPower

            color += side * below

            let lit = bluePower + floorPower * 0.64 + wallPower
            flakeLight += below * lit
        }

        // Sparse pearl in the pigment, behind the clear coat.
        // Coordinates belong to the surface, not the pixel raster.
        // Neither octave is allowed to alias at preview resolution.
        let presence = smooth(0.031, 0.144, flakeLight)

        if presence > 0.0 && layout.mediumDetail > 0.0 {
            let sx = x * layout.textureX
            let sy = y * layout.textureY

            let gx = sx + 0.027 * d
            let gy = sy + 0.051 * d * d

            let grain = noise(gx * 648.0, gy * 673.0, 0x60c15123)

            var variation = 0.044 * layout.mediumDetail * grain

            if layout.fineDetail > 0.0 {
                let fine = noise(
                    gx * 1489.0,
                    gy * 1531.0,
                    0x84df2a97
                )

                let fleck = smooth(0.455, 0.892, fine)
                let metal = 0.067 * fine + 0.148 * fleck

                variation += layout.fineDetail * metal
            }

            let sparkle = flakeLight * presence * variation
            color += M.azure * sparkle
        }

        // Keep the lower return dimensional rather than letting
        // the bottom become a uniform region of illuminated blue.
        let bottom = smooth(0.826, 1.115, y)
        color = blend(color, M.ink, 0.465 * bottom)

        let opening: Float

        switch layout.canvas.format {
        case .phone:
            opening = smooth(0.298, 0.476, y)

        case .tablet:
            opening = smooth(0.044, 0.235, y)

        case .wide, .laptop:
            opening = smooth(0.040, 0.232, y)
        }

        return blend(M.crust, color, 0.083 + 0.917 * opening)
    }

    func drawRow(
        _ row: Int,
        _ destination: UnsafeMutablePointer<RGB>
    ) {
        let canvas = layout.canvas
        let y = (Float(row) + 0.5) * canvas.ih

        for i in 0..<canvas.width {
            let x = (Float(i) + 0.5) * canvas.iw
            let color = sample(sections[i], x, y)

            destination[i] = canvas.finish(color, x, y)
        }
    }
}

func renderPaint(_ canvas: Canvas) -> FloatImage {
    let scene = PaintScene(canvas)
    let output = FloatImage(canvas.width, canvas.height, RGB.zero)

    DispatchQueue.concurrentPerform(iterations: canvas.height) { row in
        scene.drawRow(row, output.row(row))
    }

    return output
}

// MARK: - Apex
//
// The original trajectory in each format, evaluated continuously.
// A coarse nearest-parameter table seeds a local analytic projection.
// The center, tangent, width and fine striation are all evaluated
// on the cubic itself rather than on a polygonal approximation.

struct ApexCurve: Sendable {
    let a: V2
    let b: V2
    let c: V2
    let d: V2

    init(_ p0: V2, _ p1: V2, _ p2: V2, _ p3: V2) {
        let first = p1 - p0
        let second = p2 - p1
        let third = p3 - p2

        a = p0
        b = first * 3.0
        c = (second - first) * 3.0
        d = third - second * 2.0 + first
    }

    @inline(__always)
    func point(_ t: Float) -> V2 {
        return a + (b + (c + d * t) * t) * t
    }

    @inline(__always)
    func velocity(_ t: Float) -> V2 {
        return b + (c * 2.0 + d * (3.0 * t)) * t
    }

    @inline(__always)
    func acceleration(_ t: Float) -> V2 {
        return c * 2.0 + d * (6.0 * t)
    }
}

struct ApexLayout: Sendable {
    let canvas: Canvas
    let aspect: Float
    let scale: Float

    let entry: ApexCurve
    let exit: ApexCurve

    let horizon: Float
    let vanishingX: Float
    let focalLength: Float
    let widthScale: Float
    let focus: V2

    init(_ canvas: Canvas) {
        self.canvas = canvas

        let a = Float(canvas.width) * canvas.ih
        aspect = a
        scale = min(1.0, a)

        let start: V2
        let e1: V2
        let e2: V2
        let tip: V2
        let x1: V2
        let x2: V2
        let end: V2

        switch canvas.format {
        case .wide:
            start = V2(-0.077, 1.178)
            e1 = V2(0.061, 0.683)
            e2 = V2(0.680, 0.692)
            tip = V2(0.680, 0.455)

            x1 = V2(0.680, 0.254)
            x2 = V2(0.172, 0.383)
            end = V2(-0.087, 0.192)

            horizon = 0.145
            vanishingX = 0.414 * a
            focalLength = 0.871
            widthScale = 1.000

        case .laptop:
            start = V2(-0.066, 1.159)
            e1 = V2(0.035, 0.705)
            e2 = V2(0.692, 0.700)
            tip = V2(0.692, 0.458)

            x1 = V2(0.692, 0.250)
            x2 = V2(0.202, 0.375)
            end = V2(-0.092, 0.181)

            horizon = 0.144
            vanishingX = 0.422 * a
            focalLength = 0.828
            widthScale = 0.968

        case .tablet:
            start = V2(-0.035, 1.167)
            e1 = V2(0.013, 0.753)
            e2 = V2(0.719, 0.718)
            tip = V2(0.719, 0.480)

            x1 = V2(0.719, 0.273)
            x2 = V2(0.173, 0.376)
            end = V2(-0.089, 0.194)

            horizon = 0.143
            vanishingX = 0.445 * a
            focalLength = 0.767
            widthScale = 0.902

        case .phone:
            start = V2(0.141, 1.157)
            e1 = V2(-0.054, 0.787)
            e2 = V2(0.792, 0.766)
            tip = V2(0.792, 0.584)

            x1 = V2(0.792, 0.421)
            x2 = V2(0.167, 0.495)
            end = V2(-0.157, 0.328)

            horizon = 0.277
            vanishingX = 0.437 * a
            focalLength = 0.685
            widthScale = 0.706
        }

        let imageScale = V2(a, 1.0)

        entry = ApexCurve(
            start * imageScale,
            e1 * imageScale,
            e2 * imageScale,
            tip * imageScale
        )

        exit = ApexCurve(
            tip * imageScale,
            x1 * imageScale,
            x2 * imageScale,
            end * imageScale
        )

        focus = tip * imageScale
    }

    @inline(__always)
    func point(_ t: Float) -> V2 {
        if t < 0.0 {
            return entry.point(t + 1.0)
        }

        return exit.point(t)
    }

    @inline(__always)
    func refine(_ p: V2, _ t: Float) -> Float {
        let curve: ApexCurve = t < 0.0 ? entry : exit
        let u = t < 0.0 ? t + 1.0 : t

        let r = curve.point(u) - p
        let v = curve.velocity(u)
        let a = curve.acceleration(u)

        // Newton projection onto the continuous trajectory.
        // The positive lower bound keeps the iteration well
        // conditioned in unlit areas inside the bend.
        let speed = simd_dot(v, v)
        let hessian = speed + simd_dot(r, a)
        let denominator = max(0.32 * speed, hessian)

        let step = simd_dot(r, v) / denominator
        let bounded = min(0.050, max(-0.050, step))

        return min(1.0, max(-1.0, t - bounded))
    }

    @inline(__always)
    func projectedWidth(_ p: V2, _ n: V2, _ t: Float) -> Float {
        let height = max(0.011, p.y - horizon)
        let lateral = p.x - vanishingX

        let j = (lateral * n.x + height * n.y) / focalLength
        let projection = height * sqrtf(n.x * n.x + j * j)

        let brake = smooth(0.008, 0.457, -t)
        let throttle = smooth(0.006, 0.401, t)

        let groundWidth = 0.056 + 0.315 * brake + 0.493 * throttle
        let width = groundWidth * projection * widthScale

        let limit = 0.362 * widthScale
        let ratio = width / limit

        return max(0.00045, width / sqrtf(1.0 + ratio * ratio))
    }
}

struct ApexScene: Sendable {
    let layout: ApexLayout

    let columns: Int
    let rows: Int
    let seeds: [Float]

    let deepBlue: RGB

    init(_ canvas: Canvas) {
        let design = ApexLayout(canvas)
        layout = design

        deepBlue = blend(M.blue * M.blue, M.blue, 0.574)

        // This small search table is only an initial guess.
        // It does not set the final geometric resolution.
        let ny = 96
        let nx = max(36, Int((Float(ny) * design.aspect).rounded()))

        columns = nx
        rows = ny

        let count = 224
        let inverse = 1.0 / Float(count)

        var knots = [V2]()
        knots.reserveCapacity(2 * count + 1)

        for k in 0...(2 * count) {
            let t = Float(k) * inverse - 1.0
            knots.append(design.point(t))
        }

        let dx = design.aspect / Float(nx)
        let dy = 1.0 / Float(ny)

        var table = [Float]()
        table.reserveCapacity(nx * ny)

        for j in 0..<ny {
            let y = (Float(j) + 0.5) * dy

            for i in 0..<nx {
                let x = (Float(i) + 0.5) * dx
                let p = V2(x, y)

                var nearest: Float = 1000.0
                var index = 0

                for k in knots.indices {
                    let q = p - knots[k]
                    let distance = simd_dot(q, q)

                    if distance < nearest {
                        nearest = distance
                        index = k
                    }
                }

                table.append(Float(index) * inverse - 1.0)
            }
        }

        seeds = table
    }

    @inline(__always)
    func filtered(
        _ q: Float,
        _ width: Float,
        _ aa: Float
    ) -> Float {
        let w = sqrtf(width * width + aa * aa)
        return gaussian(q / w) * (width / w)
    }

    @inline(__always)
    func sheet(
        _ u: Float,
        _ start: Float,
        _ width: Float,
        _ softness: Float,
        _ aa: Float
    ) -> Float {
        let d = u - start
        let edge = sqrtf(softness * softness + 2.4 * aa * aa)

        let cut = smooth(-edge, edge, d)
        return cut * filtered(d, width, aa)
    }

    @inline(__always)
    func light(
        _ distance: Float,
        _ width: Float,
        _ t: Float
    ) -> RGB {
        let approach = smooth(-0.806, -0.087, t)
        let clipping = gaussian((t + 0.029) / 0.129)
        let release = gaussian((t - 0.179) / 0.209)

        let drive = smooth(-0.083, 0.198, t)
        let acceleration = smooth(0.012, 0.343, t)

        let fade = 1.0 - smooth(0.317, 0.953, t)
        let incoming = smooth(-1.013, -0.666, t)

        // Keep the inside edge on the original trajectory.
        // Only the outside sheets are allowed to unfurl.
        //
        // The first opening is small and fast. The second breath
        // is longer, then collapses into the distance.
        let first = gaussian((t - 0.194) / 0.134)
        let long = gaussian((t - 0.465) / 0.219)

        let opening = 0.0082 * first + 0.0395 * long
        let extra = layout.scale * acceleration * opening

        let taper = 1.0 - 0.287 * smooth(0.598, 0.952, t)
        let spread = (width + extra) * taper

        // u is positive toward the soft outer body of the light.
        let u = (0.224 * width - distance) / spread
        let aa = 0.408 * layout.canvas.ih / spread

        if u < -1.85 - 3.0 * aa || u > 2.82 + 3.0 * aa {
            return RGB.zero
        }

        let strength = 0.163 + 0.174 * approach
        let focus = 0.232 * clipping + 0.083 * release
        let power = (strength + focus) * incoming * fade

        let entry = 1.0 - smooth(-0.326, -0.032, t)
        let fan = acceleration * long

        // The sharp side is progressively better focused on exit.
        // The far end eventually loses that focus as it dissolves.
        let escape = smooth(0.585, 0.958, t)

        let softness = 0.104 * entry + 0.031
            + 0.045 * escape

        let edgeAA = sqrtf(softness * softness + 2.8 * aa * aa)
        let cut = smooth(-edgeAA, edgeAA, u + 0.017)

        let massWidth = 0.473 + 0.083 * entry + 0.116 * fan
        let mass = filtered(u - 0.093, massWidth, aa)

        let faceWidth = 0.195 + 0.080 * fan
        let face = filtered(u - 0.041, faceWidth, aa)

        let rimWidth = 0.043 + 0.024 * entry
        let rim = filtered(u - 0.023, rimWidth, aa)

        // Two partially overlapping exposures. Their inner edges
        // migrate independently across the approach, so they never
        // become a pair of fixed-width luminous rails.
        let curve = gaussian((t + 0.478) / 0.239)

        let startA = 0.139 + 0.079 * curve + 0.072 * fan
        let startB = 0.351 + 0.108 * approach - 0.037 * curve

        let coatA = sheet(u, startA, 0.283, 0.025, aa)
        let coatB = sheet(u, startB, 0.293, 0.041, aa)

        // Longitudinal variation is sampled in trajectory space.
        // The projected footprint fades each octave individually
        // before its transverse detail becomes unresolved.
        var variation: Float = 0.0

        let texture = entry * smooth(0.036, 0.209, u)

        if texture > 0.0001 && mass > 0.001 {
            let flow = u + 0.092 * t + 0.073 * curve

            let medium = 1.0 - smooth(0.17, 0.53, aa * 19.0)
            let fine = 1.0 - smooth(0.16, 0.48, aa * 57.0)
            let silk = 1.0 - smooth(0.15, 0.46, aa * 131.0)

            let a = noise(flow * 7.8, t * 3.1, 0x19d2a75b)

            variation = 0.084 * a

            if medium > 0.0 {
                let b = noise(
                    flow * 19.0 + 0.61 * a,
                    t * 2.7,
                    0x5aacde13
                )

                variation += 0.108 * medium * b
            }

            if fine > 0.0 {
                let c = noise(
                    flow * 57.0 + 0.83 * a,
                    t * 4.2,
                    0x883fd974
                )

                variation += 0.073 * fine * c
            }

            if silk > 0.0 {
                let f = noise(
                    flow * 131.0,
                    t * 5.3,
                    0xc2b5178d
                )

                variation += 0.042 * silk * f
            }

            variation *= texture
        }

        // Rich blue in the deepest passes, sapphire in the
        // middle exposures, and teal where the light releases.
        let outer = smooth(0.068, 0.692, u)

        let entryTint = blend(deepBlue, M.blue, 0.692 * approach)
        let turnTint = blend(M.sapphire, M.teal, 0.634 * drive)

        let bodyTint = blend(entryTint, turnTint, 0.778 * approach)
        let bodyColor = blend(bodyTint, deepBlue, 0.473 * outer)

        let faceBlue = blend(M.blue, M.sapphire, 0.403 + 0.597 * approach)
        let faceColor = blend(faceBlue, M.teal, 0.749 * drive)

        let edgeTint = blend(M.sky, M.teal, 0.803 * drive)
        let edgeColor = blend(edgeTint, M.text, 0.294 * clipping)

        let bodyPower = 0.557 * mass * (1.0 + variation)
        let facePower = (0.532 - 0.090 * fan) * face
        let rimPower = (0.177 + 0.128 * clipping - 0.069 * fan) * rim

        let firstPass = (0.122 * entry + 0.121 * fan) * coatA
        let secondPass = 0.081 * entry * coatB

        var light = bodyColor * bodyPower
        light += faceColor * facePower
        light += edgeColor * rimPower

        let sheetTint = blend(M.sapphire, M.sky, 0.463 * approach)
        light += sheetTint * firstPass
        light += M.bluePearl * secondPass

        light *= cut * power

        // A low-density outer veil belongs to the material.
        // Wider optical and surface scatter is integrated separately.
        let veil = filtered(u - 0.158, 0.778, aa)
        let inside = smooth(-0.673, 0.096, u)

        let veilPower = 0.035 * veil * (0.34 + 0.66 * inside)
        light += bodyColor * (veilPower * power)

        return light
    }

    func drawLightRow(
        _ row: Int,
        _ destination: UnsafeMutablePointer<RGB>
    ) {
        let canvas = layout.canvas
        let y = (Float(row) + 0.5) * canvas.ih
        let gy = min(rows - 1, Int(y * Float(rows)))
        let base = gy * columns

        // No visible energy above the distant trajectory.
        if y < layout.horizon - 0.038 * layout.scale {
            for i in 0..<canvas.width {
                destination[i] = RGB.zero
            }
            return
        }

        for i in 0..<canvas.width {
            let x = (Float(i) + 0.5) * canvas.iw
            let p = V2(x * layout.aspect, y)

            let gx = min(columns - 1, Int(x * Float(columns)))
            let seed = seeds[base + gx]

            var t = layout.refine(p, seed)
            t = layout.refine(p, t)
            t = layout.refine(p, t)

            let curve: ApexCurve = t < 0.0 ? layout.entry : layout.exit
            let local = t < 0.0 ? t + 1.0 : t

            let center = curve.point(local)
            let velocity = curve.velocity(local)

            let inverse = 1.0 / sqrtf(simd_dot(velocity, velocity))
            let normal = V2(velocity.y, -velocity.x) * inverse

            let offset = p - center
            let width = layout.projectedWidth(center, normal, t)

            // Conservative rejection outside the analytic field.
            let allowance: Float = t > 0.0 ? 0.049 * layout.scale : 0.0
            let limit = 2.94 * (width + allowance) + 3.0 * canvas.ih

            if simd_dot(offset, offset) > limit * limit {
                destination[i] = RGB.zero
                continue
            }

            let signed = simd_dot(offset, normal)
            destination[i] = light(signed, width, t)
        }
    }

    func finishRow(
        _ row: Int,
        _ emission: FloatImage,
        _ close: SoftImage,
        _ air: SoftImage,
        _ ground: SoftImage,
        _ destination: UnsafeMutablePointer<RGB>
    ) {
        let canvas = layout.canvas
        let y = (Float(row) + 0.5) * canvas.ih
        let source = emission.row(row)

        let scale = layout.scale
        let depth = max(0.040, y - layout.horizon)

        let planeOpen = smooth(0.008, 0.158, y - layout.horizon)
        let worldZ = layout.focalLength / depth

        let short = Float(min(canvas.width, canvas.height))
        let shift = Int((0.024 * short).rounded())
        let reflectedRow = max(0, row - shift)

        let textureWeight = smooth(0.063, 0.219, depth)

        let depthRate = canvas.ih * layout.focalLength / square(depth)
        let coarse = 1.0 - smooth(0.32, 0.96, 15.2 * depthRate)
        let fine = 1.0 - smooth(0.26, 0.88, 51.0 * depthRate)

        let sky = gaussian((y - layout.horizon - 0.165) / 0.242)

        for i in 0..<canvas.width {
            let x = (Float(i) + 0.5) * canvas.iw
            let px = x * layout.aspect
            let lateral = px - layout.vanishingX

            let dx = px - layout.focus.x
            let dy = y - layout.focus.y

            let a = dx / (0.568 * scale)
            let b = dy / (0.247 * scale)
            let pool = expf(-a * a - b * b)

            // A smaller pool on the viewer's side of the apex.
            // It receives the vertically spread image of the light,
            // not an independent painted copy of the trajectory.
            let rx = (dx + 0.043 * scale) / (0.222 * scale)
            let ry = (dy - 0.053 * scale) / (0.119 * scale)
            let contact = expf(-rx * rx - ry * ry)

            let reflected = ground.sample(i, reflectedRow)
            let near = close.sample(i, row)
            let mist = air.sample(i, row)

            var grain: Float = 0.0

            if textureWeight > 0.0 && coarse > 0.0 {
                let worldX = lateral / depth

                let g = noise(
                    worldX * 8.1,
                    worldZ * 15.2,
                    0xb1671c29
                )

                grain = 0.072 * coarse * g

                if fine > 0.0 {
                    let f = noise(
                        worldX * 23.0,
                        worldZ * 51.0,
                        0xb2ce794d
                    )

                    grain += 0.052 * fine * f
                }

                grain *= textureWeight
            }

            var base = blend(M.crust, M.mantle, 0.409 * planeOpen)

            base += M.blue * (0.008 * sky * planeOpen)
            base += M.sapphire * (0.015 * pool * planeOpen)

            let catchLight = 0.019 * contact * planeOpen
            base += M.azure * (catchLight * (1.0 + grain))

            let spill = 0.177 + 0.144 * pool + 0.401 * contact
            let groundGain = planeOpen * spill * (1.0 + 1.65 * grain)

            var color = base + reflected * groundGain

            color += mist * 0.237
            color += near * 0.127
            color += source[i]

            if canvas.format == .phone {
                let opening = smooth(0.259, 0.404, y)
                color = blend(M.crust, color, 0.13 + 0.87 * opening)
            }

            // Gentle common-channel shoulder for coincident
            // direct light and reflection at the tightest turn.
            let peak = max(color.x, max(color.y, color.z))

            if peak > 0.790 {
                let excess = peak - 0.790
                let rolled = 0.790 + 0.165 * excess / (0.165 + excess)
                color *= rolled / peak
            }

            destination[i] = canvas.finish(color, x, y)
        }
    }
}

func renderApex(_ canvas: Canvas) -> FloatImage {
    let scene = ApexScene(canvas)
    let emission = FloatImage(canvas.width, canvas.height, RGB.zero)

    DispatchQueue.concurrentPerform(iterations: canvas.height) { row in
        scene.drawLightRow(row, emission.row(row))
    }

    // Hold the inner edge in focus. Let the broader scatter
    // respond to the changing integrated energy of the sheets.
    let close = SoftImage(
        emission,
        sigma: 0.0047,
        workingShortSide: 1120.0
    )

    let air = SoftImage(
        emission,
        sigma: 0.0355,
        workingShortSide: 410.0
    )

    let ground = SoftImage(
        emission,
        sigma: 0.0158,
        workingShortSide: 555.0
    )

    // A grazing reflection extends toward the viewer more than
    // it spreads laterally across the surface.
    let short = Float(min(canvas.width, canvas.height))
    let stretch = 0.046 * short / ground.step
    let radius = max(1, Int(stretch.rounded()))

    let scratch = FloatImage(
        ground.image.width,
        ground.image.height,
        RGB.zero
    )

    verticalBlur(ground.image, scratch, radius)
    verticalBlur(scratch, ground.image, radius)

    let output = FloatImage(canvas.width, canvas.height, RGB.zero)

    DispatchQueue.concurrentPerform(iterations: canvas.height) { row in
        scene.finishRow(
            row,
            emission,
            close,
            air,
            ground,
            output.row(row)
        )
    }

    return output
}

// MARK: - Optical diffusion
//
// The broad scatter is identical on Lock and Home.
// Home adds a separate, much smaller defocus before exposure.
//
// Both radii are fractions of the short dimension, not fixed pixel
// counts. The smaller defocus uses a higher-resolution working image.

func downsample(_ source: FloatImage, _ step: Int) -> FloatImage {
    let width = (source.width + step - 1) / step
    let height = (source.height + step - 1) / step

    let output = FloatImage(width, height, RGB.zero)

    DispatchQueue.concurrentPerform(iterations: height) { y in
        let top = y * step
        let bottom = min(source.height, top + step)

        let dst = output.row(y)

        for x in 0..<width {
            let left = x * step
            let right = min(source.width, left + step)

            var sum = RGB.zero

            for sy in top..<bottom {
                let src = source.row(sy)

                for sx in left..<right {
                    sum += src[sx]
                }
            }

            let count = Float((right - left) * (bottom - top))
            dst[x] = sum / count
        }
    }

    return output
}

func horizontalBlur(
    _ source: FloatImage,
    _ destination: FloatImage,
    _ radius: Int
) {
    let width = source.width
    let height = source.height

    let reciprocal: Float = 1.0 / Float(radius * 2 + 1)

    DispatchQueue.concurrentPerform(iterations: height) { y in
        let src = source.row(y)
        let dst = destination.row(y)

        var sum = RGB.zero

        for k in (-radius)...radius {
            let index = max(0, min(width - 1, k))
            sum += src[index]
        }

        for x in 0..<width {
            dst[x] = sum * reciprocal

            let entering = min(width - 1, x + radius + 1)
            let leaving = max(0, x - radius)

            sum += src[entering] - src[leaving]
        }
    }
}

func verticalBlur(
    _ source: FloatImage,
    _ destination: FloatImage,
    _ radius: Int
) {
    let width = source.width
    let height = source.height

    let reciprocal: Float = 1.0 / Float(radius * 2 + 1)

    DispatchQueue.concurrentPerform(iterations: width) { x in
        var sum = RGB.zero

        for k in (-radius)...radius {
            let index = max(0, min(height - 1, k))
            sum += source.pixels[index * width + x]
        }

        for y in 0..<height {
            let offset = y * width + x
            destination.pixels[offset] = sum * reciprocal

            let entering = min(height - 1, y + radius + 1)
            let leaving = max(0, y - radius)

            let a = source.pixels[entering * width + x]
            let b = source.pixels[leaving * width + x]

            sum += a - b
        }
    }
}

func diffuse(_ image: FloatImage, _ radius: Int) {
    if radius == 0 {
        return
    }

    let temporary = FloatImage(image.width, image.height, RGB.zero)

    // Three box convolutions approximate a Gaussian while keeping
    // running time independent of the blur radius.
    for _ in 0..<3 {
        horizontalBlur(image, temporary, radius)
        verticalBlur(temporary, image, radius)
    }
}

struct SoftImage: Sendable {
    let image: FloatImage
    let step: Float

    init(
        _ source: FloatImage,
        sigma: Float,
        workingShortSide: Float
    ) {
        let short = min(source.width, source.height)

        let reduction = Float(short) / workingShortSide
        let factor = max(1, Int(reduction.rounded()))

        let reduced = downsample(source, factor)

        let relative = Float(short) * sigma / Float(factor)

        // The standard deviation of three identical box filters
        // is approximately sqrt(r * (r + 1)).
        let estimated = Int((relative - 0.48).rounded())
        let radius = max(0, estimated)

        diffuse(reduced, radius)

        self.image = reduced
        self.step = Float(factor)
    }

    @inline(__always)
    func sample(_ x: Int, _ y: Int) -> RGB {
        let u = (Float(x) + 0.5) / step - 0.5
        let v = (Float(y) + 0.5) / step - 0.5

        let fx = floorf(u)
        let fy = floorf(v)

        let tx = u - fx
        let ty = v - fy

        let ix = Int(fx)
        let iy = Int(fy)

        let x0 = max(0, min(image.width - 1, ix))
        let y0 = max(0, min(image.height - 1, iy))

        let x1 = max(0, min(image.width - 1, ix + 1))
        let y1 = max(0, min(image.height - 1, iy + 1))

        let upper = image.row(y0)
        let lower = image.row(y1)

        let a = blend(upper[x0], upper[x1], tx)
        let b = blend(lower[x0], lower[x1], tx)

        return blend(a, b, ty)
    }
}

// MARK: - Home Screen exposure

@inline(__always)
func homeTreatment(_ color: RGB) -> RGB {
    // Relative luminance in linear sRGB.
    let r = 0.2126 * color.x
    let g = 0.7152 * color.y
    let b = 0.0722 * color.z

    let luminance = max(0.0, r + g + b)

    // Approximately 55% of Lock luminance through the fabric's
    // main tonal range, with gently reduced contrast.
    //
    // One scalar is applied to all three channels. This preserves
    // linear RGB ratios and chromaticity throughout the exposure
    // adjustment: no colored floor and no channel-wise compression.
    let gain = 0.590 / (1.0 + 0.650 * luminance)
    let level = luminance * gain

    // Smooth highlight shoulder for white labels and icons.
    // Above the knee the result approaches, but never reaches,
    // a relative luminance of 0.18.
    let knee: Float = 0.120
    let headroom: Float = 0.060

    if level > knee {
        let excess = level - knee
        let rolled = headroom * excess / (headroom + excess)
        let target = knee + rolled
        let adjustedGain = target / luminance

        return color * adjustedGain
    }

    return color * gain
}

// MARK: - Color encoding and grain

@inline(__always)
func encodeSRGB(_ linear: Float) -> Float {
    let c = max(0.0, linear)

    if c <= 0.0031308 {
        return c * 12.92
    }

    return 1.055 * powf(c, 1.0 / 2.4) - 0.055
}

@inline(__always)
func quantize(_ linear: Float, _ grain: Float) -> UInt8 {
    let encoded = encodeSRGB(linear) * 255.0
    let value = min(255.0, max(0.0, encoded + grain + 0.5))

    return UInt8(value)
}

// MARK: - Scenes

struct Glow { let sigma: Float; let scatter: Float }
struct Scene { let render: (Canvas) -> FloatImage; let glow: Glow }

let scenes: [String: Scene] = [
    "silk": Scene(render: renderSilk, glow: Glow(sigma: 0.0180, scatter: 0.071)),
    "apex": Scene(render: renderApex, glow: Glow(sigma: 0.0165, scatter: 0.063)),
    "paint": Scene(render: renderPaint, glow: Glow(sigma: 0.0145, scatter: 0.058)),
    "arete": Scene(render: renderArete, glow: Glow(sigma: 0.0150, scatter: 0.082)),
]

func finishImage(_ source: FloatImage, _ home: Bool, _ glow: Glow) -> ByteImage {
    let width = source.width
    let height = source.height

    let halo = SoftImage(
        source,
        sigma: glow.sigma,
        workingShortSide: 375.0
    )

    // Home screens are softened a little, keeping some of the sharpness.
    let defocus: SoftImage?

    if home {
        defocus = SoftImage(
            source,
            sigma: 0.0029,
            workingShortSide: 1000.0
        )
    } else {
        defocus = nil
    }

    let output = ByteImage(width, height, Pixel.zero)

    DispatchQueue.concurrentPerform(iterations: height) { y in
        let src = source.row(y)
        let dst = output.row(y)

        let rowSeed = UInt32(truncatingIfNeeded: y) &* 0x85ebca77

        for x in 0..<width {
            let direct = src[x]
            let scattered = halo.sample(x, y)

            let color: RGB

            if let soft = defocus {
                let nearby = soft.sample(x, y)
                let softened = blend(direct, nearby, 0.78)

                let light = softened * 0.967 + scattered * glow.scatter
                color = homeTreatment(light)
            } else {
                color = direct * 0.967 + scattered * glow.scatter
            }

            let columnSeed = UInt32(truncatingIfNeeded: x) &* 0x9e3779b1
            let h = columnSeed ^ rowSeed ^ 0x25c179a3

            // Fine deterministic, luminance-correlated grain in
            // encoded space. It survives dimming and prevents
            // visible 8-bit contours in the long dark gradients.
            let grain = (unitHash(h) - 0.5) * 2.60

            let r = quantize(color.x, grain)
            let g = quantize(color.y, grain)
            let b = quantize(color.z, grain)

            dst[x] = Pixel(r, g, b, 255)
        }
    }

    return output
}

// MARK: - PNG output

func writePNG(_ image: ByteImage, _ url: URL) -> Bool {
    let width = image.width
    let height = image.height

    let bytesPerPixel = MemoryLayout<Pixel>.stride
    let bytesPerRow = width * bytesPerPixel
    let byteCount = bytesPerRow * height

    let data = Data(bytes: image.pixels, count: byteCount)

    guard let provider = CGDataProvider(data: data as CFData) else {
        return false
    }

    guard let space = CGColorSpace(name: CGColorSpace.sRGB) else {
        return false
    }

    // Explicit RGBA byte order. The fourth byte is always opaque.
    let order = CGBitmapInfo.byteOrder32Big.rawValue
    let alpha = CGImageAlphaInfo.noneSkipLast.rawValue
    let bitmapInfo = CGBitmapInfo(rawValue: order | alpha)

    guard let cgImage = CGImage(
        width: width,
        height: height,
        bitsPerComponent: 8,
        bitsPerPixel: 32,
        bytesPerRow: bytesPerRow,
        space: space,
        bitmapInfo: bitmapInfo,
        provider: provider,
        decode: nil,
        shouldInterpolate: false,
        intent: .defaultIntent
    ) else {
        return false
    }

    let pngType: CFString

    if #available(macOS 11.0, *) {
        pngType = UTType.png.identifier as CFString
    } else {
        pngType = "public.png" as CFString
    }

    guard let destination = CGImageDestinationCreateWithURL(
        url as CFURL,
        pngType,
        1,
        nil
    ) else {
        return false
    }

    CGImageDestinationAddImage(destination, cgImage, nil)

    return CGImageDestinationFinalize(destination)
}

// MARK: - Command line

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func main() {
    let args = CommandLine.arguments
    let names = scenes.keys.sorted()

    if args.count == 2 && args[1] == "--list" {
        print(names.joined(separator: "\n"))
        return
    }

    let usage = "usage: scenes <\(names.joined(separator: "|"))>[-home] <width> <height> <out.png> | --list"
    let home = args.count == 5 && args[1].hasSuffix("-home")

    guard args.count == 5,
          let scene = scenes[home ? String(args[1].dropLast(5)) : args[1]],
          let width = Int(args[2]), let height = Int(args[3]),
          (1...16384).contains(width), (1...16384).contains(height) else {
        fail(usage)
    }

    let image = finishImage(scene.render(Canvas(width, height)), home, scene.glow)

    guard writePNG(image, URL(fileURLWithPath: args[4])) else {
        fail("cannot write \(args[4])")
    }
}

main()
