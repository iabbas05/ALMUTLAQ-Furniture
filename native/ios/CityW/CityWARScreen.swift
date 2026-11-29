import ARKit
import AVFoundation
import RealityKit
import SwiftUI

struct CityWARScreen: View {
    let product: CityWProduct
    @Environment(\.dismiss) private var dismiss
    @State private var permitted = false
    @State private var unavailable = false
    @State private var placed = false
    @State private var rotation: Float = 0
    @State private var reset = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if permitted {
                CityWARCamera(product: product, rotation: rotation, reset: reset, placed: $placed)
                    .ignoresSafeArea()
            } else if unavailable {
                VStack(spacing: 12) {
                    Image(systemName: "camera.slash").font(.largeTitle)
                    Text("تجربة الكاميرا تحتاج جهازًا يدعم الواقع المعزز وإذن الكاميرا.")
                        .multilineTextAlignment(.center)
                }.foregroundStyle(.white).padding()
            } else {
                ProgressView().tint(.white)
            }
            VStack {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }.accessibilityLabel("إغلاق")
                    Spacer()
                    Text("عرض في الواقع المعزز").font(.headline).padding(12)
                }.background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                Spacer()
                if permitted {
                    VStack(spacing: 12) {
                        Text(placed ? product.name : "حرّك الكاميرا، ثم اضغط على الأرض لوضع القطعة")
                            .font(.subheadline.bold()).multilineTextAlignment(.center)
                        HStack {
                            Button { rotation += .pi / 8 } label: { Label("تدوير", systemImage: "rotate.right") }
                            Button { reset += 1 } label: { Label("إعادة الوضع", systemImage: "scope") }
                        }.buttonStyle(.bordered).disabled(!placed)
                    }.padding(14).frame(maxWidth: .infinity)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                }
            }.padding()
        }
        .task {
            guard ARWorldTrackingConfiguration.isSupported else { unavailable = true; return }
            permitted = await AVCaptureDevice.requestAccess(for: .video)
            unavailable = !permitted
        }
    }
}

private struct CityWARCamera: UIViewRepresentable {
    let product: CityWProduct
    let rotation: Float
    let reset: Int
    @Binding var placed: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = .horizontal
        view.session.run(config)
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator,
                                                         action: #selector(Coordinator.place(_:))))
        return view
    }

    func updateUIView(_ view: ARView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        if coordinator.lastReset != reset {
            coordinator.lastReset = reset
            if let old = coordinator.anchor { view.scene.removeAnchor(old) }
            coordinator.anchor = nil
            coordinator.model = nil
            Task { @MainActor in placed = false }
        }
        coordinator.model?.orientation = simd_quatf(angle: rotation, axis: [0, 1, 0])
    }

    static func dismantleUIView(_ view: ARView, coordinator: Coordinator) { view.session.pause() }

    @MainActor final class Coordinator: NSObject {
        var parent: CityWARCamera
        var lastReset = 0
        var anchor: AnchorEntity?
        var model: Entity?
        init(_ parent: CityWARCamera) { self.parent = parent }

        @objc func place(_ tap: UITapGestureRecognizer) {
            guard let view = tap.view as? ARView,
                  let hit = view.raycast(from: tap.location(in: view),
                                         allowing: .existingPlaneGeometry, alignment: .horizontal).first
            else { return }
            if let anchor { view.scene.removeAnchor(anchor) }
            let t = hit.worldTransform.columns.3
            let next = AnchorEntity(world: SIMD3<Float>(t.x, t.y, t.z))
            let root = Entity()
            let product = parent.product
            for part in CityWFurniture.parts(product) {
                let shape = MeshResource.generateBox(size: part.size, cornerRadius: part.radius)
                let object = ModelEntity(mesh: shape, materials: [SimpleMaterial(color: part.color, isMetallic: false)])
                object.position = part.center
                root.addChild(object)
            }
            root.orientation = simd_quatf(angle: parent.rotation, axis: [0, 1, 0])
            next.addChild(root)
            view.scene.addAnchor(next)
            anchor = next
            model = root
            parent.placed = true
        }
    }
}

enum CityWFurniture {
    struct Part {
        var size: SIMD3<Float>
        var center: SIMD3<Float>
        var color: UIColor
        var radius: Float
    }

    static func parts(_ product: CityWProduct) -> [Part] {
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
