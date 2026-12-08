import Foundation

struct CityWWallSegment {
    let start: SIMD2<Double>
    let end: SIMD2<Double>
}

struct CityWScannedFrame {
    let width: Double
    let depth: Double
    let center: SIMD2<Double>
    let widthAxis: SIMD2<Double>

    func localPoint(_ world: SIMD2<Double>) -> SIMD2<Double> {
        let p = world - center
        return SIMD2(p.x * widthAxis.x + p.y * widthAxis.y,
                     -p.x * widthAxis.y + p.y * widthAxis.x)
    }

    func localYaw(_ worldYaw: Double) -> Double {
        worldYaw + atan2(widthAxis.y, widthAxis.x)
    }

    func contains(center: SIMD2<Double>, width itemWidth: Double, depth itemDepth: Double,
                  yaw: Double) -> Bool {
        let halfX = (abs(cos(yaw)) * itemWidth + abs(sin(yaw)) * itemDepth) / 2
        let halfZ = (abs(sin(yaw)) * itemWidth + abs(cos(yaw)) * itemDepth) / 2
        return abs(center.x) + halfX <= width / 2 + 0.001 &&
               abs(center.y) + halfZ <= depth / 2 + 0.001
    }
}

enum CityWRoomGeometry {
    /// The editor supports one closed rectangular outline. Keep unusual scans in manual mode.
    static func rectangle(_ walls: [CityWWallSegment]) -> (Double, Double)? {
        scannedFrame(walls).map { ($0.width, $0.depth) }
    }

    static func scannedFrame(_ walls: [CityWWallSegment]) -> CityWScannedFrame? {
        guard walls.count == 4 else { return nil }
        func length(_ v: SIMD2<Double>) -> Double { hypot(v.x, v.y) }
        guard let baseline = walls.max(by: { length($0.end - $0.start) < length($1.end - $1.start) })
        else { return nil }
        let vector = baseline.end - baseline.start
        let span = length(vector)
        guard span.isFinite, span >= 0.5 else { return nil }
        let u = vector / span
        let v = SIMD2<Double>(-u.y, u.x)
        func local(_ point: SIMD2<Double>) -> SIMD2<Double> {
            let relative = point - baseline.start
            return SIMD2(relative.x * u.x + relative.y * u.y, relative.x * v.x + relative.y * v.y)
        }
        let segments = walls.map { CityWWallSegment(start: local($0.start), end: local($0.end)) }
        let points = segments.flatMap { [$0.start, $0.end] }
        guard points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }),
              let minX = points.map(\.x).min(), let maxX = points.map(\.x).max(),
              let minY = points.map(\.y).min(), let maxY = points.map(\.y).max() else { return nil }
        let width = maxX - minX, depth = maxY - minY
        guard (0.5...100).contains(width), (0.5...100).contains(depth) else { return nil }
        let tolerance = min(0.15, min(width, depth) * 0.1)
        let corners = [SIMD2(minX, minY), SIMD2(maxX, minY), SIMD2(maxX, maxY), SIMD2(minX, maxY)]
        func corner(_ point: SIMD2<Double>) -> Int? {
            corners.firstIndex { length($0 - point) <= tolerance }
        }
        var edges = Set<Int>()
        for segment in segments {
            guard let a = corner(segment.start), let b = corner(segment.end) else { return nil }
            if (a + 1) % 4 == b {
                edges.insert(a)
            } else if (b + 1) % 4 == a {
                edges.insert(b)
            } else {
                return nil
            }
        }
        guard edges.count == 4 else { return nil }
        let center = baseline.start + u * ((minX + maxX) / 2) + v * ((minY + maxY) / 2)
        return CityWScannedFrame(width: width, depth: depth, center: center, widthAxis: u)
    }
}

struct CityWPointMeasure: Equatable {
    private(set) var start: SIMD3<Double>?
    private(set) var end: SIMD3<Double>?

    var distance: Double? {
        guard let start, let end else { return nil }
        let offset = end - start
        return hypot(hypot(offset.x, offset.y), offset.z)
    }

    @discardableResult
    mutating func append(_ point: SIMD3<Double>) -> Bool {
        guard point.x.isFinite, point.y.isFinite, point.z.isFinite else { return false }
        if let start, end == nil {
            let offset = point - start
            guard hypot(hypot(offset.x, offset.y), offset.z) >= 0.01 else { return false }
            end = point
        } else {
            start = point
            end = nil
        }
        return true
    }
}
