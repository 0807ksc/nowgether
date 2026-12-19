// macOS offline audit. Sample rendered intensity, never write a modified photo.
import Foundation
import ImageIO
import CoreGraphics
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
struct Stats: Encodable {
  var file: String
  var section: String
  var luma, white, nearWhite, dark: Double
  var channelSaturation, treeLuma: Double?
  var iso, fNumber, exposureSeconds: Double?
}
for arg in CommandLine.arguments.dropFirst() {
 let url = URL(fileURLWithPath:arg)
 let name = url.lastPathComponent
 guard let src=CGImageSourceCreateWithURL(url as CFURL,nil) else { fatalError(name) }
 let exif = (CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString:Any])?[kCGImagePropertyExifDictionary] as? [CFString:Any]
 let opts:[CFString:Any] = [kCGImageSourceThumbnailMaxPixelSize:1536,kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true]
 guard let img=CGImageSourceCreateThumbnailAtIndex(src,0,opts as CFDictionary) else{fatalError(name)}
 let w=img.width, h=img.height
 let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpace(name: CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
 ctx.draw(img,in:CGRect(x:0,y:0,width:w,height:h))
 let data=ctx.data!.assumingMemoryBound(to: UInt8.self)
 let regions:[(String,Int,Int)] = name=="tree.jpg" ? [("top",0,1000),("middle",1025,2025),("bottom",2050,3050)] : [("whole",0,3050)]
 for (section,lo,hi) in regions {
  var saturated=0.0, regionSum=0.0, regionN=0.0
  var total=0.0, n=0.0, white=0.0, near=0.0, dark=0.0
  for y in (lo*h/3050)..<(hi*h/3050){
   for x in 0..<w{
    let i=(y*w+x)*4
    let l = (0.2126*Double(data[i])+0.7152*Double(data[i+1])+0.0722*Double(data[i+2]))/255.0
    if max(data[i],data[i+1],data[i+2]) == 255 { saturated+=1 }
    // Manual ROI for the leafy crown. No learned subject detection here.
    let xNorm=Double(x)/Double(w), yNorm=(Double(y)*3050/Double(h)-Double(lo))/Double(hi-lo)
    if (0.50...0.80).contains(xNorm) && (0.28...0.65).contains(yNorm) {
     regionSum+=l; regionN+=1
    }
    total+=l; n+=1
    if l>=0.98{white+=1}
    if l>=0.9{near+=1}
    if l<0.08{dark+=1}
   }
  }
  var row=Stats(file:name,section:section,luma:total/n,white:white/n,nearWhite:near/n,dark:dark/n,channelSaturation:saturated/n,treeLuma:name=="tree.jpg" ? regionSum/regionN : nil,iso:(exif?[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first?.doubleValue,fNumber:exif?[kCGImagePropertyExifFNumber] as? Double,exposureSeconds:exif?[kCGImagePropertyExifExposureTime] as? Double)
  if name=="tree.jpg" { row.exposureSeconds=nil; row.fNumber=nil; row.iso=nil }
  print(String(decoding:try encoder.encode(row),as:UTF8.self))
 }
}
