import RoomPlan
import SceneKit
import SwiftUI

struct CityWRoomsView: View {
    @ObservedObject var store: CityWSavedRooms
    @State private var selected: CityWRoom?
    @State private var sharedRoom: CityWRoom?
    @State private var deletion: CityWRoom?
    @State private var deleteFailed = false

    var body: some View {
        List {
            NavigationLink {
                CityWARScreen(product: CityWProduct.all[0], scanFirst: true, savedRooms: store)
                    .toolbar(.hidden, for: .navigationBar)
            } label: { Label("Camera Room · مسح وتجربة الأثاث", systemImage: "camera.viewfinder") }

            Button {
                selected = CityWRoom(name: "غرفة جديدة", widthMeters: 4.8, depthMeters: 3.6)
            } label: {
                Label("إنشاء غرفة", systemImage: "plus")
            }
            if store.rooms.isEmpty {
                Text("تصاميمك المحفوظة تظهر هنا.").foregroundStyle(.secondary)
            }
            ForEach(store.rooms) { room in
                Button { selected = room } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(room.name).font(.headline)
                        Text("\(room.widthMeters.formatted()) × \(room.depthMeters.formatted()) م · \(room.placements.count) قطع")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .contextMenu {
                    Button { sharedRoom = room } label: {
                        Label("عرض على PICO", systemImage: "visionpro")
                    }
                }
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    Button { sharedRoom = room } label: {
                        Label("عرض على PICO", systemImage: "visionpro")
                    }.tint(CityWDesign.teal)
                }
                .swipeActions(allowsFullSwipe: false) {
                    Button("حذف", role: .destructive) { deletion = room }
                }
            }
        }
        .navigationTitle("غرفي")
        .sheet(item: $sharedRoom) { room in CityWRoomShare(room: room) }
        .sheet(item: $selected) { room in
            NavigationStack { CityWRoomEditor(draft: room, store: store) }
        }
        .confirmationDialog("حذف التصميم؟", isPresented: Binding(
            get: { deletion != nil },
            set: { if !$0 { deletion = nil } }
        ), presenting: deletion) { room in
            Button("حذف \(room.name)", role: .destructive) {
                do { try store.remove(id: room.id) } catch { deleteFailed = true }
                deletion = nil
            }
        }
        .alert("تعذّر حذف التصميم", isPresented: $deleteFailed) { Button("حسنًا", role: .cancel) {} }
    }
}

private struct CityWRoomEditor: View {
    @State var draft: CityWRoom
    @ObservedObject var store: CityWSavedRooms
    @Environment(\.dismiss) private var dismiss
    @State private var saveFailed = false
    @State private var selected: Int?
    @State private var perspective = true
    @State private var showDimensions = false
    @State private var showScan = false
    @State private var measurements: CityWRoom?
    @State private var scannedSize: [Double]?
    @State private var tool = "تحديد"
    @State private var trayCategory = "جميع المنتجات"
    @State private var undoHistory: [[CityWPlacement]] = []
    @State private var redoHistory: [[CityWPlacement]] = []

    init(draft: CityWRoom, store: CityWSavedRooms) {
        _draft = State(initialValue: draft)
        self.store = store
    }

