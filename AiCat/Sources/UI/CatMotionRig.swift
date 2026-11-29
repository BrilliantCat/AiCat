import SceneKit
import simd
import UIKit

enum CatMotion: String, CaseIterable {
    case idle, walk, trot, gallop, pounce, scratch, purr, play, sleep, eat, groom, think, talk, pushUp, squat, plank, yoga, stretch, curl, scan, computer, breath, shoulders

    static func gait(speed: Float) -> CatMotion {
        if speed >= 2.1 { return .gallop }
        return speed >= 0.82 ? .trot : .walk
    }

    var strideSpeed: Float? {
        switch self {
        case .walk: return 0.58
        case .trot: return 1.38
        case .gallop: return 3.05
        default: return nil
        }
    }

    var isExercise: Bool {
        switch self {
        case .pushUp, .squat, .plank, .yoga, .stretch, .curl, .breath, .shoulders: return true
        default: return false
        }
    }
}

final class CatMotionRig {
    private let model: CatBodyMesh.Description
    private let bones: [SCNNode]
    private let rest: [SIMD3<Float>]
    private var rotations: [simd_quatf]
    private var previous: [simd_quatf]
    private var rootOffset = SIMD3<Float>.zero
    private var previousRoot = SIMD3<Float>.zero
    private var eyes: Float = 1
    private var previousEyes: Float = 1
    private var elapsed: Float = 0
    private var blendTime: Float = 0
    private var blinkClock: Float = 0
    private var motion: CatMotion = .idle
    private var props: [CatMotion: SCNNode] = [:]
    private let headIndex: Int
    private let chestIndex: Int
    private var turnLean: Float = 0
    private let eyeIndices: [Int]
    private let ribcage = SCNNode()
    private let tailIndices: [Int]
    private var breathingPhase: Float = 0
    private var previousHeading: Float?
    private var tailLag: [Float]
    var gaze = SIMD2<Float>.zero
    private var toyGaze = SIMD2<Float>.zero

    init?(cat: SCNNode, includeClothes: Bool = true) {
        guard let asset = CatBodyMesh.asset,
              let head = asset.description.bones.firstIndex(of: "head"),
              let chest = asset.description.bones.firstIndex(of: "chest") else { return nil }
        model = asset.description
        headIndex = head
        chestIndex = chest
        eyeIndices = model.bones.indices.filter { asset.description.bones[$0].hasPrefix("eye") }
        tailIndices = model.bones.indices.filter { asset.description.bones[$0].hasPrefix("tail") }
        tailLag = Array(repeating: 0, count: tailIndices.count)
        let origins = model.origins.map { SIMD3<Float>($0[0], $0[1], $0[2]) }
        let nodes = model.bones.map { name -> SCNNode in
            let bone = SCNNode()
            bone.name = name
            return bone
        }
        var offsets = origins
        for i in nodes.indices {
            let p = model.parents[i]
            if p >= 0 { offsets[i] -= origins[p] }
            nodes[i].simdPosition = offsets[i]
            (p < 0 ? cat : nodes[p]).addChildNode(nodes[i])
        }
        bones = nodes
        rest = offsets
        rotations = Array(repeating: simd_quatf(real: 1, imag: .zero), count: nodes.count)
        previous = rotations
        let inverseBind = origins.map { origin -> NSValue in
            NSValue(scnMatrix4: SCNMatrix4MakeTranslation(-origin.x, -origin.y, -origin.z))
        }
        // Inflate only the chest's weighted vertices. Neck, shoulders and planted
        // feet keep their authored transforms; clothes use the same skin palette.
        ribcage.name = "RibcageSurface"
        nodes[chest].addChildNode(ribcage)
        var skinBones = nodes
        skinBones[chest] = ribcage
        let skin = SCNSkinner(baseGeometry: asset.geometry, bones: skinBones, boneInverseBindTransforms: inverseBind,
                              boneWeights: asset.weights, boneIndices: asset.indices)
        skin.skeleton = nodes[0]
        let surface = SCNNode(geometry: asset.geometry)
        surface.name = "BritishKittenSkin"
        surface.skinner = skin
        cat.addChildNode(surface)
        for (item, fabric) in (includeClothes ? CatClothing.assets : [:]) {
            let node = SCNNode(geometry: fabric.geometry)
            node.name = item.rawValue
            node.isHidden = true
            node.skinner = SCNSkinner(baseGeometry: fabric.geometry, bones: skinBones, boneInverseBindTransforms: inverseBind,
                                       boneWeights: fabric.weights, boneIndices: fabric.indices)
            node.skinner?.skeleton = nodes[0]
            cat.addChildNode(node)
        }
        installProps(in: cat)
        set(.idle, reduced: true)
    }

