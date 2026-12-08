import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else { fatalError("Pass the output PNG path") }
let size = 1024
let grid = 64
let tile = size / grid
let colorSpace = CGColorSpaceCreateDeviceRGB()
guard let context = CGContext(data: nil, width: size, height: size,
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("Cannot create icon canvas")
}

func square(_ x: Int, _ y: Int, _ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) {
    context.setFillColor(CGColor(colorSpace: colorSpace,
                                 components: [red, green, blue, alpha])!)
    context.fill(CGRect(x: x * tile, y: (grid - y - 1) * tile, width: tile, height: tile))
}

for y in 0..<grid {
    for x in 0..<grid {
        let corner = min(x, grid - x - 1) + min(y, grid - y - 1)
        guard corner >= 8 else { continue }
        let border = x < 2 || x > 61 || y < 2 || y > 61
        if border { square(x, y, 0.34, 0.28, 0.22) }
        else { square(x, y, 0.067, 0.062, 0.105) }
    }
}

// A square-pixel light burst: related to LaLune's palette, distinct from its moon.
for y in 16...47 {
    for x in 16...47 {
        let distance = abs(x - 31) + abs(y - 31)
        if distance >= 16 && distance <= 17 {
            square(x, y, 0.18, 0.16, 0.25)
        }
    }
}
for y in 12...51 {
    for x in 12...51 {
        let dx = abs(x - 31)
        let dy = abs(y - 31)
        let horizontal = dx <= 20 && dy <= (dx < 9 ? 3 : dx < 16 ? 2 : 1)
        let vertical = dy <= 20 && dx <= (dy < 9 ? 3 : dy < 16 ? 2 : 1)
        guard horizontal || vertical else { continue }
        let center = dx + dy
        let shade = CGFloat(min(center, 20)) / 55
        square(x, y, 1.0 - shade * 0.38, 0.82 - shade * 0.50, 0.49 - shade * 0.52)
    }
}
for y in 28...35 {
    for x in 28...35 {
        square(x, y, 0.99, 0.83, 0.53)
    }
}
for (x, y) in [(10, 31), (53, 31), (31, 10), (31, 53),
               (15, 15), (48, 15), (15, 48), (48, 48)] {
    square(x, y, 0.61, 0.46, 0.30)
}

guard let image = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL,
                                                       UTType.png.identifier as CFString, 1, nil) else {
    fatalError("Cannot write icon PNG")
}
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("Cannot finish icon PNG") }
