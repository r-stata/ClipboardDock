import AppKit
import CoreGraphics
import CoreImage
import Foundation

/// 生成磨砂玻璃风格的 App 图标（iconset → icns）
/// 图标外轮廓为 macOS 标准圆角矩形，圆角外透明。
/// 用法：swiftc generate_icon.swift -o gen_icon && ./gen_icon <输出目录>

func roundedPath(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func makeImage(size px: Int) -> CGImage? {
    let s = CGFloat(px)
    let cs = CGColorSpaceCreateDeviceRGB()

    // 背景画布留出 overscan，避免高斯模糊在边缘采样到透明像素导致发虚
    let over: CGFloat = 1.24
    let bgPx = Int(ceil(s * over))
    let bgS = CGFloat(bgPx)
    let off = (bgS - s) / 2

    guard let bgCtx = CGContext(data: nil, width: bgPx, height: bgPx, bitsPerComponent: 8,
                                bytesPerRow: 0, space: cs,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }

    // 1) 渐变底色：深靛蓝 → 青绿
    let colors = [
        CGColor(red: 0.11, green: 0.16, blue: 0.38, alpha: 1),
        CGColor(red: 0.10, green: 0.45, blue: 0.52, alpha: 1)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1]) {
        bgCtx.drawLinearGradient(grad, start: CGPoint(x: 0, y: bgS),
                                 end: CGPoint(x: bgS, y: 0), options: [])
    }

    // 2) 彩色光斑（模拟玻璃背后的景深）
    let blobs: [[CGFloat]] = [
        [0.18, 0.78, 0.46, 1.00, 0.62, 0.30, 0.85],
        [0.86, 0.76, 0.40, 0.96, 0.35, 0.55, 0.80],
        [0.74, 0.18, 0.50, 0.25, 0.82, 0.92, 0.75],
        [0.20, 0.20, 0.34, 0.98, 0.42, 0.72, 0.70]
    ]
    for b in blobs {
        let d = s * b[2]
        bgCtx.setFillColor(CGColor(red: b[3], green: b[4], blue: b[5], alpha: b[6]))
        bgCtx.fillEllipse(in: CGRect(x: off + s * b[0] - d / 2,
                                     y: off + s * b[1] - d / 2,
                                     width: d, height: d))
    }

    var base: CGImage? = bgCtx.makeImage()

    // 3) 高斯模糊，形成柔和背景
    if let baseImage = base,
       let filter = CIFilter(name: "CIGaussianBlur") {
        let ciCtx = CIContext()
        filter.setValue(CIImage(cgImage: baseImage), forKey: kCIInputImageKey)
        filter.setValue(s * 0.075, forKey: kCIInputRadiusKey)
        if let out = filter.outputImage,
           let blurred = ciCtx.createCGImage(out, from: CGRect(x: 0, y: 0, width: bgPx, height: bgPx)) {
            base = blurred
        }
    }

    // 4) 最终画布：macOS 圆角矩形轮廓，角外透明
    guard let finalCtx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8,
                                   bytesPerRow: 0, space: cs,
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }

    let outline = roundedPath(CGRect(x: 0, y: 0, width: s, height: s), s * 0.2237)

    finalCtx.saveGState()
    finalCtx.addPath(outline)
    finalCtx.clip()

    if let base = base {
        finalCtx.draw(base, in: CGRect(x: -off, y: -off, width: bgS, height: bgS))
    }

    // 5) 圆角内的磨砂玻璃面板
    let inset = s * 0.165
    let panel = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let pr = s * 0.115

    finalCtx.saveGState()
    finalCtx.addPath(roundedPath(panel, pr))
    finalCtx.clip()
    let glassColors = [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.34),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.10)
    ] as CFArray
    if let g2 = CGGradient(colorsSpace: cs, colors: glassColors, locations: [0, 1]) {
        finalCtx.drawLinearGradient(g2, start: CGPoint(x: 0, y: s),
                                    end: CGPoint(x: s, y: 0), options: [])
    }
    finalCtx.restoreGState()

    finalCtx.addPath(roundedPath(panel, pr))
    finalCtx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.72))
    finalCtx.setLineWidth(s * 0.005)
    finalCtx.strokePath()

    // 6) 背后的两张“历史卡片”
    let cardW = s * 0.245, cardH = s * 0.30, cr = s * 0.032
    let back1 = CGRect(x: s * 0.315, y: s * 0.385, width: cardW, height: cardH)
    let back2 = CGRect(x: s * 0.435, y: s * 0.315, width: cardW, height: cardH)
    finalCtx.addPath(roundedPath(back1, cr))
    finalCtx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.32))
    finalCtx.setLineWidth(s * 0.012)
    finalCtx.strokePath()
    finalCtx.addPath(roundedPath(back2, cr))
    finalCtx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.46))
    finalCtx.strokePath()

    // 7) 前景剪贴板
    let board = CGRect(x: s * 0.365, y: s * 0.335, width: cardW, height: cardH)
    finalCtx.addPath(roundedPath(board, cr))
    finalCtx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.16))
    finalCtx.fillPath()
    finalCtx.addPath(roundedPath(board, cr))
    finalCtx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.98))
    finalCtx.setLineWidth(s * 0.017)
    finalCtx.strokePath()

    // 夹子
    let clip = CGRect(x: s * 0.452, y: s * 0.605, width: s * 0.07, height: s * 0.042)
    finalCtx.addPath(roundedPath(clip, s * 0.012))
    finalCtx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.98))
    finalCtx.fillPath()

    // 内容线
    finalCtx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.78))
    finalCtx.setLineWidth(s * 0.012)
    finalCtx.setLineCap(.round)
    for (idx, y) in [0.535, 0.455, 0.385].enumerated() {
        let line = CGMutablePath()
        let x1 = s * 0.415
        let x2 = s * (idx == 2 ? 0.53 : 0.575)
        line.move(to: CGPoint(x: x1, y: s * y))
        line.addLine(to: CGPoint(x: x2, y: s * y))
        finalCtx.addPath(line)
        finalCtx.strokePath()
    }

    finalCtx.restoreGState()

    // 8) 外轮廓内缘高光，让圆角边缘更精致
    finalCtx.addPath(outline)
    finalCtx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.22))
    finalCtx.setLineWidth(s * 0.004)
    finalCtx.strokePath()

    return finalCtx.makeImage()
}

// MARK: - 输出 iconset

let args = CommandLine.arguments
guard args.count > 1 else {
    FileHandle.standardError.write("usage: gen_icon <iconset_dir>\n".data(using: .utf8)!)
    exit(1)
}
let outDir = URL(fileURLWithPath: args[1], isDirectory: true)
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let entries: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, px) in entries {
    guard let cg = makeImage(size: px) else {
        FileHandle.standardError.write("failed to render \(name)\n".data(using: .utf8)!)
        exit(2)
    }
    let rep = NSBitmapImageRep(cgImage: cg)
    guard let png = rep.representation(using: .png, properties: [:]) else { continue }
    try png.write(to: outDir.appendingPathComponent(name), options: .atomic)
    print("rendered \(name)")
}
