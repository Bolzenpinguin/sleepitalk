// Usage: swift tools/strip_alpha.swift <png>  – rewrites the PNG without alpha channel.
import AppKit
let url = URL(fileURLWithPath: CommandLine.arguments[1])
let src = NSImage(contentsOf: url)!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let ctx = CGContext(data: nil, width: src.width, height: src.height, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.draw(src, in: CGRect(x: 0, y: 0, width: src.width, height: src.height))
try! NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!.write(to: url)
