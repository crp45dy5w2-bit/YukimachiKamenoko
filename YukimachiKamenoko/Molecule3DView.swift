import SwiftUI
import SceneKit

/// 立体の分子モデル（球と棒）。ゆっくり回っていて、ドラッグで好きな向きに回せる。
struct Molecule3DView: NSViewRepresentable {
    let molecule: Molecule
    let key: String
    var night = false

    func makeNSView(context: Context) -> SCNView {
        let v = SCNView()
        v.backgroundColor = .clear
        v.allowsCameraControl = true
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 30
        v.isPlaying = true
        return v
    }

    func updateNSView(_ v: SCNView, context: Context) {
        let tag = key + (night ? "-night" : "-day")
        guard context.coordinator.shown != tag else { return }
        context.coordinator.shown = tag
        v.scene = Self.scene(molecule, night: night)
        v.pointOfView = v.scene?.rootNode.childNode(withName: "camera", recursively: false)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var shown = "" }

    // MARK: 組み立て

    private static func radius(_ el: String) -> CGFloat {
        switch el {
        case "H": 0.22
        case "C": 0.34
        case "N", "O", "F": 0.33
        case "S", "P", "Cl": 0.42
        case "Br": 0.46
        case "I": 0.52
        default: 0.38
        }
    }

    private static func color(_ el: String, night: Bool) -> NSColor {
        if el == "H" { return night ? NSColor(white: 0.92, alpha: 1) : NSColor(white: 0.97, alpha: 1) }
        if el == "C" { return night ? NSColor(red: 0.42, green: 0.46, blue: 0.56, alpha: 1) : NSColor(white: 0.34, alpha: 1) }
        if let c = StructureView.color(el, night: night) { return NSColor(c) }
        return NSColor(white: 0.6, alpha: 1)
    }

    static func scene(_ mol: Molecule, night: Bool) -> SCNScene {
        let scene = SCNScene()
        let model = SCNNode()
        let center = mol.atoms.map(\.position).reduce(.zero, +) / Double(mol.atoms.count)
        func v(_ p: SIMD3<Double>) -> SCNVector3 { SCNVector3(p.x - center.x, p.y - center.y, p.z - center.z) }

        var materials: [String: SCNMaterial] = [:]
        func material(_ el: String) -> SCNMaterial {
            if let m = materials[el] { return m }
            let m = SCNMaterial()
            m.lightingModel = .blinn
            m.diffuse.contents = color(el, night: night)
            m.specular.contents = NSColor(white: 0.35, alpha: 1)
            m.shininess = 0.3
            materials[el] = m
            return m
        }
        let stick = SCNMaterial()
        stick.lightingModel = .blinn
        stick.diffuse.contents = night ? NSColor(white: 0.70, alpha: 1) : NSColor(white: 0.78, alpha: 1)

        var spheres: [String: SCNSphere] = [:]
        var far = 1.0
        for a in mol.atoms {
            let s = spheres[a.element] ?? {
                let g = SCNSphere(radius: radius(a.element))
                g.segmentCount = 28
                g.firstMaterial = material(a.element)
                spheres[a.element] = g
                return g
            }()
            let n = SCNNode(geometry: s)
            n.position = v(a.position)
            model.addChildNode(n)
            far = max(far, simd_length(a.position - center))
        }
        for b in mol.bonds where b.a >= 0 && b.b >= 0 && b.a < mol.atoms.count && b.b < mol.atoms.count {
            let p = mol.atoms[b.a].position, q = mol.atoms[b.b].position
            let len = simd_distance(p, q)
            let c = SCNCylinder(radius: 0.085, height: len)
            c.radialSegmentCount = 12
            c.firstMaterial = stick
            let n = SCNNode(geometry: c)
            n.simdPosition = SIMD3<Float>(v((p + q) / 2))
            // 円柱は y 軸向きなので、結合の向きへ回す
            let d = simd_normalize(SIMD3<Float>(q - p))
            let up = SIMD3<Float>(0, 1, 0)
            let axis = simd_cross(up, d)
            let angle = acos(max(-1, min(1, simd_dot(up, d))))
            if simd_length(axis) > 1e-5 { n.simdOrientation = simd_quatf(angle: angle, axis: simd_normalize(axis)) }
            model.addChildNode(n)
        }
        model.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 40)))
        scene.rootNode.addChildNode(model)

        let camera = SCNCamera()
        camera.fieldOfView = 36
        camera.zFar = 500
        let camNode = SCNNode()
        camNode.name = "camera"
        camNode.camera = camera
        camNode.position = SCNVector3(0, 0, far * 3.3 + 2)
        scene.rootNode.addChildNode(camNode)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 850
        key.eulerAngles = SCNVector3(-0.6, 0.5, 0)
        scene.rootNode.addChildNode(key)
        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = night ? 420 : 520
        scene.rootNode.addChildNode(fill)
        return scene
    }
}

private extension SIMD3 where Scalar == Float {
    init(_ v: SCNVector3) { self.init(Float(v.x), Float(v.y), Float(v.z)) }
}
