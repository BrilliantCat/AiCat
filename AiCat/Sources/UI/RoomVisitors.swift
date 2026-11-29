import SceneKit
import UIKit

/// Room props are built once. The mouse moves on the same floor as the kitten.
@MainActor
final class RoomVisitors {
    let mouse = SCNNode()
    let burrow = SIMD3<Float>(2.46, 0, -2.935)
    static let poufX: Float = -3.36
    static let planterX: Float = 3.44
    private let root: SCNNode
    private var tail: SCNNode?
    private var elapsed: Float = 0
    private var lastPoint = SIMD3<Float>.zero
    private var path: [SIMD3<Float>] = []
    private static let handsX: Float = 0.30
    let captionAnchor = SIMD3<Float>(RoomVisitors.handsX, 4.12, -2.92)

    init(scene: SCNScene) {
        root = scene.rootNode
        // Both originals sit above the curtain rail (Y = 3.76).
        let prints: [(String, Float, CGFloat, CGFloat)] = [
            ("MonaLisa", -1.63, 0.61, 0.92), ("CreationOfAdam", Self.handsX, 1.67, 0.78)
        ]
        for (art, x, width, height) in prints {
            let frame = SCNBox(width: width + 0.10, height: height + 0.10, length: 0.07, chamferRadius: 0.014)
            frame.firstMaterial?.diffuse.contents = UIColor.brown
            let node = SCNNode(geometry: frame)
            node.name = "GalleryFrame"
            node.simdPosition = [x, 4.34, -3.025]
            root.addChildNode(node)
            if let url = Bundle.main.url(forResource: art, withExtension: "jpg", subdirectory: "LivingRoom") {
                let canvas = SCNPlane(width: width, height: height)
                canvas.firstMaterial?.diffuse.contents = UIImage(contentsOfFile: url.path)
                canvas.firstMaterial?.lightingModel = .constant
                let printNode = SCNNode(geometry: canvas)
                printNode.name = "GalleryFrame"
                printNode.position.z = 0.04
                node.addChildNode(printNode)
            }
        }
        func oval(_ parent: SCNNode, _ at: SIMD3<Float>, _ scale: SIMD3<Float>, _ color: UIColor) -> SCNNode {
            let mesh = SCNSphere(radius: 1)
            mesh.segmentCount = 12
            mesh.firstMaterial?.diffuse.contents = color
            let node = SCNNode(geometry: mesh)
            node.simdPosition = at
            node.simdScale = scale
            parent.addChildNode(node)
            return node
        }
        // The arch stands proud of the skirting so the entrance can be seen and tapped.
        for rim in [true, false] {
            let radius: CGFloat = rim ? 0.176 : 0.143
            let shape = UIBezierPath()
            shape.flatness = 0.004
            shape.move(to: CGPoint(x: -radius, y: 0))
            shape.addArc(withCenter: CGPoint(x: 0, y: 0.07), radius: radius,
                         startAngle: .pi, endAngle: 0, clockwise: false)
            shape.addLine(to: CGPoint(x: radius, y: 0))
            shape.close()
            let arch = SCNShape(path: shape, extrusionDepth: 0.008)
            arch.firstMaterial?.diffuse.contents = rim ? UIColor.brown : UIColor(white: 0.065, alpha: 1)
            let door = SCNNode(geometry: arch)
            door.name = "MouseDoor"
            door.simdPosition = burrow + SIMD3(0,0,rim ? 0 : 0.012)
            root.addChildNode(door)
        }
        root.addChildNode(mouse)
        mouse.isHidden = true
        let fur = UIColor.systemGray
        _ = oval(mouse,[0,0.075,0],[0.075,0.072,0.14],fur)
        _ = oval(mouse,[0,0.092,0.115],[0.058,0.054,0.074],fur)
        for side: Float in [-1,1] {
            _ = oval(mouse,[side*0.044,0.15,0.10],[0.029,0.036,0.014],.systemPink)
            _ = oval(mouse,[side*0.04,0.105,0.16],[0.009,0.010,0.009],.black)
        }
        tail = oval(mouse,[0,0.035,-0.19],[0.012,0.012,0.10],.systemPink)
    }

    func start() {
        elapsed = 0
        lastPoint = burrow
        let offset = Float.random(in: -0.28...0.28)
        path = [burrow,[burrow.x,0,-0.85],[1.1,0,0.8+offset],[-1.7,0,0.1],[-2.25,0,1.1],
                [0.4,0,1.6+offset],[burrow.x,0,-0.85],burrow]
        mouse.simdPosition = burrow
        mouse.isHidden = false
    }

    func advance(_ dt: Float, chasedBy cat: SIMD3<Float>) -> SIMD3<Float>? {
        let separation = simd_distance(SIMD2(cat.x,cat.z), SIMD2(lastPoint.x,lastPoint.z))
        elapsed += dt * (separation < 0.7 ? 1.45 : 0.92)
        tail?.eulerAngles.y = 0.25 * sin(elapsed * 16)
        let segment = Int(elapsed / 1.15)
        guard segment + 1 < path.count else { mouse.isHidden = true; return nil }
        let t = elapsed / 1.15 - Float(segment)
        let next = path[segment] + (path[segment+1]-path[segment]) * t
        let delta = next - lastPoint
        if abs(delta.x) + abs(delta.z) > 0.0001 { mouse.eulerAngles.y = atan2(delta.x,delta.z) }
        mouse.simdPosition = next + SIMD3(0,0.012*abs(sin(elapsed*20)),0)
        lastPoint = next
        return next
    }
}
