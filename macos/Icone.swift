import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Desenha o ícone nos tamanhos usados pelo Finder.
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: pixels, height: pixels,
                                  bitsPerComponent: 8, bytesPerRow: pixels * 4,
                                  space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { fatalError("Falha ao criar o desenho do ícone.") }
        ctx.scaleBy(x: CGFloat(pixels) / 128, y: CGFloat(pixels) / 128)
        func rounded(_ box: CGRect, _ radius: CGFloat) -> CGPath {
            CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil)
        }
        let ink = CGColor(srgbRed: 0.085, green: 0.15, blue: 0.12, alpha: 1)
        let green = CGColor(srgbRed: 0.72, green: 0.94, blue: 0.39, alpha: 1)
        ctx.setFillColor(ink)
        ctx.addPath(rounded(CGRect(x: 6, y: 6, width: 116, height: 116), 26))
        ctx.fillPath()
        ctx.setStrokeColor(green)
        ctx.setLineWidth(6)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: 43, y: 60))
        ctx.addLine(to: CGPoint(x: 43, y: 74))
        ctx.addArc(center: CGPoint(x: 60, y: 74), radius: 17,
                   startAngle: .pi, endAngle: 0, clockwise: true)
        ctx.addLine(to: CGPoint(x: 77, y: 60))
        ctx.strokePath()
        ctx.setFillColor(green)
        ctx.addPath(rounded(CGRect(x: 32, y: 32, width: 56, height: 35), 8))
        ctx.fillPath()
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(4)
        for (x, h): (CGFloat, CGFloat) in [(50, 6), (60, 17), (70, 10)] {
            ctx.move(to: CGPoint(x: x, y: 49-h/2))
            ctx.addLine(to: CGPoint(x: x, y: 49+h/2))
            ctx.strokePath()
        }
        ctx.setStrokeColor(green)
        ctx.setLineWidth(3.5)
        for (a,b): (CGPoint,CGPoint) in [
            (CGPoint(x: 86,y: 85), CGPoint(x: 91,y: 91)),
            (CGPoint(x: 89,y: 78), CGPoint(x: 96,y: 80))
        ] { ctx.move(to: a); ctx.addLine(to: b); ctx.strokePath() }
        let name = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
        guard let image = ctx.makeImage(),
              let target = CGImageDestinationCreateWithURL(folder.appendingPathComponent(name) as CFURL,
                                                            UTType.png.identifier as CFString, 1, nil)
        else { fatalError("Falha ao salvar o ícone.") }
        CGImageDestinationAddImage(target, image, nil)
        guard CGImageDestinationFinalize(target) else { fatalError("Falha ao concluir o ícone.") }
    }
}
