import ARKit
import SceneKit
import SwiftUI

struct CityWProductExperience: View {
    let product: CityWProduct
    @State private var showPreview = false
    @State private var showAR = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("عاينها قبل لا تشتري").font(.headline)
            HStack {
                dimension("العرض", product.width)
                dimension("العمق", product.depth)
                dimension("الارتفاع", product.height)
            }
            Button { showPreview = true } label: {
                Label("معاينة 360°", systemImage: "cube")
                    .frame(maxWidth: .infinity, minHeight: 40)
            }.buttonStyle(.bordered)
            if ARWorldTrackingConfiguration.isSupported {
                Button { showAR = true } label: {
                    Label("شوفها في غرفتك", systemImage: "arkit")
                        .frame(maxWidth: .infinity, minHeight: 40)
                }.buttonStyle(.borderedProminent)
            }
            Text(product.id == "7_30_629-CENTER" ? "المعاينة لطاولة الوسط فقط من الطقم." : "مجسّم تقريبي بالمقاسات المنشورة.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding(14).background(.white, in: RoundedRectangle(cornerRadius: 14))
        .sheet(isPresented: $showPreview) { CityWStudioPreview(product: product) }
        .fullScreenCover(isPresented: $showAR) { CityWARScreen(product: product) }
    }

    private func dimension(_ label: String, _ meters: Double) -> some View {
        VStack(spacing: 4) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text("\(Int((meters * 100).rounded())) سم").font(.subheadline.bold())
        }.frame(maxWidth: .infinity)
         .padding(.vertical, 9)
         .background(CityWDesign.paper, in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct CityWStudioPreview: View {
    let product: CityWProduct
    @Environment(\.dismiss) private var dismiss
    @State private var reset = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                CityWStudioScene(product: product).id(reset)
                    .accessibilityLabel("مجسّم \(product.name)")
                Text("اسحب لتدوير المجسّم. استخدم إصبعين للتقريب.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.bottom, 12)
            }
            .background(CityWDesign.paper)
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle(product.name)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("تم") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("إعادة العرض", systemImage: "arrow.counterclockwise") { reset += 1 }
                }
            }
        }
    }
}

private struct CityWStudioScene: UIViewRepresentable {
    let product: CityWProduct

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        let scene = SCNScene()
        view.scene = scene
        view.backgroundColor = UIColor(red: 0.97, green: 0.95, blue: 0.91, alpha: 1)
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = true
        view.antialiasingMode = .multisampling4X
        let furniture = SCNNode()
        for part in CityWFurniture.parts(product) {
            let geometry: SCNGeometry
            if part.cylinder {
                geometry = SCNCylinder(radius: CGFloat(part.size.x / 2), height: CGFloat(part.size.y))
            } else {
                geometry = SCNBox(width: CGFloat(part.size.x), height: CGFloat(part.size.y),
                                  length: CGFloat(part.size.z), chamferRadius: CGFloat(part.radius))
            }
            geometry.firstMaterial?.diffuse.contents = part.color
            geometry.firstMaterial?.roughness.contents = 0.8
            let node = SCNNode(geometry: geometry)
            node.position = SCNVector3(part.center.x, part.center.y - Float(product.height / 2), part.center.z)
            furniture.addChildNode(node)
        }
        scene.rootNode.addChildNode(furniture)
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 43
        let span = Float(max(product.width, product.depth, product.height))
        camera.position = SCNVector3(span * 1.15, span * 0.74, span * 1.74)
        camera.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(camera)
        view.pointOfView = camera
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {}
}
