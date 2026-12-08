import SwiftUI

struct CityWRoomLink: Encodable {
    struct Part: Codable {
        let size: [Float]
        let center: [Float]
        let color: [Double]
        let cylinder: Bool
        let radius: Float
    }
    let version = 1
    let width: Double
    let depth: Double
    let placements: [CityWPlacement]
    let route: [CityWRoutePoint]?
    let models: [String: [Part]]

    init(room: CityWRoom) {
        width = room.widthMeters
        depth = room.depthMeters
        placements = room.placements
        route = room.route
        models = Dictionary(uniqueKeysWithValues: Set(room.placements.map(\.sku)).compactMap { sku in
            guard let product = CityWProduct.product(sku) else { return nil }
            return (sku, CityWFurniture.parts(product).map { part in
                var red: CGFloat = 0
                var green: CGFloat = 0
                var blue: CGFloat = 0
                var alpha: CGFloat = 0
                part.color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
                return Part(size: [part.size.x, part.size.y, part.size.z],
                            center: [part.center.x, part.center.y, part.center.z],
                            color: [Double(red), Double(green), Double(blue)], cylinder: part.cylinder, radius: part.radius)
            })
        })
    }

    enum CodingKeys: String, CodingKey { case version, width, depth, placements, models, route }

    func url(base: String) -> URL? {
        guard var target = URLComponents(string: base.trimmingCharacters(in: .whitespacesAndNewlines)),
              target.scheme?.lowercased() == "https", target.host != nil,
              target.user == nil, target.password == nil, target.query == nil, target.fragment == nil,
              (0.5...100).contains(width), (0.5...100).contains(depth), placements.count <= 60,
              CityWRoutePoint.fits(route ?? [], width: width, depth: depth),
              placements.allSatisfy({ placement in
                  models[placement.sku] != nil &&
                  abs(placement.xMeters) <= width / 2 &&
                  abs(placement.zMeters) <= depth / 2 &&
                  placement.rotationDegrees.isFinite
              }),
              let data = try? JSONEncoder().encode(self) else { return nil }
        let room = data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        guard room.count <= 16000 else { return nil }
        target.fragment = "room=" + room
        return target.url
    }
}

struct CityWRoomShare: View {
    let room: CityWRoom
    @AppStorage("cityw.vr.viewer") private var viewer = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("عارض PICO") {
                    TextField("رابط العارض HTTPS", text: $viewer)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    if let url = CityWRoomLink(room: room).url(base: viewer) {
                        ShareLink(item: url) { Label("شارك رابط الغرفة", systemImage: "square.and.arrow.up") }
                        Text("افتح الرابط في PICO Browser واضغط Enter VR. الرابط يحتوي نسخة من التصميم وقت المشاركة.")
                            .foregroundStyle(.secondary)
                    } else if !viewer.isEmpty {
                        Text("تأكد من رابط HTTPS ومقاسات الغرفة ومواضع القطع. الحد ٦٠ قطعة.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("عرض الغرفة على PICO")
            .toolbar { Button("تم") { dismiss() } }
        }
    }
}
