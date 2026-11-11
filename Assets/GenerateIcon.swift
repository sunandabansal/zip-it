import AppKit
import Foundation

// Render the system's muted-microphone symbol into native raster app icons.
let destination=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
try FileManager.default.createDirectory(at:destination,withIntermediateDirectories:true)
func render(_ pixels:Int) throws -> Data {
    let size=CGFloat(pixels)
    let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:pixels,pixelsHigh:pixels,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let context=NSGraphicsContext(bitmapImageRep:bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=context
    context.cgContext.scaleBy(x:size/1024,y:size/1024)
    let tile=NSBezierPath(roundedRect:NSRect(x:70,y:70,width:884,height:884),xRadius:202,yRadius:202)
    NSGradient(starting:NSColor(srgbRed:0.965,green:0.847,blue:0.847,alpha:1),ending:NSColor(srgbRed:0.855,green:0.635,blue:0.651,alpha:1))!.draw(in:tile,angle:-90)
    let ink=NSColor(srgbRed:0.416,green:0.161,blue:0.212,alpha:1)
    let configuration=NSImage.SymbolConfiguration(pointSize:400,weight:.medium).applying(NSImage.SymbolConfiguration(paletteColors:[ink]))
    let glyph=NSImage(systemSymbolName:"mic.slash.fill",accessibilityDescription:"Microphone muted")!.withSymbolConfiguration(configuration)!
    let factor=min(490/glyph.size.width,535/glyph.size.height)
    let glyphSize=NSSize(width:glyph.size.width*factor,height:glyph.size.height*factor)
    glyph.draw(in:NSRect(x:(1024-glyphSize.width)/2,y:(1024-glyphSize.height)/2,width:glyphSize.width,height:glyphSize.height))
    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using:.png,properties:[:])!
}
for points in [16,32,128,256,512] {
    for scale in [1,2] {
        let name="icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try render(points*scale).write(to:destination.appendingPathComponent(name))
    }
}
