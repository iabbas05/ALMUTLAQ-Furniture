import Foundation

@main
struct SavedRoomsCheck {
    @MainActor
    static func main() throws {
        checkScanGeometry()
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("cityw-room-check-\(UUID())", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try CityWSavedRooms(directory: folder)
        precondition(store.rooms.isEmpty)
        let placement = CityWPlacement(sku: "DEMO-01", xMeters: 0.8, zMeters: -1.1, rotationDegrees: 30)
        var first = CityWRoom(name: "غرفة المعيشة", widthMeters: 4.8, depthMeters: 3.6, placements: [placement])
        let second = CityWRoom(name: "غرفة ثانية", widthMeters: 3.2, depthMeters: 4.1)
        first.route = [CityWRoutePoint(x: -1, z: 0.3), CityWRoutePoint(x: 1, z: -0.4)]
        try store.save(first)
        try store.save(second)

        let reopened = try CityWSavedRooms(directory: folder)
        precondition(reopened.rooms.map(\.id) == [second.id, first.id])
        precondition(reopened.rooms[1].placements == [placement])
        precondition(reopened.rooms[1].route == first.route)
        precondition(reopened.rooms[0].route == nil)

        first.name = "غرفة المعيشة بعد التعديل"
        first.placements[0].rotationDegrees = 60
        try reopened.save(first)
        let updated = try CityWSavedRooms(directory: folder)
        precondition(updated.rooms.map(\.id) == [first.id, second.id])
        precondition(updated.rooms[0].name == first.name)
        precondition(updated.rooms[0].placements == first.placements)

        let snapshot = updated.rooms
        var outsideRoute = first
        outsideRoute.route = [CityWRoutePoint(x: 25, z: 0)]
        do {
            try updated.save(outsideRoute)
            preconditionFailure("Outside route was saved")
        } catch CityWRoomError.invalidDesign {}
        first.widthMeters = .nan
        do {
            try updated.save(first)
            preconditionFailure("Invalid geometry was saved")
        } catch CityWRoomError.invalidDesign {}
        precondition(updated.rooms == snapshot)
        let unchanged = try CityWSavedRooms(directory: folder)
        precondition(unchanged.rooms == snapshot)

        try updated.remove(id: first.id)
        let final = try CityWSavedRooms(directory: folder)
        precondition(final.rooms.map(\.id) == [second.id])
        print("PASS: create, reopen, preserve placement, update without duplication, reject invalid data, delete")
    }

    static func checkScanGeometry() {
        let angle = 0.55
        func polygon(_ points: [SIMD2<Double>]) -> [CityWWallSegment] {
            let rotated = points.map {
                SIMD2($0.x * cos(angle) - $0.y * sin(angle) + 12,
                      $0.x * sin(angle) + $0.y * cos(angle) - 7)
            }
            return rotated.indices.map {
                CityWWallSegment(start: rotated[$0], end: rotated[($0 + 1) % rotated.count])
            }
        }
        let rectangle = polygon([[0, 0], [4.8, 0], [4.8, 3.6], [0, 3.6]])
        let frame = CityWRoomGeometry.scannedFrame(rectangle)!
        let worldPoint = SIMD2(12 + 2.4 * cos(angle) - 1.8 * sin(angle),
                               -7 + 2.4 * sin(angle) + 1.8 * cos(angle))
        let local = frame.localPoint(worldPoint)
        precondition(abs(local.x) < 0.001 && abs(local.y) < 0.001)
        let yaw = frame.localYaw(-angle)
        precondition(abs(sin(yaw)) < 0.001)
        precondition(frame.contains(center: .zero, width: 2.30, depth: 1.01, yaw: yaw))
        precondition(!frame.contains(center: SIMD2(2, 0), width: 2.30, depth: 1.01, yaw: yaw))
        precondition(!frame.contains(center: .zero, width: 4, depth: 1, yaw: .pi / 2))
        let size = CityWRoomGeometry.rectangle(rectangle)
        precondition(abs((size?.0 ?? 0) - 4.8) < 0.001 && abs((size?.1 ?? 0) - 3.6) < 0.001)
        precondition(CityWRoomGeometry.rectangle(Array(rectangle.dropLast())) == nil)
        precondition(CityWRoomGeometry.rectangle(polygon([[0, 0], [4.8, 0], [4.8, 2], [2, 2], [2, 3.6], [0, 3.6]])) == nil)
        precondition(CityWRoomGeometry.rectangle(polygon([[0, 0], [4.8, 0], [4, 3.6], [0, 3.6]])) == nil)
        var measure = CityWPointMeasure()
        precondition(!measure.append(SIMD3(.nan, 0, 0)))
        precondition(measure.append([2, 3, 4]) && measure.distance == nil)
        precondition(!measure.append([2.001, 3, 4]))
        precondition(measure.append([5, 7, 16]) && measure.distance == 13)
        precondition(measure.append([1, 1, 1]) && measure.distance == nil)
        print("PASS: rotated room, bounds, and two-point 3D measurement")

    }
}
