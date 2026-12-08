import ARKit
import AVFoundation
import RoomPlan
import SwiftUI
import simd

struct CityWScanScreen: View {
    var session: ARSession? = nil
    var onFrame: ((CityWScannedFrame) -> Void)? = nil
    let apply: (Double, Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var permitted = false
    @State private var stop = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ZStack {
                if permitted {
                    CityWScanCapture(stop: stop, session: session) { result in
                        if let result {
                            onFrame?(result)
                            apply(result.width, result.depth)
                        } else { failed = true }
                    }.ignoresSafeArea(edges: .bottom)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("مسح الغرفة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { stop = true }.disabled(!permitted || stop)
                }
            }
            .alert("تعذّر استخدام المسح", isPresented: $failed) {
                Button("رجوع") { dismiss() }
            } message: {
                Text("تأكد من إذن الكاميرا ومسح الجدران الأربعة. إذا كانت الغرفة غير مستطيلة أو المسح ناقص، أدخل القياسات يدويًا لمساحة مستطيلة منها.")
            }
            .task {
                guard RoomCaptureSession.isSupported else { failed = true; return }
                let granted = await AVCaptureDevice.requestAccess(for: .video)
                guard !Task.isCancelled else { return }
                permitted = granted
                failed = !permitted
            }
        }
    }
}

private struct CityWScanCapture: UIViewRepresentable {
    let stop: Bool
    let session: ARSession?
    let complete: (CityWScannedFrame?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(complete: complete) }
    func makeUIView(context: Context) -> RoomCaptureView {
        let view = session.map { RoomCaptureView(frame: .zero, arSession: $0) } ?? RoomCaptureView(frame: .zero)
        view.delegate = context.coordinator
        view.captureSession.run(configuration: .init())
        return view
    }
    func updateUIView(_ view: RoomCaptureView, context: Context) {
        if stop && !context.coordinator.stopped {
            context.coordinator.stopped = true
            view.captureSession.stop(pauseARSession: session == nil)
        }
    }
    static func dismantleUIView(_ view: RoomCaptureView, coordinator: Coordinator) {
        view.delegate = nil
        if !coordinator.stopped { view.captureSession.stop() }
    }

    @objc(CityWRoomCaptureCoordinator)
    final class Coordinator: NSObject, RoomCaptureViewDelegate {
        let complete: (CityWScannedFrame?) -> Void
        var stopped = false
        init(complete: @escaping (CityWScannedFrame?) -> Void) { self.complete = complete }

        // Each capture needs a live completion closure supplied by its SwiftUI view.
        required init?(coder: NSCoder) { return nil }
        func encode(with coder: NSCoder) {}

        func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
            if error != nil { DispatchQueue.main.async { self.complete(nil) }; return false }
            return true
        }

        func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
            let estimate = error == nil ? Self.frame(processedResult) : nil
            DispatchQueue.main.async { self.complete(estimate) }
        }

        static func frame(_ room: CapturedRoom) -> CityWScannedFrame? {
            let walls = room.walls.map { wall in
                let origin = wall.transform.columns.3
                let direction = wall.transform.columns.0
                let center = SIMD2(Double(origin.x), Double(origin.z))
                let extent = SIMD2(Double(direction.x), Double(direction.z)) * Double(wall.dimensions.x) / 2
                return CityWWallSegment(start: center - extent, end: center + extent)
            }
            return CityWRoomGeometry.scannedFrame(walls)
        }
    }
}