    private var valid: Bool {
        !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (0.5...100).contains(draft.widthMeters) && (0.5...100).contains(draft.depthMeters)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("مصمم الغرف").font(.title.bold())
                        Button(draft.name) { measurements = draft; showDimensions = true }.font(.subheadline)
                    }
                    Spacer()
                    Image(systemName: "sofa").font(.title).padding(10)
                        .background(CityWDesign.teal.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                }
                Text("اسحب القطعة داخل المخطط لتحريكها").font(.caption).foregroundStyle(.secondary)
                HStack(alignment: .center, spacing: 8) {
                    VStack(spacing: 7) {
                        toolButton("تحديد", icon: "cursorarrow") { tool = "تحديد" }
                        toolButton("تحريك", icon: "arrow.up.and.down.and.arrow.left.and.right") { tool = "تحريك" }
                        toolButton("تدوير", icon: "rotate.right") { rotate() }
                            .disabled(selected == nil)
                        toolButton("حذف", icon: "trash") {
                            if let selected, draft.placements.indices.contains(selected) {
                                remember()
                                draft.placements.remove(at: selected)
                                self.selected = nil
                            }
                        }.disabled(selected == nil)
                    }
                    VStack(spacing: 4) {
                        Text("\(draft.widthMeters.formatted()) × \(draft.depthMeters.formatted()) م")
                            .font(.caption.monospacedDigit())
                        CityWRoomScene(room: draft, selected: selected, perspective: perspective,
                                       select: { selected = $0 }, drop: move, drag: drag)
                            .frame(height: 298)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                HStack {
                    Button { measurements = draft; showDimensions = true } label: { Label("المقاسات", systemImage: "ruler") }
                    if RoomCaptureSession.isSupported {
                        Button { showScan = true } label: { Label("مسح", systemImage: "viewfinder") }
                    }
                    Spacer()
                    Button { undo() } label: { Image(systemName: "arrow.uturn.backward") }
                        .disabled(undoHistory.isEmpty).accessibilityLabel("تراجع")
                    Button { redo() } label: { Image(systemName: "arrow.uturn.forward") }
                        .disabled(redoHistory.isEmpty).accessibilityLabel("إعادة")
                    Picker("نوع العرض", selection: $perspective) {
                        Text("2D").tag(false)
                        Text("3D").tag(true)
                    }.pickerStyle(.segmented).frame(width: 110)
                }
                Picker("القطع", selection: $trayCategory) {
                    Text("جميع المنتجات").tag("جميع المنتجات")
                    Text("غرف المعيشة").tag("غرف المعيشة")
                    Text("الطاولات").tag("الطاولات")
                }.pickerStyle(.segmented)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(CityWProduct.all.filter {
                            trayCategory == "جميع المنتجات" || $0.category == trayCategory
                        }) { product in
                            Button { insert(product) } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    CityWPhoto(name: product.photo).frame(width: 132, height: 76).clipped()
                                    Label(product.name, systemImage: "plus.circle").font(.caption)
                                        .lineLimit(2).padding(6)
                                }.frame(width: 132).background(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }.buttonStyle(.plain).disabled(!valid || !fits(product))
                        }
                    }
                }
                ForEach(CityWProduct.all.filter { product in
                    product.official && draft.placements.contains { $0.sku == product.id }
                }) { product in
                    let quantity = draft.placements.filter { $0.sku == product.id }.count
                    if let id = CityWStore.id(for: product) {
                        CityWAddToCart(id: id, quantity: quantity, title: "أضف " + product.name + " × " + String(quantity))
                            .buttonStyle(.bordered)
                    }
                }
            }.padding(14)
        }
        .background(CityWDesign.paper)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
        .safeAreaInset(edge: .bottom) {
            Button {
                do { try store.save(draft); dismiss() } catch { saveFailed = true }
            } label: {
                Label("حفظ التصميم", systemImage: "tray.and.arrow.down")
                    .frame(maxWidth: .infinity, minHeight: 36)
            }.buttonStyle(.borderedProminent).disabled(!valid).padding().background(.regularMaterial)
        }
        .alert("تعذّر حفظ التصميم", isPresented: $saveFailed) { Button("حسنًا", role: .cancel) {} }
        .sheet(isPresented: $showDimensions) {
            if let initial = measurements {
                CityWMeasurements(initial: initial) { updated in
                    draft = updated
                    undoHistory.removeAll()
                    redoHistory.removeAll()
                }
            }
        }
        .fullScreenCover(isPresented: $showScan, onDismiss: {
            guard let size = scannedSize else { return }
            var proposed = draft
            proposed.widthMeters = size[0]
            proposed.depthMeters = size[1]
            measurements = proposed
            scannedSize = nil
            showDimensions = true
        }) {
            CityWScanScreen { width, depth in
                scannedSize = [width, depth]
                showScan = false
            }
        }
    }

    private func toolButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.headline)
                Text(title).font(.caption2)
            }.frame(width: 54, height: 52)
                .foregroundStyle(tool == title ? .white : CityWDesign.teal)
                .background(tool == title ? CityWDesign.teal : .white, in: RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain)
    }

    private func fits(_ product: CityWProduct) -> Bool {
        product.width <= draft.widthMeters && product.depth <= draft.depthMeters
    }

    private func insert(_ product: CityWProduct) {
        remember()
        draft.placements.append(.init(sku: product.id, xMeters: 0, zMeters: 0, rotationDegrees: 0))
        selected = draft.placements.count - 1
        tool = "تحريك"
    }

    private func mutate(_ edit: (inout CityWPlacement) -> Void) {
        guard let selected, draft.placements.indices.contains(selected) else { return }
        remember()
        edit(&draft.placements[selected])
    }

    private func remember() {
        undoHistory.append(draft.placements)
        redoHistory.removeAll()
    }

    private func undo() {
        guard let previous = undoHistory.popLast() else { return }
        redoHistory.append(draft.placements)
        draft.placements = previous
        selected = nil
    }

    private func redo() {
        guard let next = redoHistory.popLast() else { return }
        undoHistory.append(draft.placements)
        draft.placements = next
        selected = nil
    }

    private func rotate() {
        guard let selected, draft.placements.indices.contains(selected) else { return }
        let item = draft.placements[selected]
        let width = draft.widthMeters
        let depth = draft.depthMeters
        guard let product = CityWProduct.product(item.sku) else { return }
        let degrees = (item.rotationDegrees + 15).truncatingRemainder(dividingBy: 360)
        let bounds = halfExtent(product, degrees: degrees)
        guard bounds.0 <= width / 2, bounds.1 <= depth / 2 else { return }
        mutate {
            $0.rotationDegrees = degrees
            let x = width / 2 - bounds.0
            let z = depth / 2 - bounds.1
            $0.xMeters = min(x, max(-x, $0.xMeters))
            $0.zMeters = min(z, max(-z, $0.zMeters))
        }
    }

    private func halfExtent(_ product: CityWProduct, degrees: Double) -> (Double, Double) {
        let angle = degrees * .pi / 180
        return ((abs(cos(angle)) * product.width + abs(sin(angle)) * product.depth) / 2,
                (abs(sin(angle)) * product.width + abs(cos(angle)) * product.depth) / 2)
    }

    private func drag(_ index: Int, _ x: Double, _ z: Double) {
        selected = index
        tool = "تحريك"
        relocate(x, z)
    }

    private func move(_ x: Double, _ z: Double) {
        guard tool == "تحريك" else { return }
        relocate(x, z)
    }

    private func relocate(_ x: Double, _ z: Double) {
        let width = draft.widthMeters
        let depth = draft.depthMeters
        mutate {
            guard let product = CityWProduct.product($0.sku) else { return }
            let (horizontal, vertical) = halfExtent(product, degrees: $0.rotationDegrees)
            let maxX = max(0, width / 2 - horizontal)
            let maxZ = max(0, depth / 2 - vertical)
            $0.xMeters = min(maxX, max(-maxX, x))
            $0.zMeters = min(maxZ, max(-maxZ, z))
        }
    }
}

