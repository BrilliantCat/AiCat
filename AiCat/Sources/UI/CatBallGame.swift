import Foundation

/// A single ball in floor coordinates (X, Z). Its motion is independent of the kitten's skeleton.
struct CatBallGame {
    enum Phase { case idle, waiting, chasing, intercepting, braking, batting, rollingAway }
    static let radius: Float = 0.095
    static let runSpeed: Float = 3.35
    private static let paw = SIMD2<Float>(0.163, 0.72)
    private(set) var phase: Phase = .idle
    private(set) var ball = SIMD2<Float>.zero
    private(set) var position = SIMD2<Float>.zero
    private(set) var heading: Float = 0
    private(set) var strideRate: Float = 0
    private(set) var hits = 0
    private var velocity = SIMD2<Float>.zero
    private var drag: Float = 2.2
    private var speed: Float = 0
    private var battingTime: Float = 0
    private var leapTime: Float = 0
    private var leapt = false
    private var fastThrow = false
    private var landing = SIMD2<Float>.zero
    private var launch = SIMD2<Float>.zero
    private var brakeTime: Float = 0
    var leapPhase: Float? { leapTime > 0 ? 1 - leapTime / 0.46 : nil }
    var leapHeight: Float {
        guard let phase = leapPhase else { return 0 }
        // The hind legs load before takeoff; the forelegs absorb the landing.
        let flight = max(0, min(1, (phase - 0.15) / 0.61))
        return 1.68 * flight * (1 - flight)
    }
    private var repeats = false
    private var guided = false
    private var approach = SIMD2<Float>(0, 1)

    private func length(_ offset: SIMD2<Float>) -> Float {
        hypot(offset.x, offset.y)
    }

    private mutating func chooseApproach(to landing: SIMD2<Float>) {
        leapTime = 0
        leapt = false
        fastThrow = length(velocity) > 3
        let delta = landing - position
        if length(delta) > 0.035 { approach = delta / length(delta) }
        let stand = (landing - approach * length(Self.paw)) * CatRoomScenery.kittenScale
        if abs(stand.x) > 1.88 || stand.y < -0.71 || stand.y > 0.99 {
            let inwardStart = landing - SIMD2<Float>(0, 0.11) / CatRoomScenery.kittenScale
            if length(inwardStart) > 0.035 { approach = inwardStart / length(inwardStart) }
        }
    }

    mutating func start(at cat: SIMD2<Float>, facing yaw: Float, target: SIMD2<Float>? = nil, repeats: Bool, tempo: Float = 2.2) {
        position = cat
        heading = yaw
        hits = 0
        speed = 0
        self.repeats = repeats
        ball = Self.onRug(cat + SIMD2<Float>(sin(yaw), cos(yaw)) * 0.73)
        throwBall(towards: target ?? nextTarget, tempo: tempo)
    }

    mutating func stop() { self = Self() }

    mutating func startGuided(at cat: SIMD2<Float>, facing yaw: Float) {
        self = Self()
        position = cat
        heading = yaw
        ball = Self.onRug(cat + rotatedPaw)
        guided = true
        phase = .waiting
    }

    mutating func guide(to target: SIMD2<Float>) {
        let next = Self.onRug(target)
        if guided && next == ball { return }
        ball = next
        guided = true
        repeats = false
        velocity = .zero
        if phase == .intercepting { return }
        if phase == .batting || phase == .waiting {
            if length(ball - position - rotatedPaw) <= Self.radius { return }
        }
        chooseApproach(to: ball)
        fastThrow = length(ball - position) > 1.8
        battingTime = 0
        phase = .chasing
    }

    mutating func throwBall(towards target: SIMD2<Float>, tempo: Float = 2.2) {
        let end = Self.onRug(target)
        // With exponential drag the time integral of velocity is the throw distance.
        drag = min(4, max(0.9, tempo))
        velocity = (end - ball) * drag
        // Once airborne the kitten cannot steer to a redirected ball.
        if phase == .intercepting { return }
        chooseApproach(to: end)
        battingTime = 0
        phase = .chasing
    }

    private var nextTarget: SIMD2<Float> {
        let depths: [Float] = [1.45, -0.86, 2.72, 0.18]
        return SIMD2<Float>(ball.x >= 0 ? -2.85 : 2.85, depths[hits % depths.count]) / CatRoomScenery.kittenScale
    }

