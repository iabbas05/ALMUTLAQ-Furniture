import ARKit
import AVFoundation
import RealityKit
import RoomPlan
import SwiftUI

struct CityWARScreen: View {
    let product: CityWProduct
    var scanFirst = false
    var savedRooms: CityWSavedRooms? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var session: ARSession?
    @State private var scanning = false
    @State private var scanningAvailable = false
    @State private var scanSize: String?
    @State private var unavailable = false
    @State private var chosen: CityWProduct?
    @State private var command = Command()
    @State private var hasSelection = false
    @State private var floorHint = false
    @State private var hasPlacedItems = false
    @State private var confirmClear = false
    @State private var mode = Mode.place
    @State private var measure = CityWPointMeasure()
    @State private var route: [SIMD3<Float>] = []
    @State private var roomFrame: CityWScannedFrame?
    @State private var saveResult: SaveResult?

    enum Mode: Hashable { case place, measure, route }

    struct SaveResult: Identifiable {
        var id = UUID()
        let message: String
        var saved = false
    }

    struct Command: Equatable {
        var id = UUID()
        var action: Action = .none
        enum Action { case none, rotate, remove, clear, save }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let session, !scanning {
                CityWARCamera(session: session, product: chosen ?? product, command: command, selected: $hasSelection,
                               floorHint: $floorHint, hasPlacedItems: $hasPlacedItems,
                               roomFrame: roomFrame, onSave: save, mode: mode, measure: $measure, route: $route)
                    .ignoresSafeArea()
            } else if unavailable {
                Text("الكاميرا غير متاحة. تأكد من إذن الكاميرا في الإعدادات.")
                    .foregroundStyle(.white).padding()
            } else { ProgressView().tint(.white) }
            VStack(alignment: .leading) {
                HStack {
                    Button("إغلاق") { dismiss() }
                    Spacer()
                    Text("Camera Room").bold()
                    if scanningAvailable && session != nil {
                        Button("مسح LiDAR") { hasSelection = false; hasPlacedItems = false; floorHint = false; scanSize = nil; roomFrame = nil; measure = CityWPointMeasure(); route = []; scanning = true }
                    }
                }.padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                Spacer()
                if session != nil && !scanning {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("وضع الكاميرا", selection: $mode) {
                            Text("ترتيب الأثاث").tag(Mode.place)
                            Text("قياس المسافة").tag(Mode.measure)
                            if savedRooms != nil { Text("المسار").tag(Mode.route) }
                        }.pickerStyle(.segmented).onChange(of: mode) { _, _ in floorHint = false }
                        if mode == .measure {
                            measureControls
                        } else if mode == .route {
                            routeControls
                        } else {
                            placementControls
                        }
                    }.padding().frame(maxWidth: .infinity, alignment: .leading)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                }
            }.padding()
        }
        .task {
            guard session == nil else { return }
            guard ARWorldTrackingConfiguration.isSupported else { unavailable = true; return }
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            guard !Task.isCancelled else { return }
            guard granted else { unavailable = true; return }
            scanningAvailable = RoomCaptureSession.isSupported
            if scanFirst && scanningAvailable { scanning = true }
            session = ARSession()
        }
        .confirmationDialog("تحذف كل القطع من معاينة الكاميرا؟", isPresented: $confirmClear) {
            Button("حذف الكل", role: .destructive) { command = Command(action: .clear) }
        }
        .fullScreenCover(isPresented: $scanning) {
            if let session {
                CityWScanScreen(session: session, onFrame: { roomFrame = $0 }) { width, depth in
                    scanSize = "مقاسات المسح: " + width.formatted(.number.precision(.fractionLength(2))) +
                               " × " + depth.formatted(.number.precision(.fractionLength(2))) + " م"
                    scanning = false
                }
            }
        }
        .alert(item: $saveResult) { result in
            Alert(title: Text(result.message), dismissButton: .default(Text("تم")) {
                if result.saved { dismiss() }
            })
        }
        .onDisappear { if !scanning { session?.pause() } }
    }

    @ViewBuilder private var placementControls: some View {
        if let scanSize { Text(scanSize).font(.caption) }
        if floorHint {
            Label("حرّك الكاميرا ببطء باتجاه الأرضية وحاول مرة ثانية.", systemImage: "viewfinder")
                .font(.caption).foregroundStyle(.orange)
        }
        Text((chosen ?? product).name).font(.headline)
        Text("اختر قطعة والمس الأرضية لإضافتها. اسحب القطعة لتحريكها.").font(.subheadline)
        ScrollView(.horizontal) {
            HStack {
                ForEach(CityWProduct.all.filter(\.official)) { item in
                    Button { chosen = item } label: {
                        Text(item.name).lineLimit(1)
                            .fontWeight((chosen ?? product).id == item.id ? .bold : .regular)
                    }.buttonStyle(.bordered)
                }
            }
        }
        HStack {
            Button { command = Command(action: .rotate) } label: { Label("تدوير", systemImage: "rotate.right") }
            Button(role: .destructive) { command = Command(action: .remove) } label: { Label("حذف", systemImage: "trash") }
        }.buttonStyle(.bordered).disabled(!hasSelection)
        if savedRooms != nil && hasPlacedItems {
            Button {
                command = Command(action: .save)
            } label: { Label("احفظ الترتيب", systemImage: "tray.and.arrow.down") }
                .buttonStyle(.borderedProminent).disabled(roomFrame == nil)
            if roomFrame == nil {
                Text("امسح الغرفة بـ LiDAR قبل حفظ مواضع القطع.").font(.caption)
            }
        }
        if hasPlacedItems {
            Button("حذف كل القطع", role: .destructive) { confirmClear = true }
                .font(.footnote)
        }
    }

    private var measureControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            if floorHint {
                Label("وجّه الكاميرا نحو سطح واضح واختر نقطة أبعد.", systemImage: "viewfinder")
                    .font(.caption).foregroundStyle(.orange)
            }
            if let meters = measure.distance {
                let centimeters = (meters * 100).formatted(.number.precision(.fractionLength(0)))
                Text("المسافة ≈ " + centimeters + " سم")
                    .font(.title2.monospacedDigit().bold())
            } else {
                Text(measure.start == nil ? "المس النقطة الأولى." : "المس النقطة الثانية.")
                    .font(.headline)
            }
            Text("قياس تقريبي بالكاميرا. تأكد بمتر قبل الشراء.")
                .font(.caption).foregroundStyle(.secondary)
            if measure.start != nil {
                Button("مسح القياس", systemImage: "arrow.counterclockwise") {
                    measure = CityWPointMeasure()
                    floorHint = false
                }.buttonStyle(.bordered)
            }
        }
    }

    private var routeControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            if roomFrame == nil {
                Text("امسح الغرفة المستطيلة بـ LiDAR عشان تحفظ المسار بالإحداثيات الصحيحة.")
            } else if floorHint {
                Text("اختر نقطة على الأرضية داخل حدود الغرفة.")
            } else {
                Text("المس الأرضية بالترتيب من نقطة البداية إلى الوجهة.")
            }
            LabeledContent("نقاط المسار", value: route.count.formatted()).font(.subheadline)
            HStack {
                Button("تراجع", systemImage: "arrow.uturn.backward") {
                    route.removeLast()
                    floorHint = false
                }.disabled(route.isEmpty)
                Button("احفظ التصميم", systemImage: "square.and.arrow.down") {
                    command = Command(action: .save)
                }.disabled(route.count < 2)
            }.buttonStyle(.bordered)
        }.font(.callout)
    }

    private func save(_ room: CityWRoom?) {
        guard let room, let savedRooms else {
            saveResult = SaveResult(message: "تأكد إن القطع والمسار داخل حدود الغرفة وحاول مرة ثانية.")
            return
        }
        do {
            try savedRooms.save(room)
            saveResult = SaveResult(message: "حفظنا ترتيب الأثاث في تخطيط الغرف.", saved: true)
        } catch {
            saveResult = SaveResult(message: "تعذّر حفظ الغرفة على الجهاز. حاول مرة ثانية.")
        }
    }
}

