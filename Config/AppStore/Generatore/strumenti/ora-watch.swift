import AppKit
// ora <in> <out.png> <testo> [peso] : riscrive l'ora in alto a destra (Apple Watch 46 mm) con il carattere di watchOS.
let a = CommandLine.arguments
let img = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil)!, 0, nil)!
let w = img.width, h = img.height
let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
let px = ctx.data!.bindMemory(to: UInt8.self, capacity: w*h*4)
// Tratti chiari attuali: riquadro dell'ora
var minX = w, maxX = 0, minY = h, maxY = 0
for y in 20..<74 { for x in 280..<400 { let o = (y*w+x)*4; if px[o] > 200 && px[o+1] > 200 && px[o+2] > 200 { minX = min(minX,x); maxX = max(maxX,x); minY = min(minY,y); maxY = max(maxY,y) } } }
print("ora attuale", minX, maxX, minY, maxY)
for y in 24..<74 { let s = (y*w+278)*4; for x in 282..<398 { let o = (y*w+x)*4; px[o]=px[s]; px[o+1]=px[s+1]; px[o+2]=px[s+2] } }
let weight = a.count > 4 ? CGFloat(Double(a[4])!) : 500
let base = CTFontManagerCreateFontDescriptorsFromURL(URL(fileURLWithPath: "/System/Library/Fonts/SFCompact.ttf") as CFURL) as! [CTFontDescriptor]
let size: CGFloat = 34
let desc = CTFontDescriptorCreateCopyWithAttributes(base[0], [kCTFontVariationAttribute: [0x77676874: weight, 0x6F70737A: 17], kCTFontFeatureSettingsAttribute: [[kCTFontFeatureTypeIdentifierKey: 6, kCTFontFeatureSelectorIdentifierKey: 0]]] as CFDictionary)
let font = CTFontCreateWithFontDescriptor(desc, size, nil)
let line = CTLineCreateWithAttributedString(NSAttributedString(string: a[3], attributes: [.font: font, .foregroundColor: NSColor.white]))
let b = CTLineGetImageBounds(line, ctx)
print("nuova", b.width, b.height)
ctx.textPosition = CGPoint(x: CGFloat(maxX + 1) - b.maxX, y: CGFloat(h - maxY - 1) - b.minY)
CTLineDraw(line, ctx)
let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[2]) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(d, ctx.makeImage()!, nil); CGImageDestinationFinalize(d)