    private func installProps(in cat: SCNNode) {
        func prop(_ mesh: SCNGeometry, _ color: UIColor, _ p: SIMD3<Float>, _ parent: SCNNode) -> SCNNode {
            let mat = SCNMaterial()
            mat.diffuse.contents = color
            mesh.firstMaterial = mat
            let node = SCNNode(geometry: mesh)
            node.simdPosition = p
            parent.addChildNode(node)
            return node
        }
        let glaze = UIColor(red: 0.43, green: 0.59, blue: 0.55, alpha: 1)
        let bowl = prop(SCNCylinder(radius: 0.19, height: 0.036), glaze, [0,0.021,0.78], cat)
        _ = prop(SCNTorus(ringRadius: 0.172, pipeRadius: 0.022), glaze, [0,0.027,0], bowl)
        for i in 0..<8 {
            let a = Float(i) * 2.4
            let kibble = prop(SCNSphere(radius: 0.034), .brown, [cos(a)*0.071,0.037,sin(a)*0.071], bowl)
            kibble.simdScale.y = 0.55
        }
        let base = prop(SCNBox(width: 0.65, height: 0.045, length: 0.43, chamferRadius: 0.015), .brown, [0,0.189,0.67], cat)
        for x: Float in [-0.26,0.26] {
            for z: Float in [-0.155,0.155] {
                _ = prop(SCNCylinder(radius: 0.021, height: 0.17), .brown, [x,-0.105,z], base)
            }
        }
        let laptop = prop(SCNBox(width: 0.54, height: 0.025, length: 0.35, chamferRadius: 0.014), .darkGray, [0,0.036,0], base)
        let keyboard = SCNPlane(width: 0.45, height: 0.19)
        let keys = prop(keyboard, .darkGray, [0,0.014,-0.01], laptop)
        keys.eulerAngles.x = -.pi/2
        keyboard.firstMaterial?.diffuse.contents = Self.keyboardTexture
        let lid = prop(SCNBox(width: 0.54, height: 0.31, length: 0.022, chamferRadius: 0.012), .darkGray, [0,0.15,0.17], laptop)
        lid.eulerAngles.x = 0.15
        _ = prop(SCNPlane(width: 0.49,height: 0.265), .systemIndigo, [0,0,-0.015], lid)
        lid.childNodes.last?.eulerAngles.y = .pi
        let scanner = prop(SCNTorus(ringRadius: 0.44, pipeRadius: 0.008), .systemMint, [0,0.18,0], cat)
        props = [.eat: bowl, .computer: base, .scan: scanner]
        for prop in props.values { prop.isHidden = true }
    }

