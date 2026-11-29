import SwiftUI
import SceneKit
import AVFoundation

private final class CatSceneView: SCNView {
    var updateFraming: (() -> Void)?
    override func layoutSubviews() {
        super.layoutSubviews()
        updateFraming?()
    }
}

public struct Cat3DSceneView: UIViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var speech = CatSpeechSynthesizer.shared
    @ObservedObject var actionHandler = CatActionHandler.shared
    var requestedMotion: CatMotion?
    var inRoom = false
    var isRoaming = false
    var lessonPaused = false
    var breathStep: BreathStep?
    var hideRequest = 0
    var recallRequest = 0
    var isVisible = true
    
    public init() {}

    init(motion: CatMotion?, inRoom: Bool = false, isRoaming: Bool = false,
         lessonPaused: Bool = false, breathStep: BreathStep? = nil, hideRequest: Int = 0, recallRequest: Int = 0, isVisible: Bool = true) {
        requestedMotion = motion
        self.inRoom = inRoom
        self.isRoaming = isRoaming
        self.lessonPaused = lessonPaused
        self.breathStep = breathStep
        self.hideRequest = hideRequest
        self.recallRequest = recallRequest
        self.isVisible = isVisible
    }
    
    public func makeUIView(context: Context) -> SCNView {
        let scnView = CatSceneView()
        let scene = SCNScene()
        scnView.scene = scene
        scnView.allowsCameraControl = false
        scnView.autoenablesDefaultLighting = false
        let backdrop = inRoom ? UIColor(red: 0.15, green: 0.14, blue: 0.13, alpha: 1) : .clear
        scnView.backgroundColor = backdrop
        scnView.isOpaque = inRoom
        scene.background.contents = backdrop
        scnView.antialiasingMode = .multisampling4X
        scnView.preferredFramesPerSecond = 30
        scnView.isPlaying = true
        scnView.rendersContinuously = true
        
        let rootNode = scene.rootNode
        let evening = !(7..<21).contains(Calendar.current.component(.hour, from: Date()))
        
        // 1. СТУДИЙНОЕ КИНЕМАТОГРАФИЧЕСКОЕ ОСВЕЩЕНИЕ (4-точечный свет)
        let keyLight = SCNNode()
        keyLight.light = SCNLight()
        keyLight.light?.type = .directional
        keyLight.light?.color = UIColor(red: 1.0, green: 0.98, blue: 0.94, alpha: 1.0)
        keyLight.light?.intensity = inRoom && evening ? 560 : 850
        keyLight.light?.castsShadow = inRoom
        keyLight.light?.shadowColor = UIColor(white: 0.12, alpha: 0.32)
        keyLight.light?.shadowMapSize = CGSize(width: 1024, height: 1024)
        keyLight.light?.shadowRadius = 3
        keyLight.light?.orthographicScale = 3.4
        keyLight.position = SCNVector3(x: 2.2, y: 4.5, z: 4.2)
        keyLight.look(at: SCNVector3(0, 0.55, 0))
        rootNode.addChildNode(keyLight)
        
        let cyanRim = SCNNode()
        cyanRim.light = SCNLight()
        cyanRim.light?.type = .omni
        cyanRim.light?.color = UIColor(red: 0.65, green: 0.85, blue: 0.9, alpha: 1.0)
        cyanRim.light?.intensity = inRoom && evening ? 320 : 500
        cyanRim.position = SCNVector3(x: -3.0, y: 2.5, z: -2.8)
        rootNode.addChildNode(cyanRim)
        
        let magentaFill = SCNNode()
        magentaFill.light = SCNLight()
        magentaFill.light?.type = .omni
        magentaFill.light?.color = UIColor(red: 0.95, green: 0.8, blue: 0.68, alpha: 1.0)
        magentaFill.light?.intensity = 220
        magentaFill.position = SCNVector3(x: 2.8, y: -0.8, z: 2.2)
        rootNode.addChildNode(magentaFill)
        
        let ambientLight = SCNNode()
        ambientLight.light = SCNLight()
        ambientLight.light?.type = .ambient
        ambientLight.light?.color = UIColor(red: 0.22, green: 0.25, blue: 0.35, alpha: 1.0)
        rootNode.addChildNode(ambientLight)
        
        // Камера
        let cameraNode = SCNNode()
        cameraNode.camera = SCNCamera()
        cameraNode.position = inRoom ? SCNVector3(0, 2.20, 6.3) : SCNVector3(0, 1.05, 4)
        cameraNode.camera?.projectionDirection = .vertical
        cameraNode.camera?.fieldOfView = inRoom ? 46 : 38
        cameraNode.look(at: SCNVector3(0, inRoom ? 1.02 : 0.83, 0))
        scnView.pointOfView = cameraNode
        rootNode.addChildNode(cameraNode)
        
        if inRoom && !CatRoomScenery.install(in: scene) {
            DebugLogger.shared.log("Ошибка чтения ресурсов LivingRoom", level: .error, tag: "SceneKit")
        }
        
        if inRoom && (UserDefaults.standard.object(forKey: "aicat.lampOn") as? Bool) == false {
            CatRoomScenery.toggleLamp(in: scene)
        }

        // 3. ПЕРСОНАЖ: СТИЛЬНЫЙ КОТ AICAT
        let catRoot = SCNNode()
        catRoot.name = "AiCatRoot"
        catRoot.position = SCNVector3(0, 0, 0)
        
        if let rig = CatMotionRig(cat: catRoot) {
            context.coordinator.rig = rig
            Self.installOutfits(on: catRoot)
            let revision = Bundle.main.object(forInfoDictionaryKey: "AiCatSourceRevision") as? String ?? "локальная"
            DebugLogger.shared.log("BritishKitten v3 · Скелет подключён · Сборка \(revision)", tag: "SceneKit")
        } else {
            DebugLogger.shared.log("Ошибка чтения ресурсов CatModel", level: .error, tag: "SceneKit")
            let message = UILabel()
            message.text = "Не удалось загрузить 3D-модель BritishKitten из приложения."
            message.textColor = .white
            message.backgroundColor = UIColor.black.withAlphaComponent(0.7)
            message.numberOfLines = 0
            message.textAlignment = .center
            message.translatesAutoresizingMaskIntoConstraints = false
            scnView.addSubview(message)
            NSLayoutConstraint.activate([
                message.centerYAnchor.constraint(equalTo: scnView.centerYAnchor),
                message.leadingAnchor.constraint(equalTo: scnView.leadingAnchor),
                message.trailingAnchor.constraint(equalTo: scnView.trailingAnchor)
            ])
        }
        let traveller = SCNNode()
        traveller.eulerAngles.y = -0.54
        traveller.addChildNode(catRoot)
        let petSpace = SCNNode()
        let scale: Float = inRoom ? CatRoomScenery.kittenScale : 1
        petSpace.simdScale = SIMD3(repeating: scale)
        rootNode.addChildNode(petSpace)
        petSpace.addChildNode(traveller)
        context.coordinator.traveller = traveller
        if inRoom {
            let sphere = SCNSphere(radius: CGFloat(CatBallGame.radius))
            let yarn = SCNMaterial()
            yarn.diffuse.contents = UIColor(red: 0.82, green: 0.41, blue: 0.22, alpha: 1)
            sphere.firstMaterial = yarn
            let toy = SCNNode(geometry: sphere)
            let yarnBand = SCNMaterial()
            yarnBand.diffuse.contents = UIColor(red: 0.96, green: 0.76, blue: 0.46, alpha: 1)
            for angle: Float in [0.23, 0.36, 1.82] {
                let loop = SCNTorus(ringRadius: CGFloat(CatBallGame.radius), pipeRadius: 0.0025)
                loop.firstMaterial = yarnBand
                let stripe = SCNNode(geometry: loop)
                stripe.eulerAngles.z = angle
                toy.addChildNode(stripe)
            }
            toy.isHidden = true
            petSpace.addChildNode(toy)
            context.coordinator.toy = toy
            context.coordinator.view = scnView
            context.coordinator.bird = WindowBird(scene: scene)
            context.coordinator.visitors = RoomVisitors(scene: scene)
            scnView.updateFraming = { [weak coordinator = context.coordinator] in coordinator?.frameCamera(dt: nil) }
        }
        context.coordinator.startClock()
        
        // ЖЕСТЫ: Поглаживание (Pan) и Тап (Tap)
        let panGesture = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        scnView.addGestureRecognizer(panGesture)
        
        let tapGesture = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        tapGesture.require(toFail: doubleTap)
        scnView.addGestureRecognizer(doubleTap)
        scnView.addGestureRecognizer(tapGesture)
        
        return scnView
    }
    
    public func updateUIView(_ uiView: SCNView, context: Context) {
        guard let cat = uiView.scene?.rootNode.childNode(withName: "AiCatRoot", recursively: true) else { return }
        
        let coordinator = context.coordinator
        coordinator.parent = self
        let animate = isVisible && scenePhase == .active && !reduceMotion && !lessonPaused
        uiView.isPlaying = animate
        uiView.rendersContinuously = animate
        coordinator.clock?.isPaused = !animate
        cat.isPaused = !animate
        let mood = actionHandler.state.moodEmoji
        let action = actionHandler.state.currentAction
        let motion: CatMotion = requestedMotion ?? (action == .wash || mood == "👅" ? .groom :
            action == .sleep || mood == "💤" ? .sleep :
            mood == "😻" ? .purr :
            mood == "🐟" ? .eat : mood == "💻" ? .computer :
            action == .play || mood == "🧶" ? .play : speech.isSpeaking ? .talk : .idle)
        // 1. Обновляем визуальный гардероб в 3D
        let outfit = actionHandler.state.isDressed ? actionHandler.state.currentOutfit : nil
        if coordinator.lastOutfit != outfit {
            updateOutfitVisibility(in: cat, currentOutfit: outfit, isDressed: outfit != nil)
            coordinator.lastOutfit = outfit
        }
        
        // 2. Выполняем конечно-автоматную анимацию под уникальным токеном
        let token = actionHandler.state.executionToken
        if context.coordinator.lastExecutedToken != token {
            context.coordinator.lastExecutedToken = token
            cat.removeAction(forKey: "cat_action")
            cat.simdPosition = .zero
            cat.simdEulerAngles = .zero
            cat.simdScale = [1, 1, 1]
            coordinator.resetGame()
            if requestedMotion == nil && !reduceMotion && (action == .somersault || action == .hangOnIsland || action == .dressUp) {
                executeCatAction(cat: cat, action: action)
            }
        }
        let poseChanged = coordinator.baseMotion != motion
        coordinator.baseMotion = motion
        if coordinator.lastHideRequest != hideRequest {
            coordinator.lastHideRequest = hideRequest
            coordinator.beginVisit(.hide)
        }
        if coordinator.lastRecallRequest != recallRequest {
            coordinator.lastRecallRequest = recallRequest
            coordinator.beginVisit(.recall)
        }
        if !animate {
            if !lessonPaused || poseChanged { coordinator.rig?.set(motion, reduced: true) }
            if reduceMotion { coordinator.showStillBall(playing: motion == .play) }
            uiView.setNeedsDisplay()
        }
    }
    
    // Переключение реальных 3D элементов одежды
    private func updateOutfitVisibility(in cat: SCNNode, currentOutfit: String?, isDressed: Bool) {
        let worn = isDressed ? CatGarment.matching(currentOutfit) : []
        for garment in CatGarment.allCases {
            cat.childNode(withName: garment.rawValue, recursively: true)?.isHidden = !worn.contains(garment)
        }
    }
    private static func installOutfits(on cat: SCNNode) {
        guard let head = cat.childNode(withName: "head", recursively: true),
              let neck = cat.childNode(withName: "neck", recursively: true) else { return }
        func item(_ name: String, on parent: SCNNode) -> SCNNode {
            let group = SCNNode()
            group.name = name
            group.isHidden = true
            parent.addChildNode(group)
            return group
        }
        func piece(_ mesh: SCNGeometry, color: UIColor, at position: SIMD3<Float>, in parent: SCNNode) -> SCNNode {
            let m = SCNMaterial()
            m.diffuse.contents = color
            mesh.firstMaterial = m
            let node = SCNNode(geometry: mesh)
            node.simdPosition = position
            parent.addChildNode(node)
            return node
        }
        func temple(side: Float, color: UIColor, in group: SCNNode) {
            let arm = piece(SCNBox(width: 0.019, height: 0.019, length: 0.40, chamferRadius: 0.006),
                            color: color, at: [side * 0.295, 0.087, 0.196], in: group)
            arm.eulerAngles.y = -side * 0.26
        }
        let glasses = item(CatGarment.glasses.rawValue, on: head)
        for side: Float in [-1, 1] {
            let rim = piece(SCNTorus(ringRadius: 0.099, pipeRadius: 0.014), color: .darkGray,
                            at: [side*0.15, 0.066, 0.390], in: glasses)
            rim.simdEulerAngles = [.pi/2 - 0.24, side * 0.12, -side*0.15]
            temple(side: side, color: .darkGray, in: glasses)
        }
        _ = piece(SCNBox(width: 0.11, height: 0.014, length: 0.016, chamferRadius: 0.005),
                  color: .darkGray, at: [0,0.067,0.402], in: glasses)
        let cap = item(CatGarment.cap.rawValue, on: head)
        let leather = UIColor(red: 0.26, green: 0.15, blue: 0.09, alpha: 1)
        let capDome = piece(SCNSphere(radius: 0.20), color: leather, at: [0,0.319,0.035], in: cap)
        capDome.simdScale = [1,0.40,1.04]
        let brim = piece(SCNSphere(radius: 0.17), color: leather, at: [0,0.30,0.19], in: cap)
        brim.simdScale = [1,0.09,0.84]
        let pendant = item(CatGarment.pendant.rawValue, on: neck)
        let band = piece(SCNTorus(ringRadius: 0.262, pipeRadius: 0.019), color: .brown,
                         at: [0,0.055,0.037], in: pendant)
        band.eulerAngles.x = -0.56
        let tag = piece(SCNSphere(radius: 0.038), color: .systemYellow, at: [0,-0.054,0.323], in: pendant)
        tag.simdScale = [1.24,1.24,0.42]
        let link = piece(SCNTorus(ringRadius: 0.022, pipeRadius: 0.006), color: .systemYellow,
                         at: [0,-0.015,0.313], in: pendant)
        link.eulerAngles.x = .pi/2
        let berry = UIColor(red: 0.54, green: 0.15, blue: 0.29, alpha: 1)
        let amber = UIColor(red: 0.87, green: 0.60, blue: 0.23, alpha: 1)
        let beret = item(CatGarment.beret.rawValue, on: head)
        let felt = piece(SCNSphere(radius: 1), color: berry, at: [-0.035,0.32,0.03], in: beret)
        felt.simdScale = [0.236,0.072,0.19]
        felt.eulerAngles.z = 0.16
        _ = piece(SCNCapsule(capRadius: 0.011, height: 0.042), color: berry, at: [-0.05,0.40,0.032], in: beret)
        let readers = item(CatGarment.readers.rawValue, on: head)
        for side: Float in [-1,1] {
            let rim = piece(SCNTorus(ringRadius: 0.093, pipeRadius: 0.007), color: amber,
                            at: [side*0.147,0.061,0.393], in: readers)
            rim.simdEulerAngles = [.pi/2 - 0.24, side * 0.12, -side*0.14]
            temple(side: side, color: amber, in: readers)
        }
        _ = piece(SCNBox(width: 0.116, height: 0.009, length: 0.012, chamferRadius: 0.004),
                  color: amber, at: [0,0.065,0.403], in: readers)
        let crown = item(CatGarment.crown.rawValue, on: head)
        let crownBand = piece(SCNTorus(ringRadius: 0.16, pipeRadius: 0.019), color: .systemYellow, at: [0,0.31,0.05], in: crown)
        for i in 0..<7 {
            let angle = Float(i) * 2 * Float.pi / 7
            _ = piece(SCNCone(topRadius: 0.003, bottomRadius: 0.042, height: 0.095), color: .systemYellow,
                      at: [0.16*cos(angle),0.044,0.16*sin(angle)], in: crownBand)
        }
        let necklace = item(CatGarment.pearl.rawValue, on: neck)
        for i in 0..<20 {
            let angle = Float(i) * 2 * Float.pi / 20
            _ = piece(SCNSphere(radius: 0.033), color: .white, at: [0.269*cos(angle),0.045-0.14*sin(angle),0.07+0.26*sin(angle)], in: necklace)
        }
        let bow = item(CatGarment.bow.rawValue, on: neck)
        let ribbon = piece(SCNTorus(ringRadius: 0.261, pipeRadius: 0.017), color: berry,
                           at: [0,0.049,0.042], in: bow)
        ribbon.eulerAngles.x = -0.56
        for side: Float in [-1,1] {
            let wing = piece(SCNCone(topRadius: 0.046, bottomRadius: 0.012, height: 0.076), color: berry,
                             at: [side*0.055,-0.044,0.365], in: bow)
            wing.eulerAngles.z = -side * .pi/2
        }
        _ = piece(SCNSphere(radius: 0.022), color: amber, at: [0,-0.044,0.377], in: bow)

    }

    private func scaleAction(from start: SCNVector3 = SCNVector3(1, 1, 1),
                             to end: SCNVector3, duration: TimeInterval) -> SCNAction {
        SCNAction.customAction(duration: duration) { node, elapsed in
            let progress = duration > 0 ? min(1, max(0, Float(elapsed) / Float(duration))) : 1
            node.scale = SCNVector3(
                start.x + (end.x - start.x) * progress,
                start.y + (end.y - start.y) * progress,
                start.z + (end.z - start.z) * progress
            )
        }
    }

    // Конечно-автоматное выполнение трюков с абсолютным возвратом в baseline
    private func executeCatAction(cat: SCNNode, action: CatActionType) {
        // Останавливаем предыдущую анимацию под ключом
        cat.removeAction(forKey: "cat_action")
        
        switch action {
        case .somersault:
            // 1. Приседание (Squash)
            let crouch = scaleAction(to: SCNVector3(1.15, 0.85, 1.15), duration: 0.12)
            // 2. Взрывной прыжок вверх (Leap)
            let leapUp = SCNAction.move(to: SCNVector3(0, 1.1, 0), duration: 0.35)
            leapUp.timingMode = .easeOut
            // 3. Сальто назад 360 градусов со стретчем
            let spin = SCNAction.rotateBy(x: -CGFloat(Double.pi * 2), y: 0, z: 0, duration: 0.55)
            let stretch = scaleAction(from: SCNVector3(1.15, 0.85, 1.15), to: SCNVector3(0.88, 1.18, 0.88), duration: 0.25)
            // 4. Приземление
            let fallDown = SCNAction.move(to: SCNVector3(0, 0, 0), duration: 0.3)
            fallDown.timingMode = .easeIn
            // 5. Отскок и возврат в 100% базу
            let bounceLand = SCNAction.sequence([
                scaleAction(from: SCNVector3(0.88, 1.18, 0.88), to: SCNVector3(1.12, 0.9, 1.12), duration: 0.08),
                scaleAction(from: SCNVector3(1.12, 0.9, 1.12), to: SCNVector3(1.0, 1.0, 1.0), duration: 0.12),
                SCNAction.run { node in
                    node.eulerAngles = SCNVector3(0, 0, 0)
                    node.position = SCNVector3(0, 0, 0)
                }
            ])
            let jumpGroup = SCNAction.group([leapUp, spin, stretch])
            let fullSomersault = SCNAction.sequence([crouch, jumpGroup, fallDown, bounceLand])
            cat.runAction(fullSomersault, forKey: "cat_action")
            
        case .hangOnIsland:
            // Кот прыгает наверх прямо под Dynamic Island и раскачивается как маятник
            let jumpToIsland = SCNAction.move(to: SCNVector3(0, 1.3, 0.35), duration: 0.38)
            jumpToIsland.timingMode = .easeOut
            let swing = SCNAction.sequence([
                SCNAction.rotateTo(x: 0.12, y: 0, z: 0.15, duration: 0.45),
                SCNAction.rotateTo(x: -0.12, y: 0, z: -0.15, duration: 0.65),
                SCNAction.rotateTo(x: 0, y: 0, z: 0, duration: 0.45)
            ])
            let landDown = SCNAction.move(to: SCNVector3(0, 0, 0), duration: 0.32)
            landDown.timingMode = .easeIn
            
            cat.runAction(SCNAction.sequence([jumpToIsland, swing, landDown]), forKey: "cat_action")
            
        case .dressUp:
            // Модный поворот на 360 градусов при примерке одежды
            let twirl = SCNAction.rotateBy(x: 0, y: CGFloat(Double.pi * 2), z: 0, duration: 0.7)
            cat.runAction(twirl, forKey: "cat_action")
            
        default: break
        }
    }

    public static func dismantleUIView(_ view: SCNView, coordinator: Coordinator) {
        view.isPlaying = false
        view.rendersContinuously = false
        view.scene = nil
        coordinator.clock?.invalidate()
        CatPurrFeedback.shared.stop()
        coordinator.rig = nil
    }
    
    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    @MainActor
    public class Coordinator: NSObject {
        var parent: Cat3DSceneView
        var rig: CatMotionRig?
        weak var traveller: SCNNode?
        weak var toy: SCNNode?
        weak var view: SCNView?
        private var game = CatBallGame()
        private var focusX: Float = 0
        private var verticalSlope: Float = 0.53
        var clock: CADisplayLink?
        var baseMotion: CatMotion = .idle {
            didSet {
                if baseMotion != oldValue {
                    if restingPlace != nil && (baseMotion == .purr || baseMotion == .idle) { return }
                    if visit == .hide { leaveHidingSpot() }
                    else if visit != .leaveHide && visit != .descend { endVisit() }
                    holdingCat = false
                    destination = nil
                    resetGame()
                    rest = 2.5
                }
            }
        }
        private var destination: SIMD2<Float>?
        private var rest: Float = 2.5
        private var speed: Float = 0
        private var previousFrame: CFTimeInterval?
        private var holdingCat = false
        private var ballTouch: CGPoint?
        enum Visit { case mouse, scratch, sofa, pouf, window, hide, leaveHide, nudge, recall, descend }
        private let placeMemory = CatPlaceMemory()
        private var restingPlace: CatRestPlace? {
            guard arrived else { return nil }
            switch visit {
            case .sofa: return .sofa
            case .pouf: return .pouf
            case .window: return .window
            default: return nil
            }
        }
        private var visit: Visit?
        private var nextVisit: (Visit, SIMD3<Float>?)?
        private var arrived = false
        private var targetWorld = SIMD3<Float>.zero
        private var jumpStart: SIMD3<Float>?
        private var visitTime: Float = 0
        private var nextRest: Float = 12
        var visitors: RoomVisitors?
        private var hideIndex = Int.random(in: 0..<4)
        private var waypoints: [SIMD3<Float>] = []
        private var returnPath: [SIMD3<Float>] = []
        private var mouseCountdown: Float = 35
        var bird: WindowBird?
        var lastOutfit: String?
        private var birdClock: Float = 0
        private var sign: SCNNode?
        private var peekTime: Float = 0
        private var effect: AVAudioPlayer?
        var lastExecutedToken: String = ""
        private var lastStroke: TimeInterval = 0
        private var lastPetTime: TimeInterval = 0
        
        var lastHideRequest: Int
        var lastRecallRequest: Int
        init(_ parent: Cat3DSceneView) {
            self.parent = parent
            lastHideRequest = parent.hideRequest
            lastRecallRequest = parent.recallRequest
        }

        func resetGame() {
            ballTouch = nil
            if game.phase != .idle { traveller?.simdPosition.y = 0 }
            game.stop()
            toy?.isHidden = true
        }

        func showStillBall(playing: Bool) {
            resetGame()
            guard playing, let traveller, let toy else { return }
            let p = traveller.simdConvertPosition([0.16,CatBallGame.radius,0.72], to: toy.parent)
            toy.simdPosition = p
            toy.isHidden = false
        }

        func frameCamera(dt: Float?) {
            guard let view, let cameraNode = view.pointOfView, let camera = cameraNode.camera,
                  let traveller, view.bounds.height > 0, view.bounds.width > 0 else { return }
            let position = traveller.simdWorldPosition
            let ballX = game.ball.x * CatRoomScenery.kittenScale
            let playing = game.phase != .idle
            let aspect = Float(view.bounds.width / view.bounds.height)
            let alpha = dt.map { 1 - exp(-5 * $0) } ?? 1
            // At the rear wall the top ray must stay below Y=6. Cap horizontal
            // coverage separately for landscape and for resizes during a throw.
            // Staggered rows of floorboards share only X = -6...7.5.
            // Reserve a bevel margin and enough half-width for the farthest visible row.
            let floorHalfWidth: Float = 5.85
            let maxSlope = min(0.62, floorHalfWidth / (10.9 * aspect))
            let foreground = min(1, max(0, position.z / 2.6))
            let searching = visit == .hide && arrived
            let desiredSlope = min(maxSlope, playing || searching ? 0.62 : 0.53 + 0.09 * foreground)
            verticalSlope = min(maxSlope, verticalSlope + (desiredSlope - verticalSlope) * alpha)
            let panLimit = max(0, floorHalfWidth - 10.9 * verticalSlope * aspect)
            // Follow the kitten first; a distant throw leads the camera by at most half a body.
            let lead = playing ? min(0.42, max(-0.42, (ballX - position.x) * 0.24)) : 0
            var desiredX = position.x * (playing || visit == .hide || visit == .leaveHide ? 0.94 : 0.52 + 0.44 * foreground) + lead
            if searching, let signX = visitors?.captionAnchor.x {
                // At the height of the painting the camera depth is about 8.7.
                let spareWidth = max(0, 8.65 * verticalSlope * aspect - 0.90)
                desiredX = min(signX + spareWidth, max(signX - spareWidth, desiredX))
            }
            focusX = min(panLimit, max(-panLimit, focusX + (desiredX - focusX) * alpha))
            let fov = CGFloat(2 * atan(verticalSlope) * 180 / Float.pi)
            if abs(camera.fieldOfView - fov) > 0.008 { camera.fieldOfView = fov }
            if abs(cameraNode.position.x - focusX) > 0.0004 { cameraNode.position.x = focusX }
            if let ballTouch, let toy, moveToy(to: ballTouch, in: view) {
                toy.simdPosition = [game.ball.x, CatBallGame.radius, game.ball.y]
            }
        }

        func startClock() {
            let link = CADisplayLink(target: self, selector: #selector(frame(_:)))
            link.preferredFramesPerSecond = 30
            link.add(to: .main, forMode: .common)
            clock = link
        }

        @objc private func frame(_ link: CADisplayLink) {
            let dt = Float(min(0.08, max(0, link.timestamp - (previousFrame ?? link.timestamp))))
            previousFrame = link.timestamp
            guard let rig, let traveller else { return }
            if parent.inRoom && !parent.reduceMotion {
                birdClock += dt
                if birdClock > 28 { birdClock = 0; bird?.fly(reducedMotion: false) }
            }
            if parent.inRoom && parent.requestedMotion == nil && baseMotion == .idle && !holdingCat && visit == nil && game.phase == .idle {
                mouseCountdown -= dt
                if mouseCountdown <= 0 {
                    mouseCountdown = Float.random(in: 55...90)
                    beginVisit(.mouse)
                }
                nextRest -= dt
                if nextRest <= 0 && visit == nil {
                    nextRest = Float.random(in: 35...65)
                    if Int.random(in: 0..<5) == 0 { beginVisit(.hide) }
                    else {
                        switch placeMemory.choose() {
                        case .sofa: beginVisit(.sofa)
                        case .pouf: beginVisit(.pouf)
                        case .window: beginVisit(.window)
                        }
                    }
                }
            }
            if parent.requestedMotion != nil { endVisit() }
            if let visit {
                advanceVisit(visit, dt: dt, rig: rig, traveller: traveller)
                frameCamera(dt: dt)
                return
            }
            var motion = baseMotion
            var strideRate: Float = 1
            var toyDirection: SIMD2<Float>?
            let position = SIMD2<Float>(traveller.simdPosition.x, traveller.simdPosition.z)
            if parent.inRoom && baseMotion == .play && game.phase == .idle && !holdingCat {
                game.startGuided(at: position, facing: traveller.eulerAngles.y)
            }
            if game.phase != .idle, let toy {
                let before = toy.isHidden ? game.ball : SIMD2(toy.simdPosition.x, toy.simdPosition.z)
                if !holdingCat { game.advance(by: dt) }
                let delta = game.ball - before
                if simd_length_squared(delta) > 0.00000001 {
                    let axis = simd_normalize(SIMD3<Float>(delta.y,0,-delta.x))
                    toy.simdOrientation = simd_quatf(angle: simd_length(delta) / CatBallGame.radius, axis: axis) * toy.simdOrientation
                }
                toy.simdPosition = [game.ball.x,CatBallGame.radius,game.ball.y]
                toy.isHidden = game.phase == .idle
                traveller.simdPosition = [game.position.x,game.leapHeight,game.position.y]
                traveller.eulerAngles.y = game.heading
                if !holdingCat && !toy.isHidden {
                    let local = traveller.simdConvertPosition(toy.simdPosition, from: toy.parent)
                    let yaw = atan2(local.x, local.z)
                    let pitch = atan2(1.05 - local.y, max(0.45, hypot(local.x, local.z)))
                    toyDirection = [min(0.58, max(-0.58, yaw)), min(0.39, max(-0.16, pitch))]
                }
                let pace = game.strideRate * CatBallGame.runSpeed
                switch game.phase {
                case .chasing, .braking: motion = CatMotion.gait(speed: pace)
                case .intercepting: motion = .pounce
                case .batting: motion = .play
                case .waiting, .rollingAway, .idle: motion = .idle
                }
                strideRate = pace / (motion.strideSpeed ?? 1)
                if game.leapPhase != nil { motion = .pounce }
                if game.phase == .waiting && baseMotion != .play && ballTouch == nil { resetGame() }
            } else if parent.inRoom && parent.requestedMotion == nil && baseMotion != .sleep && !holdingCat {
                rest -= dt
                if destination == nil && rest <= 0 && parent.isRoaming &&
                    [.idle, .groom, .play, .computer].contains(baseMotion) {
                    let x: Float = traveller.simdPosition.x > 0 ? -0.64 : 0.64
                    destination = [x, Float.random(in: -0.44...0.16)]
                }
                if let target = destination {
                    let offset = target - position
                    let distance = simd_length(offset)
                    if distance < 0.025 {
                        destination = nil
                        toy?.isHidden = true
                        rest = Float.random(in: 7...16)
                    } else {
                        motion = .walk
                        let direction = offset / distance
                        let heading = atan2(direction.x, direction.y)
                        turn(traveller, to: heading, step: dt)
                        let alignment = max(0, cos(heading - traveller.eulerAngles.y))
                        let desiredSpeed = min(distance > 0.85 ? CatBallGame.runSpeed : 0.58, sqrt(2 * 1.6 * distance)) * alignment
                        speed += max(-2.4 * dt, min(1.6 * dt, desiredSpeed - speed))
                        let step = min(distance, dt * speed)
                        motion = CatMotion.gait(speed: speed)
                        strideRate = dt > 0 ? step / (dt * (motion.strideSpeed ?? 1)) : 0
                        let next = position + direction * step
                        traveller.simdPosition = [next.x, 0, next.y]
                    }
                }
            }
            if motion.strideSpeed == nil && game.phase == .idle {
                speed = 0
                if motion != .sleep {
                    let sideView = motion == .computer || motion == .eat || motion.isExercise
                    turn(traveller, to: sideView ? -1.10 : -0.54, step: dt)
                }
            }
            if parent.requestedMotion == .walk { turn(traveller, to: -1.10, step: dt) }
            if holdingCat { motion = .purr }
            rig.set(motion, reduced: false)
            rig.advance(by: dt, strideRate: strideRate, breathPhase: parent.breathStep?.phase(at: Date()),
                        leapPhase: game.leapPhase, toyDirection: toyDirection, heading: traveller.eulerAngles.y)
            frameCamera(dt: dt)
        }

        private func turn(_ node: SCNNode, to angle: Float, step: Float) {
            let delta = angle - node.eulerAngles.y
            node.eulerAngles.y += atan2(sin(delta), cos(delta)) * min(1, step * 6)
        }

        private func hitsCat(_ point: CGPoint, in view: SCNView) -> Bool {
            isCat(view.hitTest(point, options: nil).first?.node)
        }

        private func isCat(_ node: SCNNode?) -> Bool {
            var node = node
            while let hit = node {
                if hit.name == "AiCatRoot" { return true }
                node = hit.parent
            }
            return false
        }

        func beginVisit(_ kind: Visit, at point: SIMD3<Float>? = nil) {
            guard parent.inRoom, parent.requestedMotion == nil, baseMotion != .sleep || kind == .recall, let traveller else { return }
            if visit == .hide || visit == .leaveHide {
                nextVisit = (kind, point)
                if visit == .hide { leaveHidingSpot() }
                return
            }
            if !parent.reduceMotion, traveller.simdWorldPosition.y > 0.10,
               visit == .sofa || visit == .pouf || visit == .window || visit == .hide || visit == .descend {
                nextVisit = (kind, point)
                if visit != .descend { descend() }
                return
            }
            endVisit()
            resetGame()
            destination = nil
            speed = 0
            holdingCat = false
            visit = kind
            switch kind {
            case .descend, .leaveHide: return
            case .recall: targetWorld = .zero
            case .hide:
                hideIndex = (hideIndex + 1) % 4
                let p = traveller.simdWorldPosition
                let lane = SIMD3<Float>(p.x, 0, max(-0.82, p.z))
                returnPath = [lane]
                if hideIndex < 2 {
                    // Approach from the open carpet, then jump over the front of the seat.
                    targetWorld = CatRoomScenery.sofaSeat(tappedX: hideIndex == 0 ? -1.8 : 0)
                    waypoints = [targetWorld]
                } else {
                    // Round the OUTSIDE of the prop on both entry and exit.
                    let x = hideIndex == 2 ? RoomVisitors.poufX : RoomVisitors.planterX
                    let aisle = x + (x < 0 ? -1.02 : 1.02)
                    waypoints = [[aisle,0,-0.82], [aisle,0,-2.66], [x,0,-2.66]]
                }
                if parent.reduceMotion {
                    targetWorld = waypoints.last ?? lane
                    waypoints.removeAll()
                } else { targetWorld = lane }
            case .mouse:
                if parent.reduceMotion { endVisit(); return }
                visitors?.start()
            case .window:
                targetWorld = CatRoomScenery.sofaSeat(tappedX: -1.5)
                if bird == nil, let scene = view?.scene { bird = WindowBird(scene: scene) }
                bird?.fly(reducedMotion: parent.reduceMotion)
            case .sofa:
                targetWorld = CatRoomScenery.sofaSeat(tappedX: point?.x ?? 0)
            case .pouf:
                targetWorld = [RoomVisitors.poufX, 0.454, -1.75]
            case .scratch: targetWorld = CatRoomScenery.floorTarget(point ?? traveller.simdWorldPosition)
            case .nudge:
                jumpStart = traveller.simdPosition
                let position = traveller.simdWorldPosition
                let side: Float = (point?.x ?? position.x) >= position.x ? -1 : 1
                targetWorld = CatRoomScenery.floorTarget([position.x + side * 0.18, 0, position.z])
                feedback("Nudge")
            }
            if parent.reduceMotion {
                traveller.simdPosition = targetWorld / CatRoomScenery.kittenScale
                arrived = true
                if kind == .hide { showSearchSign() }
                else if kind == .scratch { feedback("Scratch"); endVisit() }
                else if kind == .nudge || kind == .recall { endVisit() }
                else {
                    traveller.eulerAngles.y = targetWorld.x < -1 ? 1.45 : -1.45
                    rig?.set(.think, reduced: true)
                }
            }
        }

        private func endVisit() {
            guard visit != nil else { return }
            visitors?.mouse.isHidden = true
            let leavingFurniture = visit == .sofa || visit == .pouf || visit == .window || visit == .hide || visit == .descend
            visit = nil
            nextVisit = nil
            waypoints.removeAll(keepingCapacity: true)
            returnPath.removeAll(keepingCapacity: true)
            rig?.gaze = .zero
            visitTime = 0
            arrived = false
            peekTime = 0
            jumpStart = nil
            sign?.removeFromParentNode()
            sign = nil
            effect?.stop()
            if let traveller, traveller.position.y > 0 {
                traveller.simdPosition.y = 0
                if leavingFurniture { traveller.simdPosition.z = -0.82 / CatRoomScenery.kittenScale }
            }
            rest = 4
        }

        private func leaveHidingSpot() {
            guard let traveller else { return }
            sign?.removeFromParentNode()
            sign = nil
            if parent.reduceMotion {
                let requested = nextVisit
                traveller.simdPosition = (returnPath.first ?? .zero) / CatRoomScenery.kittenScale
                endVisit()
                if let (kind, point) = requested { beginVisit(kind, at: point) }
            } else if traveller.simdWorldPosition.y > 0.05 {
                descend()
            } else {
                visit = .leaveHide
                waypoints = Array(returnPath.reversed())
                targetWorld = waypoints.isEmpty ? CatRoomScenery.floorTarget(traveller.simdWorldPosition) : waypoints.removeFirst()
                arrived = false
                jumpStart = nil
                visitTime = 0
            }
        }

        private func feedback(_ sound: String) {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            guard CatSpeechSynthesizer.shared.isVoiceEnabled, !OfflineSpeechRecognizer.shared.isRecording,
                  let url = Bundle.main.url(forResource: sound, withExtension: "wav", subdirectory: "CatModel") else { return }
            effect = try? AVAudioPlayer(contentsOf: url)
            effect?.play()
        }

        private func advanceVisit(_ kind: Visit, dt: Float, rig: CatMotionRig, traveller: SCNNode) {
            let scale = CatRoomScenery.kittenScale
            if kind == .mouse {
                guard let mouse = visitors?.advance(dt, chasedBy: traveller.simdWorldPosition) else { endVisit(); return }
                let target = CatRoomScenery.floorTarget(mouse) / scale
                let delta = target - traveller.simdPosition
                let distance = simd_length(delta)
                let yaw = atan2(delta.x,delta.z)
                turn(traveller, to: yaw, step: dt * 1.5)
                let desired = min(3.15, sqrt(8 * max(0, distance - 0.42))) * max(0,cos(yaw-traveller.eulerAngles.y))
                speed += min(5 * dt, max(-7 * dt, desired - speed))
                let step = min(max(0, distance-0.42), dt * speed)
                if distance > 0.001 { traveller.simdPosition += delta * (step/distance) }
                let pace = step / max(0.001, dt)
                let pose: CatMotion = pace > 0.12 ? .gait(speed: pace) : .play
                rig.set(pose, reduced: false)
                rig.advance(by: dt, strideRate: pace / (pose.strideSpeed ?? 1), heading: traveller.eulerAngles.y)
                return
            }
            let goal = targetWorld / scale
            let high = targetWorld.y > 0.1
            let seatHeading: Float = targetWorld.x < -1 ? 1.45 : -1.45
            let approach = high ? SIMD3<Float>(goal.x, 0, (kind == .pouf ? -0.82 : -1.12) / scale) : goal
            let offset = approach - traveller.simdPosition
            let distance = simd_length(offset)
            var pose = CatMotion.idle
            var rate: Float = 1
            var jumpPhase: Float?
            if kind == .nudge, let start = jumpStart {
                visitTime += dt
                let t = min(1, visitTime / 0.32)
                traveller.simdPosition = start + (goal - start) * (1 - (1-t)*(1-t)) + SIMD3(0, 0.17*t*(1-t), 0)
                pose = .walk
                rate = 1.6
                if t >= 1 { endVisit() }
            } else if kind == .descend, let start = jumpStart {
                visitTime += dt
                let t = min(1, visitTime / 0.55)
                traveller.simdPosition = start + (goal - start) * t + SIMD3(0, 1.8 * t * (1-t), 0)
                turn(traveller, to: 0, step: dt * 1.6)
                pose = .pounce
                jumpPhase = t
                if t >= 1 {
                    let requested = nextVisit
                    traveller.simdPosition = goal
                    endVisit()
                    if let (kind, point) = requested { beginVisit(kind, at: point) }
                }
            } else if !arrived && jumpStart == nil && distance > 0.035 {
                let yaw = atan2(offset.x, offset.z)
                turn(traveller, to: yaw, step: dt)
                let alignment = max(0, cos(yaw - traveller.eulerAngles.y))
                let desired = min(high || distance > 1.3 ? 1.65 : 0.68, sqrt(4 * distance)) * alignment
                speed += min(2.6 * dt, max(-3 * dt, desired - speed))
                traveller.simdPosition += offset / distance * min(distance, speed * dt)
                pose = CatMotion.gait(speed: speed)
                rate = speed / (pose.strideSpeed ?? 1)
            } else if high && !arrived {
                let start = jumpStart ?? traveller.simdPosition
                jumpStart = start
                visitTime += dt
                let t = min(1, visitTime / 0.47)
                traveller.simdPosition = start + (goal - start) * t + SIMD3(0, 2.0 * t * (1-t), 0)
                turn(traveller, to: seatHeading, step: dt * 2)
                pose = .pounce
                jumpPhase = t
                if t >= 1 { arrived = true; visitTime = 0 }
            } else if !waypoints.isEmpty {
                if kind == .hide && returnPath.last != targetWorld { returnPath.append(targetWorld) }
                targetWorld = waypoints.removeFirst()
                arrived = false
                pose = .walk
            } else {
                if !arrived { arrived = true; speed = 0 }
                visitTime += dt
                switch kind {
                case .mouse, .descend: break
                case .leaveHide:
                    let requested = nextVisit
                    endVisit()
                    if let (kind, point) = requested { beginVisit(kind, at: point) }
                case .recall: endVisit()
                case .scratch:
                    pose = .scratch
                    if Int(visitTime / 0.52) != Int((visitTime - dt) / 0.52) { feedback("Scratch") }
                    if visitTime > 2.6 { endVisit() }
                case .nudge: break
                case .hide:
                    peekTime = max(0, peekTime - dt)
                    pose = peekTime > 0 ? .scan : .think
                    turn(traveller, to: high ? seatHeading : (targetWorld.x < 0 ? 1.25 : -1.25), step: dt)
                    if sign == nil { showSearchSign() }
                case .window, .sofa, .pouf:
                    pose = holdingCat || baseMotion == .purr ? .purr : .think
                    turn(traveller, to: seatHeading, step: dt)
                    if kind == .window, !holdingCat, let position = bird?.visiblePosition {
                        let local = traveller.simdConvertPosition(position, from: nil)
                        rig.gaze = [min(1,max(-1,local.x)), -min(1,max(0,local.y*0.45))]
                    }
                    if visitTime > 16 && !holdingCat { descend() }
                }
            }
            rig.set(pose, reduced: false)
            rig.advance(by: dt, strideRate: rate, leapPhase: jumpPhase, heading: traveller.eulerAngles.y)
        }

        private func descend() {
            if parent.reduceMotion || (traveller?.simdWorldPosition.y ?? 0) < 0.05 { endVisit(); return }
            guard let traveller else { return }
            sign?.removeFromParentNode()
            sign = nil
            jumpStart = traveller.simdPosition
            targetWorld = [traveller.simdWorldPosition.x, 0, visit == .pouf ? -0.82 : -1.02]
            visit = .descend
            visitTime = 0
            arrived = false
        }

        private static let searchCaption: UIImage = {
            let size = CGSize(width: 480, height: 96)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
                UIColor(white: 0.08, alpha: 0.92).setFill()
                ctx.fill(CGRect(origin: .zero, size: size))
                let text = "Найди кота" as NSString
                let style: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 64), .foregroundColor: UIColor.white]
                let bounds = text.size(withAttributes: style)
                text.draw(at: CGPoint(x: (size.width-bounds.width)/2, y: (size.height-bounds.height)/2), withAttributes: style)
            }
        }()

        private func showSearchSign() {
            guard let visitors else { return }
            let backing = SCNPlane(width: 1.58, height: 0.316)
            backing.firstMaterial?.diffuse.contents = Self.searchCaption
            backing.firstMaterial?.lightingModel = .constant
            let plate = SCNNode(geometry: backing)
            plate.name = "GalleryFrame"
            plate.simdPosition = visitors.captionAnchor
            view?.scene?.rootNode.addChildNode(plate)
            sign = plate
        }

        @objc func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
            guard parent.inRoom, parent.requestedMotion == nil, let view = gesture.view as? SCNView else { return }
            let point = gesture.location(in: view)
            guard let hit = view.hitTest(point, options: nil).first else { return }
            let p = hit.worldCoordinates
            if isCat(hit.node) {
                if visit == .hide { leaveHidingSpot(); feedback("Nudge") }
                else { beginVisit(.nudge, at: [p.x, p.y, p.z]) }
            } else if hit.node.name == "SittingRoom", abs(p.y) < 0.035,
                      CatRoomScenery.rugX.contains(p.x), CatRoomScenery.rugZ.contains(p.z) {
                beginVisit(.scratch, at: [p.x,0,p.z])
            }
        }

        @discardableResult
        private func moveToy(to point: CGPoint, in view: SCNView) -> Bool {
            guard !parent.reduceMotion, parent.requestedMotion == nil, baseMotion != .sleep else { return false }
            let near = view.unprojectPoint(SCNVector3(Float(point.x), Float(point.y), 0))
            let far = view.unprojectPoint(SCNVector3(Float(point.x), Float(point.y), 1))
            let dy = far.y - near.y
            guard dy < -0.001 else { return false }
            let t = (CatBallGame.radius * CatRoomScenery.kittenScale - near.y) / dy
            guard (0...1).contains(t) else { return false }
            let target = SIMD2(near.x + (far.x - near.x) * t, near.z + (far.z - near.z) * t)
            guard ballTouch != nil || (CatRoomScenery.rugX.contains(target.x) && CatRoomScenery.rugZ.contains(target.y)), let traveller else { return false }
            guard visit != .hide && visit != .leaveHide else { return false }
            endVisit()
            destination = nil
            if game.phase == .idle {
                game.startGuided(at: SIMD2(traveller.simdPosition.x, traveller.simdPosition.z),
                                 facing: traveller.eulerAngles.y)
            }
            game.guide(to: target / CatRoomScenery.kittenScale)
            return true
        }
        
        // ПОГЛАЖИВАНИЕ СВАЙПОМ: плавное мурчание и тактильный отклик
        @objc func handlePan(_ gesture: UIPanGestureRecognizer) {
            guard visit == nil || restingPlace != nil, parent.inRoom, parent.requestedMotion == nil, let view = gesture.view as? SCNView else { return }
            let point = gesture.location(in: view)
            if gesture.state == .began {
                // UIKit recognises a pan after movement. Hit-test the initial contact.
                let translation = gesture.translation(in: view)
                let origin = CGPoint(x: point.x - translation.x, y: point.y - translation.y)
                holdingCat = hitsCat(origin, in: view)
                if holdingCat { resetGame() }
                else if visit == nil && moveToy(to: origin, in: view) { ballTouch = point }
            }
            guard holdingCat else {
                if ballTouch != nil {
                    if gesture.state != .failed && gesture.state != .cancelled {
                        ballTouch = point
                        moveToy(to: point, in: view)
                    }
                    if gesture.state == .ended || gesture.state == .cancelled || gesture.state == .failed { ballTouch = nil }
                }
                return
            }
            rig?.gaze = [Float(point.x / max(view.bounds.width, 1) * 2 - 1),
                         Float(point.y / max(view.bounds.height, 1) * 2 - 1)]
            if gesture.state == .cancelled || gesture.state == .failed {
                holdingCat = false
                rig?.gaze = .zero
                CatPurrFeedback.shared.stop()
                return
            }
            let now = Date().timeIntervalSince1970
            if gesture.state == .began || (gesture.state == .changed && now - lastStroke > 0.12) {
                lastStroke = now
                CatPurrFeedback.shared.respond(for: 0.48)
            }
            
            if gesture.state == .ended {
                holdingCat = false
                rig?.gaze = .zero
                if now - lastPetTime > 1 {
                    lastPetTime = now
                    if let place = restingPlace { placeMemory.stroke(at: place) }
                    _ = TamagotchiManager.shared.petCat()
                }
            }
        }
        
        // ТАП: быстрое почесывание за ушком
        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard parent.inRoom, parent.requestedMotion == nil, let view = gesture.view as? SCNView else { return }
            let point = gesture.location(in: view)
            if visit == .hide && arrived {
                // Accept a tap on the silhouette even when a basket or cushion covers the frontmost mesh.
                let hits = view.hitTest(point, options: [.searchMode: SCNHitTestSearchMode.all.rawValue])
                if hits.contains(where: { $0.node.name == "BritishKittenSkin" }) {
                    leaveHidingSpot()
                    feedback("Nudge")
                } else if hits.first?.node.name == "GalleryFrame" {
                    peekTime = 1.7
                    CatPurrFeedback.shared.respond(for: 0.42)
                }
                return
            }
            let hit = view.hitTest(point, options: nil).first
            if hit?.node.name == "GalleryFrame" {
                beginVisit(.hide)
                return
            }
            if hit?.node.name == "MouseDoor" {
                beginVisit(.mouse)
                return
            }
            if let node = hit?.node, bird?.owns(node) == true {
                if visit == .window { bird?.fly(reducedMotion: parent.reduceMotion) }
                else { beginVisit(.window) }
                return
            }
            if !isCat(hit?.node) {
                if let hit, hit.node.name == "SittingRoom" {
                    let p = hit.worldCoordinates
                    if hypot(p.x - RoomVisitors.poufX, p.z + 1.75) < 0.36 && p.y > 0.05 {
                        beginVisit(.pouf)
                        return
                    }
                    let local = SIMD3<Float>(p.x, p.y, p.z + 2.75) / 1.23 - SIMD3(0,0,2.75)
                    if (-1.89...0.77).contains(local.x), (1.10...2.90).contains(local.y), local.z < -2.70 {
                        if visit == .window { bird?.fly(reducedMotion: parent.reduceMotion) }
                        else { beginVisit(.window) }
                        return
                    }
                    if abs(local.x - 1.44) < 0.38 && abs(local.z + 2.35) < 0.50 && local.y > 0.04 {
                        if let on = CatRoomScenery.toggleLamp(in: view.scene) {
                            UserDefaults.standard.set(on, forKey: "aicat.lampOn")
                        }
                        return
                    }
                    if (-2.12...0.51).contains(local.x), (-2.94 ... -1.91).contains(local.z), local.y > 0.08 {
                        if visit != .hide { beginVisit(.sofa, at: [p.x,p.y,p.z]) }
                        return
                    }
                }
                guard visit != .hide else { return }
                moveToy(to: point, in: view)
                return
            }
            let now = Date().timeIntervalSince1970
            if visit == .hide { leaveHidingSpot(); feedback("Nudge"); return }
            guard now - lastPetTime > 1 else { return }
            lastPetTime = now
            if let place = restingPlace { placeMemory.stroke(at: place) }
            _ = TamagotchiManager.shared.petCat()
        }
    }
}