private struct CityWARCamera: UIViewRepresentable {
    let session: ARSession
    let product: CityWProduct
    let command: CityWARScreen.Command
    @Binding var selected: Bool
    @Binding var floorHint: Bool
    @Binding var hasPlacedItems: Bool
    let roomFrame: CityWScannedFrame?
    let onSave: (CityWRoom?) -> Void
    let mode: CityWARScreen.Mode
    @Binding var measure: CityWPointMeasure
    @Binding var route: [SIMD3<Float>]

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        view.session = session
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        let coaching = ARCoachingOverlayView()
        coaching.session = session
        coaching.goal = .horizontalPlane
        coaching.activatesAutomatically = true
        coaching.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(coaching)
        NSLayoutConstraint.activate([
            coaching.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            coaching.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            coaching.topAnchor.constraint(equalTo: view.topAnchor),
            coaching.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        view.session.run(config)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.place(_:)))
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.drag(_:)))
        pan.maximumNumberOfTouches = 1
        tap.require(toFail: pan)
        view.addGestureRecognizer(tap)
        view.addGestureRecognizer(pan)
        return view
    }

    func updateUIView(_ view: ARView, context: Context) {
        let coordinator = context.coordinator
        if coordinator.parent.mode != mode { coordinator.dragging = nil }
        coordinator.parent = self
        coordinator.updateMeasure(in: view)
        coordinator.updateRoute(in: view)
        guard coordinator.lastCommand != command.id else { return }
        coordinator.lastCommand = command.id
        switch command.action {
        case .none: break
        case .rotate:
            if let item = coordinator.current { item.orientation *= simd_quatf(angle: .pi / 8, axis: [0, 1, 0]) }
        case .remove:
            coordinator.current?.removeFromParent()
            coordinator.current = nil
            coordinator.dragging = nil
            let remaining = coordinator.root.children.count > 0
            Task { @MainActor in
                selected = false
                hasPlacedItems = remaining
            }
        case .save:
            let room = coordinator.makeRoom()
            Task { @MainActor in onSave(room) }
        case .clear:
            for child in Array(coordinator.root.children) { child.removeFromParent() }
            coordinator.current = nil
            coordinator.dragging = nil
            Task { @MainActor in
                selected = false
                hasPlacedItems = false
            }
        }
    }

    @MainActor final class Coordinator: NSObject {
        var parent: CityWARCamera
        var lastCommand: UUID
        var current: Entity?
        var dragging: Entity?
        var dragOffset: SIMD3<Float> = .zero
        private let measurementAnchor = AnchorEntity(world: SIMD3<Float>.zero)
        private var renderedMeasure = CityWPointMeasure()
        private let routeAnchor = AnchorEntity(world: SIMD3<Float>.zero)
        private var renderedRoute: [SIMD3<Float>] = []
        let root = AnchorEntity(world: SIMD3<Float>.zero)

        init(_ parent: CityWARCamera) {
            self.parent = parent
            lastCommand = parent.command.id
        }

        func updateMeasure(in view: ARView) {
            measurementAnchor.isEnabled = parent.mode == .measure
            guard renderedMeasure != parent.measure else { return }
            renderedMeasure = parent.measure
            for child in Array(measurementAnchor.children) { child.removeFromParent() }
            guard let start = renderedMeasure.start else { return }
            if measurementAnchor.scene == nil { view.scene.addAnchor(measurementAnchor) }
            let material = SimpleMaterial(color: .systemTeal, isMetallic: false)
            func vector(_ p: SIMD3<Double>) -> SIMD3<Float> {
                SIMD3(Float(p.x), Float(p.y), Float(p.z))
            }
            for point in [renderedMeasure.start, renderedMeasure.end].compactMap({ $0 }) {
                let marker = ModelEntity(mesh: .generateSphere(radius: 0.013), materials: [material])
                measurementAnchor.addChild(marker)
                marker.setPosition(vector(point), relativeTo: nil)
            }
            if let end = renderedMeasure.end, let distance = renderedMeasure.distance {
                let delta = vector(end - start)
                let segment = ModelEntity(
                    mesh: CityWCylinderMesh.make(height: Float(distance), radius: 0.004), materials: [material])
                measurementAnchor.addChild(segment)
                segment.setPosition(vector((start + end) / 2), relativeTo: nil)
                segment.orientation = simd_quatf(from: [0, 1, 0], to: simd_normalize(delta))
            }
        }

        private func measurePoint(at point: CGPoint, in view: ARView) {
            let hit = view.raycast(from: point, allowing: .existingPlaneGeometry, alignment: .any).first
                ?? view.raycast(from: point, allowing: .estimatedPlane, alignment: .any).first
            guard let hit else { parent.floorHint = true; return }
            let position = hit.worldTransform.columns.3
            let world = SIMD3(Double(position.x), Double(position.y), Double(position.z))
            parent.floorHint = !parent.measure.append(world)
        }

        func updateRoute(in view: ARView) {
            routeAnchor.isEnabled = parent.mode == .route
            guard renderedRoute != parent.route else { return }
            renderedRoute = parent.route
            for child in Array(routeAnchor.children) { child.removeFromParent() }
            guard !renderedRoute.isEmpty else { return }
            if routeAnchor.scene == nil { view.scene.addAnchor(routeAnchor) }
            let material = SimpleMaterial(color: .systemTeal, isMetallic: false)
            let elevation = SIMD3<Float>(0, 0.025, 0)
            for point in renderedRoute {
                let marker = ModelEntity(mesh: .generateSphere(radius: 0.035), materials: [material])
                routeAnchor.addChild(marker)
                marker.setPosition(point + elevation, relativeTo: nil)
            }
            for (a, b) in zip(renderedRoute, renderedRoute.dropFirst()) {
                let delta = b - a
                let length = simd_length(delta)
                guard length >= 0.05 else { continue }
                let segment = ModelEntity(mesh: CityWCylinderMesh.make(height: length, radius: 0.012),
                                          materials: [material])
                routeAnchor.addChild(segment)
                segment.setPosition((a + b) / 2 + elevation, relativeTo: nil)
                segment.orientation = simd_quatf(from: [0, 1, 0], to: delta / length)
            }
        }

        private func addRoutePoint(at tap: CGPoint, in view: ARView) {
            guard let frame = parent.roomFrame, parent.route.count < 30,
                  var world = floor(at: tap, in: view) else { parent.floorHint = true; return }
            let point = frame.localPoint(SIMD2(Double(world.x), Double(world.z)))
            guard abs(point.x) <= frame.width / 2, abs(point.y) <= frame.depth / 2 else {
                parent.floorHint = true
                return
            }
            if let first = parent.route.first { world.y = first.y }
            if let last = parent.route.last, simd_distance(last, world) < 0.05 { return }
            parent.route.append(world)
            parent.floorHint = false
        }

        func makeRoom() -> CityWRoom? {
            guard let frame = parent.roomFrame, (!root.children.isEmpty || parent.route.count >= 2) else { return nil }
            var placements: [CityWPlacement] = []
            for item in root.children {
                guard let product = CityWProduct.product(item.name) else { return nil }
                let world = item.position(relativeTo: nil)
                let point = frame.localPoint(SIMD2(Double(world.x), Double(world.z)))
                let axis = item.orientation.act(SIMD3<Float>(1, 0, 0))
                let yaw = frame.localYaw(atan2(-Double(axis.z), Double(axis.x)))
                guard frame.contains(center: point, width: product.width, depth: product.depth, yaw: yaw)
                else { return nil }
                placements.append(CityWPlacement(sku: product.id, xMeters: point.x, zMeters: point.y,
                                                 rotationDegrees: yaw * 180 / .pi))
            }
            let route = parent.route.map { point in
                let local = frame.localPoint(SIMD2(Double(point.x), Double(point.z)))
                return CityWRoutePoint(x: local.x, z: local.y)
            }
            return CityWRoom(name: "غرفة من الكاميرا", widthMeters: frame.width,
                             depthMeters: frame.depth, placements: placements,
                             route: route.count >= 2 ? route : nil)
        }

        private func item(at point: CGPoint, in view: ARView) -> Entity? {
            var hit = view.entity(at: point)
            while let entity = hit {
                if entity.parent === root { return entity }
                hit = entity.parent
            }
            return nil
        }

        private func floor(at point: CGPoint, in view: ARView) -> SIMD3<Float>? {
            guard let hit = view.raycast(from: point, allowing: .existingPlaneGeometry, alignment: .horizontal)
                .first(where: { ($0.anchor as? ARPlaneAnchor)?.classification == .floor })
                ?? view.raycast(from: point, allowing: .estimatedPlane, alignment: .horizontal).first else { return nil }
            let t = hit.worldTransform.columns.3
            return SIMD3<Float>(t.x, t.y, t.z)
        }

        @objc func place(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? ARView else { return }
            let point = gesture.location(in: view)
            if parent.mode == .route {
                addRoutePoint(at: point, in: view)
                return
            }
            if parent.mode == .measure {
                measurePoint(at: point, in: view)
                return
            }
            if let hit = item(at: point, in: view) {
                current = hit
                parent.selected = true
                return
            }
            guard let position = floor(at: point, in: view) else {
                parent.floorHint = true
                return
            }
            parent.floorHint = false
            if root.scene == nil { view.scene.addAnchor(root) }
            let item = Entity()
            item.name = parent.product.id
            for part in CityWFurniture.parts(parent.product) {
                let mesh = part.cylinder
                    ? CityWCylinderMesh.make(height: part.size.y, radius: part.size.x / 2)
                    : MeshResource.generateBox(size: part.size, cornerRadius: part.radius)
                let piece = ModelEntity(mesh: mesh, materials: [SimpleMaterial(color: part.color, isMetallic: false)])
                piece.position = part.center
                item.addChild(piece)
            }
            item.generateCollisionShapes(recursive: true)
            root.addChild(item)
            item.setPosition(position, relativeTo: nil)
            parent.hasPlacedItems = true
            current = item
            parent.selected = true
        }

        @objc func drag(_ gesture: UIPanGestureRecognizer) {
            guard parent.mode == .place, let view = gesture.view as? ARView else { return }
            let point = gesture.location(in: view)
            switch gesture.state {
            case .began:
                guard let item = item(at: point, in: view),
                      let position = floor(at: point, in: view) else { return }
                dragOffset = item.position(relativeTo: nil) - position
                dragging = item
                current = item
                parent.selected = true
            case .changed:
                guard let item = dragging, let position = floor(at: point, in: view) else { return }
                let height = item.position(relativeTo: nil).y
                item.setPosition([position.x + dragOffset.x, height, position.z + dragOffset.z], relativeTo: nil)
            default: dragging = nil
            }
        }
    }
}

