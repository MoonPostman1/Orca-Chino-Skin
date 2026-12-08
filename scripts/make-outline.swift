import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let source = URL(fileURLWithPath: CommandLine.arguments[1])
let target = URL(fileURLWithPath: CommandLine.arguments[2])

guard let imgSource = CGImageSourceCreateWithURL(source as CFURL, nil),
      let cgImage = CGImageSourceCreateImageAtIndex(imgSource, 0, nil) else {
    fputs("Failed to read source image\n", stderr)
    exit(1)
}

let width = cgImage.width
let height = cgImage.height
let count = width * height
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

var rgba = [UInt8](repeating: 0, count: count * 4)
guard let readCtx = CGContext(data: &rgba, width: width, height: height, bitsPerComponent: 8,
                              bytesPerRow: width * 4, space: colorSpace,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    exit(1)
}
readCtx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

// Compute perceptual luminance + chromatic channels for crisp anime linework detection
var lum = [Float](repeating: 0, count: count)
var cr = [Float](repeating: 0, count: count)
var cb = [Float](repeating: 0, count: count)
for idx in 0..<count {
    let o = idx * 4
    let r = Float(rgba[o]) / 255.0
    let g = Float(rgba[o + 1]) / 255.0
    let b = Float(rgba[o + 2]) / 255.0
    lum[idx] = 0.299 * r + 0.587 * g + 0.114 * b
    cr[idx] = r - g
    cb[idx] = b - 0.5 * (r + g)
}

// Scharr gradient magnitude across luminance + chroma
var edge = [Float](repeating: 0, count: count)
func scharr(_ ch: [Float], _ x: Int, _ y: Int) -> Float {
    let r0 = (y - 1) * width
    let r1 = y * width
    let r2 = (y + 1) * width
    let gx = -3 * ch[r0 + x - 1] + 3 * ch[r0 + x + 1]
           - 10 * ch[r1 + x - 1] + 10 * ch[r1 + x + 1]
           - 3 * ch[r2 + x - 1] + 3 * ch[r2 + x + 1]
    let gy = -3 * ch[r0 + x - 1] - 10 * ch[r0 + x] - 3 * ch[r0 + x + 1]
           + 3 * ch[r2 + x - 1] + 10 * ch[r2 + x] + 3 * ch[r2 + x + 1]
    return hypot(gx, gy) / 16.0
}

for y in 1..<(height - 1) {
    let row = y * width
    for x in 1..<(width - 1) {
        let gl = scharr(lum, x, y)
        let gc = max(scharr(cr, x, y), scharr(cb, x, y)) * 0.65
        let mag = max(gl, gc)
        edge[row + x] = min(1.0, max(0.0, (mag - 0.072) * 3.85))
    }
}

func gaussianBlur(_ input: [Float], radius: Int, sigma: Float) -> [Float] {
    var kernel = [Float](repeating: 0, count: radius * 2 + 1)
    var sum: Float = 0
    for k in -radius...radius {
        let w = exp(-(Float(k * k)) / (2 * sigma * sigma))
        kernel[k + radius] = w
        sum += w
    }
    for k in 0..<kernel.count { kernel[k] /= sum }

    var temp = [Float](repeating: 0, count: count)
    for y in 0..<height {
        let row = y * width
        for x in 0..<width {
            var acc: Float = 0
            for k in -radius...radius {
                let sx = min(width - 1, max(0, x + k))
                acc += input[row + sx] * kernel[k + radius]
            }
            temp[row + x] = acc
        }
    }
    var out = [Float](repeating: 0, count: count)
    for y in 0..<height {
        let row = y * width
        for x in 0..<width {
            var acc: Float = 0
            for k in -radius...radius {
                let sy = min(height - 1, max(0, y + k))
                acc += temp[sy * width + x] * kernel[k + radius]
            }
            out[row + x] = acc
        }
    }
    return out
}

let fineGlow = gaussianBlur(edge, radius: 5, sigma: 2.2)
let wideGlow = gaussianBlur(edge, radius: 14, sigma: 6.2)