    private static func onRug(_ p: SIMD2<Float>) -> SIMD2<Float> {
        // The playable floor stays the same width when the kitten is resized.
        let scale = CatRoomScenery.kittenScale
        let floor = p * scale
        let x = CatRoomScenery.rugX, z = CatRoomScenery.rugZ
        let margin = Self.radius * scale
        return SIMD2(min(x.upperBound-margin, max(x.lowerBound+margin, floor.x)),
                     min(z.upperBound-margin, max(z.lowerBound+margin, floor.y))) / scale
    }

    mutating func advance(by dt: Float) {
        guard phase != .idle, phase != .waiting, dt > 0 else { return }
        leapTime = max(0, leapTime - dt)
        let decay = exp(-drag * dt)
        ball += velocity * ((1 - decay) / drag)
        velocity *= decay
        if phase == .intercepting {
            let t = 1 - leapTime / 0.46
            position = launch + (landing - launch) * t
            if leapTime == 0 {
                let pad = position + rotatedPaw
                if length(pad - ball) <= Self.radius {
                    // Pin the rolling ball under the paw before batting it away.
                    velocity = .zero
                    speed = 0
                    strideRate = 0
                    battingTime = 0
                    phase = .batting
                } else {
                    brakeTime = 0.22
                    phase = .braking
                }
            }
            return
        }
        if phase == .braking {
            brakeTime -= dt
            speed = max(0, speed - 10 * dt)
            position = Self.onRug(position + SIMD2(sin(heading), cos(heading)) * speed * dt)
            strideRate = speed / Self.runSpeed
            if brakeTime <= 0 {
                chooseApproach(to: ball + velocity / drag)
                leapt = true
                phase = .chasing
            }
            return
        }
        if phase == .rollingAway {
            if length(velocity) < 0.12 { phase = .idle }
            return
        }
        if phase == .batting {
            let previousTime = battingTime
            battingTime += dt
            if previousTime < 0.46 && battingTime >= 0.46 {
                hits += 1
                if !guided && (repeats || fastThrow) {
                    drag = 2.2
                    velocity = (nextTarget - ball) * drag
                }
            }
            if battingTime >= 0.72 {
                if repeats {
                    chooseApproach(to: ball + velocity / drag)
                    phase = .chasing
                } else { phase = guided ? .waiting : .rollingAway }
            }
            return
        }

        // Approach from the side of the rug occupied by the cat, leaving space for the reaching paw.
        let yaw = atan2(approach.x, approach.y) - atan2(Self.paw.x, Self.paw.y)
        let lead = fastThrow && !leapt ? velocity * ((1 - exp(-drag * 0.32)) / drag) : .zero
        let stand = ball + lead - approach * length(Self.paw)
        let offset = stand - position
        let distance = length(offset)
        let direction = distance > 0.0001 ? offset / distance : approach
        let aim = distance > 0.13 ? atan2(direction.x, direction.y) : yaw
        let delta = atan2(sin(aim - heading), cos(aim - heading))
        heading += delta * min(1, dt * 8)
        let desiredSpeed = min(Self.runSpeed, sqrt(11 * distance)) * max(0, cos(delta))
        speed += max(-7 * dt, min(6 * dt, desiredSpeed - speed))
        let step = min(speed * dt, distance)
        if fastThrow && !leapt && distance < 1.55 && speed > 1.65 && cos(delta) > 0.8 {
            leapt = true
            leapTime = 0.46
            launch = position
            // Commit to the current estimate. A late change of direction can beat the jump.
            let forecast = ball + velocity * ((1 - exp(-drag * 0.46)) / drag)
            let travel = forecast - rotatedPaw - launch
            landing = Self.onRug(launch + travel * min(1, speed * 0.46 / max(0.001, length(travel))))
            phase = .intercepting
            return
        }
        position += direction * step
        strideRate = step / (dt * Self.runSpeed)
        let paw = position + rotatedPaw
        // Account for the ball still coasting while the foreleg extends.
        let contact = ball + velocity * ((1 - exp(-drag * 0.46)) / drag)
        if distance < 0.05 && length(velocity) < 0.36 && length(contact - paw) < Self.radius && length(ball - paw) <= Self.radius {
            velocity = .zero
            speed = 0
            strideRate = 0
            battingTime = 0
            phase = .batting
        }
    }

    private var rotatedPaw: SIMD2<Float> {
        SIMD2(Self.paw.x * cos(heading) + Self.paw.y * sin(heading),
              -Self.paw.x * sin(heading) + Self.paw.y * cos(heading))
    }

}