enum CityWFurniture {
    struct Part {
        var size: SIMD3<Float>
        var center: SIMD3<Float>
        var color: UIColor
        var radius: Float
        var cylinder = false
    }

    private struct ModelPart: Decodable {
        let size: SIMD3<Float>
        let center: SIMD3<Float>
        let color: SIMD3<Double>
        let radius: Float
        let shape: String

        var furniturePart: Part {
            Part(size: size, center: center,
                 color: UIColor(red: CGFloat(color.x), green: CGFloat(color.y), blue: CGFloat(color.z), alpha: 1),
                 radius: radius, cylinder: shape == "cylinder")
        }
    }

    private static let catalogueParts: [String: [ModelPart]] = {
        guard let url = Bundle.main.url(forResource: "cityw-models", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: [ModelPart]].self, from: data)) ?? [:]
    }()

    static func parts(_ product: CityWProduct) -> [Part] {
        if let parts = catalogueParts[product.id] { return parts.map(\.furniturePart) }
        let w = Float(product.width), d = Float(product.depth), h = Float(product.height)
        let linen = UIColor(red: 0.81, green: 0.75, blue: 0.64, alpha: 1)
        let wood = UIColor(red: 0.34, green: 0.22, blue: 0.12, alpha: 1)
        func part(_ size: SIMD3<Float>, _ center: SIMD3<Float>, _ color: UIColor, _ radius: Float) -> Part {
            Part(size: size, center: center, color: color, radius: radius)
        }
        if product.id == "DEMO-TABLE" {
            return [part([w / 2, h * 0.8, d / 2], [0, h * 0.4, 0], wood, 0.035),
                    part([w, h * 0.2, d], [0, h * 0.9, 0], wood, 0.025)]
        }
        if product.id == "DEMO-BENCH" {
            return [part([w, h, d], [0, h / 2, 0], wood, 0.035)]
        }
        var result = [
            part([w, h * 0.23, d], [0, h * 0.115, 0], wood, 0.025),
            part([w, h * 0.79, d * 0.25], [0, h * 0.605, -d * 0.375], linen, 0.07)
        ]
        for side: Float in [-1, 1] {
            result.append(part([w * 0.11, h * 0.55, d], [side * w * 0.445, h * 0.5, 0], linen, 0.06))
        }
        for seat: Float in [-1, 0, 1] {
            result.append(part([w * 0.253, h * 0.28, d * 0.70], [seat * w * 0.257, h * 0.36, d * 0.12], linen, 0.05))
        }
        return result
    }
}