    private static let keyboardTexture: UIImage = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 144, height: 60), format: format).image { context in
            UIColor.darkGray.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 144, height: 60))
            UIColor(white: 0.16, alpha: 1).setFill()
            for row in 0..<4 {
                for col in 0..<12 {
                    context.fill(CGRect(x: CGFloat(1 + col * 12), y: CGFloat(1 + row * 15), width: 10, height: 12))
                }
            }
        }
    }()

    func set(_ next: CatMotion, reduced: Bool) {
        if next != motion {
            previous = rotations
            previousRoot = rootOffset
            previousEyes = eyes
            if next.strideSpeed != nil, motion.strideSpeed != nil,
               let old = model.clips[motion.rawValue], let new = model.clips[next.rawValue] {
                elapsed = elapsed.truncatingRemainder(dividingBy: old.seconds) * new.seconds / old.seconds
            } else { elapsed = 0 }
            blendTime = 0
            motion = next
            for (key, prop) in props { prop.isHidden = key != next }
        }
        if reduced {
            toyGaze = .zero
            previousHeading = nil
            turnLean = 0
            for i in tailLag.indices { tailLag[i] = 0 }
            breathingPhase = 0
            ribcage.simdScale = [1,1,1]
            elapsed = model.clips[next.rawValue]?.entry?.seconds ?? 0
            blendTime = 0.36
            render(time: elapsed, blend: 1, blink: 1)
        }
    }

    func advance(by dt: Float, strideRate: Float = 1, breathPhase: Float? = nil, leapPhase: Float? = nil,
                 toyDirection: SIMD2<Float>? = nil, heading: Float? = nil) {
        toyGaze += ((toyDirection ?? .zero) - toyGaze) * (1 - exp(-8 * dt))
        var turnRate: Float = 0
        if let heading, let previousHeading, dt > 0 {
            let delta = heading - previousHeading
            turnRate = atan2(sin(delta), cos(delta)) / dt
        }
        previousHeading = heading
        // Bank with the moving shoulders, then settle as the turn opens up.
        let pace = (motion.strideSpeed ?? 0) * strideRate
        let targetLean = min(0.10, max(-0.10, -0.024 * pace * turnRate))
        turnLean += (targetLean - turnLean) * (1 - exp(-7 * dt))
        var bend = motion == .sleep || motion == .curl ? 0 : min(0.14, max(-0.14, -0.048 * turnRate))
        let follow = 1 - exp(-16 * dt)
        for i in tailLag.indices {
            tailLag[i] += (bend - tailLag[i]) * follow
            bend = tailLag[i]
        }
        if let strideSpeed = motion.strideSpeed {
            let pivotRate = min(1, abs(turnRate) * 0.25 / strideSpeed)
            elapsed += dt * max(strideRate, pivotRate)
        } else { elapsed += dt }
        if motion == .breath, let breathPhase, let clip = model.clips[motion.rawValue] {
            elapsed = clip.seconds * breathPhase
        }
        if motion == .pounce, let leapPhase { elapsed = leapPhase * (model.clips["pounce"]?.seconds ?? 0.46) }
        let cycle: Float
        switch motion {
        case .gallop, .pounce: cycle = 1.45
        case .walk, .trot, .play, .scratch: cycle = 2.25
        case .sleep, .curl: cycle = 4.2
        default: cycle = 3.4
        }
        breathingPhase = (breathingPhase + dt / cycle).truncatingRemainder(dividingBy: 1)
        let breath = motion == .breath ? (breathPhase ?? elapsed / (model.clips["breath"]?.seconds ?? 4)) : breathingPhase
        let inhale = (1 - cos(2 * Float.pi * breath)) * 0.5
        ribcage.simdScale = [1 + 0.085 * inhale, 1 + 0.053 * inhale, 1]
        blendTime += motion == .pounce ? dt * 3 : motion.strideSpeed != nil ? dt * 2 : dt
        blinkClock = (blinkClock + dt).truncatingRemainder(dividingBy: 4.3)
        let blink = min(1, max(0.06, abs(blinkClock - 3.86) / 0.09))
        let blend = min(1, blendTime / 0.36)
        render(time: elapsed, blend: blend * blend * (3 - 2 * blend), blink: blink)
    }

    private func render(time: Float, blend: Float, blink: Float) {
        guard let clip = model.clips[motion.rawValue] else { return }
        let frames: [[Float]]
        let at: Float
        if let entry = clip.entry, time < entry.seconds {
            frames = entry.frames
            at = time / entry.seconds * Float(frames.count - 1)
        } else {
            frames = clip.frames
            let loopTime = time - (clip.entry?.seconds ?? 0)
            at = loopTime.truncatingRemainder(dividingBy: clip.seconds) / clip.seconds * Float(frames.count)
        }
        let index = Int(at) % frames.count
        let fraction = at - floor(at)
        let a = frames[index], b = frames[(index + 1) % frames.count]
        func sample(_ k: Int) -> Float { a[k] + (b[k] - a[k]) * fraction }
        rootOffset = previousRoot + (SIMD3<Float>(sample(0), sample(1), sample(2)) - previousRoot) * blend
        bones[0].simdPosition = rest[0] + rootOffset
        eyes = previousEyes + (sample(3) - previousEyes) * blend
        let openness = min(eyes, blink)
        for i in bones.indices {
            let k = 4 + i * 4
            func rotation(_ frame: [Float]) -> simd_quatf {
                simd_quatf(vector: SIMD4<Float>(frame[k],frame[k+1],frame[k+2],frame[k+3]))
            }
            // Adjacent baked samples are close; use shortest-arc normalized lerp.
            let from = rotation(a).vector, to = rotation(b).vector
            let nearest = simd_dot(from, to) < 0 ? -to : to
            let target = simd_quatf(vector: simd_normalize(from + (nearest - from) * fraction))
            rotations[i] = blend >= 1 ? target : simd_slerp(previous[i], target, blend)
            bones[i].simdOrientation = rotations[i]
        }
        bones[chestIndex].simdOrientation = rotations[chestIndex] * simd_quatf(angle: turnLean, axis: [0,0,1])
        if motion != .sleep {
            let yaw = simd_quatf(angle: gaze.x * 0.30 + toyGaze.x, axis: [0,1,0])
            let pitch = simd_quatf(angle: gaze.y * 0.17 + toyGaze.y, axis: [1,0,0])
            let balance = simd_quatf(angle: -0.55 * turnLean, axis: [0,0,1])
            bones[headIndex].simdOrientation = rotations[headIndex] * balance * yaw * pitch
        }
        for i in eyeIndices {
            bones[i].simdScale.y = openness
            bones[i].simdPosition.z = rest[i].z - (1 - openness) * 0.046
        }
        for (segment, bone) in tailIndices.enumerated() where abs(tailLag[segment]) > 0.0001 {
            bones[bone].simdOrientation = rotations[bone] * simd_quatf(angle: tailLag[segment], axis: [0,1,0])
        }
    }
}
