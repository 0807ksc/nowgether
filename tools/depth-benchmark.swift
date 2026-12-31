// swiftc -O -parse-as-library coach/engine/Sources/AstraCoach/DepthGrid.swift tools/depth-benchmark.swift -o /tmp/ng-depth
import Foundation
@main enum Benchmark {
    static func main() {
        let w = 256, h = 192
        var scene = [Float]()
        for y in 0..<h {
            for x in 0..<w {
                let dx = x-128, dy = y-96
                if dx*dx+dy*dy < 47*47 || (x>30 && x<38) { scene.append(1) }
                else if x > 180+y/6 { scene.append(1.8) }
                else { scene.append(0.2+Float(y)/480) }
            }
        }
        for n in [32,48,64,96,128,192,256] {
            var times = [Double](), mask = [UInt8]()
            let height = n*3/4
            for _ in 0..<31 {
                let start = ProcessInfo.processInfo.systemUptime
                let grid = DepthGrid(width: w,height: h,limit: n) { scene[$1*w+$0] }!
                mask = grid.mask(center: CGPoint(x: 0.5,y: 0.5))!
                times.append((ProcessInfo.processInfo.systemUptime-start)*1000)
            }
            var error = 0.0, wrong = 0
            for y in 0..<h {
                for x in 0..<w {
                    let u = max(0,(Double(x)+0.5)*Double(n)/Double(w)-0.5)
                    let v = max(0,(Double(y)+0.5)*Double(height)/Double(h)-0.5)
                    let i = Int(u), j = Int(v)
                    func row(_ y: Int) -> Double {
                        let a = Double(mask[y*n+i]), b = Double(mask[y*n+min(n-1,i+1)])
                        return a+(b-a)*(u-Double(i))
                    }
                    let value = (row(j)+(row(min(height-1,j+1))-row(j))*(v-Double(j)))/255
                    let t = min(1,max(0,(abs(Double(scene[y*w+x])-1)-0.04)/0.85))
                    let diff = abs(value-t*t*(3-2*t))
                    error += diff
                    if diff > 0.2 { wrong += 1 }
                }
            }
            print(n,height,String(format:"median %.3f ms p95 %.3f ms MAE %.3f%% >20pct %d",times.sorted()[15],times.sorted()[29],100*error/Double(w*h),wrong))
        }
    }
}