@MainActor
private enum CityWCylinderMesh {
    static func make(height: Float, radius: Float) -> MeshResource {
        if #available(iOS 18.0, *) {
            return .generateCylinder(height: height, radius: radius)
        }
        let divisions = 40
        let half = height / 2
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []
        for index in 0..<divisions {
            let angles = [index, index + 1].map { Float($0) * 2 * .pi / Float(divisions) }
            let a = SIMD3<Float>(cos(angles[0]), 0, sin(angles[0]))
            let b = SIMD3<Float>(cos(angles[1]), 0, sin(angles[1]))
            let low = SIMD3<Float>(0, -half, 0)
            let high = SIMD3<Float>(0, half, 0)
            let offset = UInt32(positions.count)
            let ax: Float = a.x * radius
            let az: Float = a.z * radius
            let bx: Float = b.x * radius
            let bz: Float = b.z * radius
            let lowerA = SIMD3<Float>(ax, -half, az)
            let upperA = SIMD3<Float>(ax, half, az)
            let lowerB = SIMD3<Float>(bx, -half, bz)
            let upperB = SIMD3<Float>(bx, half, bz)
            positions.append(contentsOf: [lowerA, upperA, lowerB, upperB, high, upperB,
                                          upperA, low, lowerA, lowerB])
            let topNormal = SIMD3<Float>(0, 1, 0)
            let bottomNormal = SIMD3<Float>(0, -1, 0)
            normals.append(contentsOf: [a, a, b, b, topNormal, topNormal, topNormal,
                                        bottomNormal, bottomNormal, bottomNormal])
            let faces: [UInt32] = [0, 1, 2, 2, 1, 3, 4, 5, 6, 7, 8, 9]
            indices += faces.map { offset + $0 }
        }
        var mesh = MeshDescriptor(name: "CityW cylinder")
        mesh.positions = MeshBuffers.Positions(positions)
        mesh.normals = MeshBuffers.Normals(normals)
        mesh.primitives = .triangles(indices)
        return (try? MeshResource.generate(from: [mesh]))
            ?? .generateBox(size: [radius * 2, height, radius * 2])
    }
}