private struct CityWMeasurements: View {
    @State private var room: CityWRoom
    @Environment(\.dismiss) private var dismiss
    let apply: (CityWRoom) -> Void

    init(initial: CityWRoom, apply: @escaping (CityWRoom) -> Void) {
        _room = State(initialValue: initial)
        self.apply = apply
    }

    private var piecesFit: Bool {
        CityWRoutePoint.fits(room.route ?? [], width: room.widthMeters, depth: room.depthMeters) &&
        room.placements.allSatisfy { placement in
            guard let product = CityWProduct.product(placement.sku) else { return true }
            let angle = placement.rotationDegrees * .pi / 180
            let width = abs(cos(angle)) * product.width + abs(sin(angle)) * product.depth
            let depth = abs(sin(angle)) * product.width + abs(cos(angle)) * product.depth
            return 2 * abs(placement.xMeters) + width <= room.widthMeters + 1e-9 &&
                   2 * abs(placement.zMeters) + depth <= room.depthMeters + 1e-9
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("اسم الغرفة", text: $room.name)
                TextField("عرض الغرفة (م)", value: $room.widthMeters, format: .number).keyboardType(.decimalPad)
                TextField("عمق الغرفة (م)", value: $room.depthMeters, format: .number).keyboardType(.decimalPad)
                Text("أدخل كل بُعد بالمتر، من ٠٫٥ إلى ١٠٠.").foregroundStyle(.secondary)
                if !piecesFit { Text("بعض القطع تتجاوز حدود الغرفة. كبّر المقاس أو ارجع وحرّك الأثاث.").foregroundStyle(.red) }
            }.navigationTitle("مقاسات الغرفة")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("تم") { apply(room); dismiss() }
                            .disabled(room.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                      !(0.5...100).contains(room.widthMeters) ||
                                      !(0.5...100).contains(room.depthMeters) || !piecesFit)
                    }
                }
        }
    }
}

private struct CityWRoomScene: UIViewRepresentable {
    let room: CityWRoom
    let selected: Int?
    let perspective: Bool
    let select: (Int) -> Void
    let drop: (Double, Double) -> Void
    let drag: (Int, Double, Double) -> Void

