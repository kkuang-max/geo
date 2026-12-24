import SceneKit
import SwiftUI

/// A 360° photo to look around in: drag to turn, pinch to zoom.
struct PanoramaView: UIViewRepresentable {
    let image: UIImage

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = UIColor(Color.navy)
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.cameraNode
        view.antialiasingMode = .none
        view.addGestureRecognizer(UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan)))
        view.addGestureRecognizer(UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinch)))
        view.isAccessibilityElement = true
        view.accessibilityLabel = "360 degree photo of the mystery location"
        view.accessibilityHint = "Drag to look around, pinch to zoom"
        context.coordinator.show(image)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) { context.coordinator.show(image) }

    final class Coordinator: NSObject {
        let scene = SCNScene()
        let cameraNode = SCNNode()
        private let sphere = SCNSphere(radius: 10)
        private var current: UIImage?
        private var yaw: Float = 0
        private var pitch: Float = 0
        private var startFOV: CGFloat = 75

        override init() {
            super.init()
            sphere.segmentCount = 96
            let camera = SCNCamera()
            camera.fieldOfView = 75
            camera.zNear = 0.1
            cameraNode.camera = camera
            scene.rootNode.addChildNode(cameraNode)
            scene.rootNode.addChildNode(SCNNode(geometry: sphere))
        }

        func show(_ image: UIImage) {
            guard image !== current, let material = sphere.firstMaterial else { return }
            current = image
            material.lightingModel = .constant
            material.cullMode = .front
            material.diffuse.contents = image
            // Seen from inside, the texture would be back to front.
            material.diffuse.contentsTransform = SCNMatrix4MakeScale(-1, 1, 1)
            material.diffuse.wrapS = .repeat
            yaw = 0
            pitch = 0
            aim()
        }

        private func aim() {
            pitch = min(1.45, max(-1.45, pitch))
            cameraNode.eulerAngles = SCNVector3(pitch, yaw, 0)
        }

        private var radiansPerPoint: Float {
            Float((cameraNode.camera?.fieldOfView ?? 75) * .pi / 180) / 700
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            if g.state == .began { cameraNode.removeAllActions() }
            let move = g.translation(in: g.view)
            g.setTranslation(.zero, in: g.view)
            yaw += Float(move.x) * radiansPerPoint
            pitch += Float(move.y) * radiansPerPoint
            aim()
            if g.state == .ended, !UIAccessibility.isReduceMotionEnabled { glide(g.velocity(in: g.view)) }
        }

        private func glide(_ velocity: CGPoint) {
            let y0 = yaw, p0 = pitch
            let dy = Float(velocity.x) * radiansPerPoint * 0.2, dp = Float(velocity.y) * radiansPerPoint * 0.2
            cameraNode.runAction(.customAction(duration: 0.6) { [weak self] _, t in
                let k = 1 - pow(1 - Float(t / 0.6), 3)
                DispatchQueue.main.async {
                    guard let self = self, self.cameraNode.hasActions else { return }
                    self.yaw = y0 + dy * k
                    self.pitch = p0 + dp * k
                    self.aim()
                }
            })
        }

        @objc func pinch(_ g: UIPinchGestureRecognizer) {
            if g.state == .began { startFOV = cameraNode.camera?.fieldOfView ?? 75 }
            cameraNode.camera?.fieldOfView = min(90, max(25, startFOV / g.scale))
        }
    }
}
