import SwiftUI
import RealityKit

struct RunnerStage: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    var preview: RunnerReward? = nil
    var controls = true
    @State private var moving = true
    @State private var angle = -0.45
    @State private var visible = false

    private var loadout: RunnerVault {
        var vault = store.runnerVault
        if let preview {
            vault.equipped[preview.slot.rawValue] = preview.id
            if !vault.earned.contains(preview.id) { vault.earned.append(preview.id) }
        }
        return vault
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            RunnerSceneView(vault: loadout, running: moving && !reduceMotion && visible && scenePhase == .active,
                            angle: Float(angle))
                .accessibilityHidden(true)
            if controls { stageControls }
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(preview.map { "Runner preview wearing \($0.name)" } ?? "Your equipped runner")
    }

    private var stageControls: some View {
        HStack(spacing: 18) {
            if !reduceMotion {
                Button { moving.toggle() } label: {
                    Label(moving ? "Pause" : "Run", systemImage: moving ? "pause" : "play.fill")
                        .font(.caption.weight(.medium)).frame(minWidth: 70, minHeight: 44)
                }.accessibilityLabel(moving ? "Pause runner animation" : "Animate runner")
            } else {
                Text("Motion reduced").font(.caption).foregroundStyle(.secondary)
            }
            Rectangle().fill(.primary.opacity(0.12)).frame(width: 1, height: 14)
            Button { angle += .pi / 3 } label: {
                Label("Rotate", systemImage: "rotate.3d").font(.caption.weight(.medium)).frame(minHeight: 44)
            }.accessibilityLabel("Rotate runner sixty degrees")
        }
        .foregroundStyle(.secondary).padding(.horizontal, 16)
        .background(.ultraThinMaterial, in: Capsule()).padding(.bottom, 2)
    }
}

private struct RunnerSceneView: UIViewRepresentable {
    let vault: RunnerVault
    let running: Bool
    let angle: Float

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        view.environment.background = .color(.clear)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.renderOptions = [.disableMotionBlur, .disableDepthOfField, .disableCameraGrain]
        context.coordinator.install(in: view)
        return view
    }
    func updateUIView(_ view: ARView, context: Context) {
        context.coordinator.configure(vault: vault, running: running, angle: angle)
    }
    static func dismantleUIView(_ view: ARView, coordinator: Coordinator) {
        coordinator.stop()
        view.scene.anchors.removeAll()
    }

    @MainActor final class Coordinator: NSObject {
        private let anchor = AnchorEntity(world: .zero)
        private let turntable = Entity()
        private var avatar: RunnerAvatar?
        private var lastVault: RunnerVault?
        private var displayLink: CADisplayLink?
        private var running = false
        private var phase = 0.17
        private var lastTime: CFTimeInterval = 0
        private var yaw: Float = -0.45
        private var targetYaw: Float = -0.45

        func install(in view: ARView) {
            let camera = PerspectiveCamera()
            camera.camera.fieldOfViewInDegrees = 38
            camera.look(at: [0, 1.0, 0], from: [0.25, 1.38, 3.65], relativeTo: nil)
            anchor.addChild(camera)
            let key = DirectionalLight()
            key.light.intensity = 2400
            key.light.color = UIColor(white: 1, alpha: 1)
            key.look(at: [0, 1, 0], from: [-2, 4, 4], relativeTo: nil)
            anchor.addChild(key)
            let rim = PointLight()
            rim.light.intensity = 1000
            rim.light.color = UIColor(red: 0.72, green: 0.83, blue: 1, alpha: 1)
            rim.light.attenuationRadius = 8
            rim.position = [1.3, 2.1, -1.4]
            anchor.addChild(rim)
            let fill = PointLight()
            fill.light.intensity = 550
            fill.light.attenuationRadius = 7
            fill.position = [-1.5, 1.2, 2.3]
            anchor.addChild(fill)
            anchor.addChild(turntable)
            view.scene.addAnchor(anchor)
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            link.preferredFramesPerSecond = 30
            link.add(to: .main, forMode: .common)
            displayLink = link
        }

        func configure(vault: RunnerVault, running: Bool, angle: Float) {
            if lastVault?.equipped != vault.equipped || avatar == nil {
                avatar?.root.removeFromParent()
                let newAvatar = RunnerAvatar(vault: vault)
                turntable.addChild(newAvatar.root)
                avatar = newAvatar
                lastVault = vault
            }
            self.running = running
            targetYaw = angle
            if !running {
                avatar?.pose(time: phase, moving: false)
                yaw = angle
                turntable.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0])
            }
            displayLink?.isPaused = !running
            lastTime = 0
        }

        @objc private func tick(_ link: CADisplayLink) {
            let delta = lastTime == 0 ? 1.0 / 30 : min(0.06, link.timestamp - lastTime)
            lastTime = link.timestamp
            if running { phase += delta }
            yaw += (targetYaw - yaw) * 0.12
            turntable.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0])
            avatar?.pose(time: phase, moving: running)
        }
        func stop() {
            displayLink?.invalidate()
            displayLink = nil
        }
    }
}