func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
    let t = min(1, max(0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3 - 2 * t)
}

func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
    a + (b - a) * t
}

var output = [UInt8](repeating: 0, count: count * 4)

for y in 0..<height {
    let v = Double(y) / Double(height - 1)
    let row = y * width
    for x in 0..<width {
        let u = Double(x) / Double(width - 1)
        let idx = row + x
        let o = idx * 4

        // Focus luminous linework on Chino (hair, face, closed eyes, coffee cup, bow)
        // while keeping distant window mullions and lamp edges subtly suppressed.
        let headDist = hypot((u - 0.745) / 0.20, (v - 0.34) / 0.34)
        let torsoDist = hypot((u - 0.755) / 0.24, (v - 0.74) / 0.33)
        let characterFocus = max(1 - smoothstep(0.64, 1.15, headDist),
                                 1 - smoothstep(0.58, 1.14, torsoDist))
        let topSoft = smoothstep(0.0, 0.04, v)
        let rightSoft = smoothstep(0.0, 0.04, 1 - u)
        let weight = (0.04 + 0.96 * characterFocus) * topSoft * rightSoft

        let core = min(1.0, Double(edge[idx]) * 1.15) * weight
        let inner = min(0.96, Double(fineGlow[idx]) * 2.25) * weight
        let outer = min(0.70, Double(wideGlow[idx]) * 1.75) * weight
        let opacity = min(1.0, max(core, max(inner, outer)))

        // Multi-hue neon palette:
        // Left hair & top-left: electric ice-cyan (#58E6FF)
        // Center bangs, hairpins & eyes: luminous periwinkle-violet & soft sakura (#B693FF -> #F2A8FF)
        // Coffee cup, rabbit emblem & right lamp rim: warm champagne gold & peach amber (#FFD580 -> #FFA860)
        let diag = min(1.0, max(0.0, (u - 0.56) * 2.15 + (v - 0.14) * 0.62))
        let violetArc = sin(diag * .pi)
        let roseHint = smoothstep(0.28, 0.58, diag) * (1 - smoothstep(0.58, 0.85, diag))
        let warmRim = smoothstep(0.54, 0.94, diag)
        let cupWarmth = 1 - smoothstep(0.045, 0.17, hypot((u - 0.76) / 1.0, (v - 0.63) / 0.72))
        let goldMix = min(1.0, warmRim * 0.82 + cupWarmth * 0.62)

        var r = lerp(74, 174, violetArc * 0.88)
        var g = lerp(224, 142, violetArc * 0.78)
        var b = lerp(255, 255, violetArc)

        // Subtle orchid/sakura pink shimmer through her cheeks & hairpins
        r = lerp(r, 245, roseHint * 0.42)
        g = lerp(g, 162, roseHint * 0.32)
        b = lerp(b, 248, roseHint * 0.25)

        // Warm champagne gold on cup & lamp-lit right silhouette
        r = lerp(r, 255, goldMix)
        g = lerp(g, 206, goldMix)
        b = lerp(b, 126, goldMix)

        // Crisp starlight white-hot core on primary strokes
        let hot = pow(core, 1.3) * 0.74
        r = lerp(r, 255, hot)
        g = lerp(g, 252, hot)
        b = lerp(b, 255, hot)

        output[o] = UInt8(min(255, max(0, (opacity * r).rounded())))
        output[o + 1] = UInt8(min(255, max(0, (opacity * g).rounded())))
        output[o + 2] = UInt8(min(255, max(0, (opacity * b).rounded())))
        output[o + 3] = UInt8(min(255, max(0, (opacity * 255).rounded())))
    }
}

let provider = CGDataProvider(data: Data(output) as CFData)!
let outline = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                      bytesPerRow: width * 4, space: colorSpace,
                      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                      provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
let destination = CGImageDestinationCreateWithURL(target as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, outline, nil)
exit(CGImageDestinationFinalize(destination) ? 0 : 1)