    func makeCoordinator() -> HitHandler { HitHandler(self) }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = UIColor(red: 0.92, green: 0.89, blue: 0.84, alpha: 1)
        view.autoenablesDefaultLighting = true
        view.antialiasingMode = .multisampling4X
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(HitHandler.tap(_:)))
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(HitHandler.pan(_:)))
        pan.delegate = context.coordinator
        pan.maximumNumberOfTouches = 1
        tap.require(toFail: pan)
        view.addGestureRecognizer(tap)
        view.addGestureRecognizer(pan)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.parent = self
        let scene = SCNScene()
        let width = min(100, max(0.5, room.widthMeters.isFinite ? room.widthMeters : 4.8))
        let depth = min(100, max(0.5, room.depthMeters.isFinite ? room.depthMeters : 3.6))
        let route = room.route ?? []
        for point in route {
            let marker = box(0.084, 0.035, 0.084, .systemTeal, 0.012)
            marker.position = SCNVector3(Float(point.x), 0.025, Float(point.z))
            scene.rootNode.addChildNode(marker)
        }
        for (a, b) in zip(route, route.dropFirst()) {
            let dx = b.x - a.x, dz = b.z - a.z
            let link = box(hypot(dx, dz), 0.015, 0.026, .systemTeal)
            link.position = SCNVector3(Float((a.x + b.x) / 2), 0.02, Float((a.z + b.z) / 2))
            link.eulerAngles.y = Float(atan2(-dz, dx))
            scene.rootNode.addChildNode(link)
        }
        let floor = box(width, 0.1, depth, UIColor(red: 0.67, green: 0.51, blue: 0.36, alpha: 1))
        floor.name = "floor"
        floor.position.y = -0.05
        scene.rootNode.addChildNode(floor)
        let wall = box(width, 0.38, 0.08, .darkGray)
        wall.position = SCNVector3(0, 0.19, -Float(depth / 2))
        scene.rootNode.addChildNode(wall)
        for (index, item) in room.placements.enumerated() {
            guard let product = CityWProduct.product(item.sku) else { continue }
            let group = SCNNode()
            group.name = "placement:\(index)"
            group.position = SCNVector3(Float(item.xMeters), 0, Float(item.zMeters))
            group.eulerAngles.y = Float(item.rotationDegrees * .pi / 180)
            for part in CityWFurniture.parts(product) {
                let color = index == selected ? part.color.withAlphaComponent(0.85) : part.color
                let node: SCNNode
                if part.cylinder {
                    let cylinder = SCNCylinder(radius: CGFloat(part.size.x / 2), height: CGFloat(part.size.y))
                    cylinder.firstMaterial?.diffuse.contents = color
                    node = SCNNode(geometry: cylinder)
                } else {
                    node = box(Double(part.size.x), Double(part.size.y), Double(part.size.z), color, Double(part.radius))
                }
                node.position = SCNVector3(part.center.x, part.center.y, part.center.z)
                group.addChildNode(node)
            }
            scene.rootNode.addChildNode(group)
        }
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = max(width, depth) * (perspective ? 1.68 : 1.58)
        camera.camera?.zFar = 500
        let span = Float(max(width, depth))
        camera.position = perspective ? SCNVector3(span * 0.58, span * 1.45, span * 0.9) : SCNVector3(0, span * 1.6, 0.001)
        camera.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(camera)
        view.scene = scene
        view.pointOfView = camera
    }

    private func box(_ w: Double, _ h: Double, _ d: Double, _ color: UIColor, _ rounding: Double = 0) -> SCNNode {
        let geometry = SCNBox(width: w, height: h, length: d, chamferRadius: rounding)
        geometry.firstMaterial?.diffuse.contents = color
        return SCNNode(geometry: geometry)
    }

    @MainActor final class HitHandler: NSObject, UIGestureRecognizerDelegate {
        var parent: CityWRoomScene
        private var moving: Int?

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let view = gestureRecognizer.view as? SCNView else { return false }
            moving = view.hitTest(gestureRecognizer.location(in: view), options: nil).first.flatMap { hit in
                guard let name = hit.node.parent?.name, name.hasPrefix("placement:") else { return nil }
                return Int(name.dropFirst("placement:".count))
            }
            return moving != nil
        }

        @objc func pan(_ gesture: UIPanGestureRecognizer) {
            guard let view = gesture.view as? SCNView, let moving else { return }
            if gesture.state == .began { parent.select(moving) }
            if gesture.state == .ended {
                let point = gesture.location(in: view)
                let near = view.unprojectPoint(SCNVector3(Float(point.x), Float(point.y), 0))
                let far = view.unprojectPoint(SCNVector3(Float(point.x), Float(point.y), 1))
                let delta = far.y - near.y
                guard abs(delta) > 0.00001 else { return }
                let t = -near.y / delta
                parent.drag(moving, Double(near.x + (far.x - near.x) * t),
                            Double(near.z + (far.z - near.z) * t))
            }
        }

        init(_ parent: CityWRoomScene) { self.parent = parent }
        @objc func tap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? SCNView else { return }
            for hit in view.hitTest(gesture.location(in: view), options: nil) {
                if let name = hit.node.parent?.name, name.hasPrefix("placement:"),
                   let index = Int(name.dropFirst("placement:".count)) {
                    parent.select(index)
                    return
                }
                if hit.node.name == "floor" {
                    parent.drop(Double(hit.worldCoordinates.x), Double(hit.worldCoordinates.z))
                    return
                }
            }
        }
    }
}
