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
    @State private var roomFrame: CityWScannedFrame?
    @State private var saveResult: SaveResult?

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
                               roomFrame: roomFrame, onSave: save)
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
                        Button("مسح LiDAR") { hasSelection = false; hasPlacedItems = false; floorHint = false; scanSize = nil; roomFrame = nil; scanning = true }
                    }
                }.padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                Spacer()
                if session != nil && !scanning {
                    VStack(alignment: .leading, spacing: 8) {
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

    private func save(_ room: CityWRoom?) {
        guard let room, let savedRooms else {
            saveResult = SaveResult(message: "حرّك القطع داخل حدود الغرفة وحاول مرة ثانية.")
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

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        view.session = session
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = .horizontal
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
        coordinator.parent = self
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
        let root = AnchorEntity(world: SIMD3<Float>.zero)

        init(_ parent: CityWARCamera) {
            self.parent = parent
            lastCommand = parent.command.id
        }

        func makeRoom() -> CityWRoom? {
            guard let frame = parent.roomFrame, !root.children.isEmpty else { return nil }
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
            return CityWRoom(name: "غرفة من الكاميرا", widthMeters: frame.width,
                             depthMeters: frame.depth, placements: placements)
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
                    ? MeshResource.generateCylinder(height: part.size.y, radius: part.size.x / 2)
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
            guard let view = gesture.view as? ARView else { return }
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
