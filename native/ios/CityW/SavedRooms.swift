import Foundation
import Combine

struct CityWPlacement: Codable, Equatable {
    var sku: String
    var xMeters: Double
    var zMeters: Double
    var rotationDegrees: Double
}

struct CityWRoutePoint: Codable, Equatable {
    let x: Double
    let z: Double

    static func fits(_ route: [Self], width: Double, depth: Double) -> Bool {
        route.count <= 30 && route.allSatisfy {
            abs($0.x) <= width / 2 && abs($0.z) <= depth / 2
        }
    }
}

struct CityWRoom: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var widthMeters: Double
    var depthMeters: Double
    var placements: [CityWPlacement] = []
    var route: [CityWRoutePoint]? = nil
    var updatedAt = Date()
}

@MainActor
final class CityWSavedRooms: ObservableObject {
    @Published private(set) var rooms: [CityWRoom]
    private let file: URL

    init(directory: URL) throws {
        let folder = directory.appendingPathComponent("CityW", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        file = folder.appendingPathComponent("saved-rooms-v1.json")
        do {
            rooms = try JSONDecoder().decode([CityWRoom].self, from: Data(contentsOf: file))
        } catch let error as NSError where error.domain == NSCocoaErrorDomain &&
                error.code == NSFileReadNoSuchFileError {
            rooms = []
        }
    }

    func save(_ room: CityWRoom) throws {
        guard !room.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              (0.5...100).contains(room.widthMeters),
              (0.5...100).contains(room.depthMeters),
              CityWRoutePoint.fits(room.route ?? [], width: room.widthMeters, depth: room.depthMeters),
              room.placements.allSatisfy({
                  !$0.sku.isEmpty && $0.xMeters.isFinite && $0.zMeters.isFinite &&
                  $0.rotationDegrees.isFinite
              }) else {
            throw CityWRoomError.invalidDesign
        }
        var updated = room
        updated.updatedAt = Date()
        var next = rooms.filter { $0.id != room.id }
        next.insert(updated, at: 0)
        try persist(next)
    }

    func remove(id: UUID) throws {
        try persist(rooms.filter { $0.id != id })
    }

    private func persist(_ next: [CityWRoom]) throws {
        try JSONEncoder().encode(next).write(to: file, options: .atomic)
        rooms = next
    }
}

enum CityWRoomError: Error {
    case invalidDesign
}
