import Foundation

public enum PetState: String, Equatable, Sendable {
    case awake
    case curious
    case happy
    case satisfied
    case music
    case worried
    case focused
    case dozing
    case sleeping
}

public enum PetMusicPose: Int, CaseIterable, Equatable, Sendable {
    case microphone = 0
    case hum = 1
    case sideSing = 2
    case squint = 3
    case highNote = 4
    case smile = 5
}

public enum PetProp: Equatable, Sendable {
    case battery
    case fan
    case blanket
}

public struct PetEye: Equatable, Sendable {
    public var height: Double
    public var spread: Double
    public var curve: Double
    public var y: Double
    public var tilt: Double

    public static func open(_ height: Double) -> PetEye {
        PetEye(height: height, spread: 0, curve: 0, y: 0, tilt: 0)
    }

    public static func arc(spread: Double, curve: Double) -> PetEye {
        PetEye(height: 0, spread: spread, curve: curve, y: 0, tilt: 0)
    }

    public mutating func follow(_ goal: PetEye, dt: Double) {
        height = approach(height, goal.height, speed: 17.0, dt: dt)
        spread = approach(spread, goal.spread, speed: 17.0, dt: dt)
        curve = approach(curve, goal.curve, speed: 17.0, dt: dt)
        y = approach(y, goal.y, speed: 12.0, dt: dt)
        tilt = approach(tilt, goal.tilt, speed: 12.0, dt: dt)
    }
}

/// Pure Swift port of Daozai's expressive island mascot (`src/pet.rs`).
public struct PetEngine: Equatable, Sendable {
    public var state: PetState = .awake
    public var reactionState: PetState? = nil
    public var reactionRemaining: Double = 0
    public var age: Double = 0
    public var musicAge: Double = 0
    public var leftEye: PetEye = .open(4.4)
    public var rightEye: PetEye = .open(4.4)
    public var gazeX: Double = 0
    public var gazeY: Double = 0
    public var yOffset: Double = 0

    public var lowBattery: Bool = false
    public var highCPU: Bool = false
    public var isNight: Bool = false

    public init() {}

    public mutating func updateEnvironment(lowBattery: Bool, cpuUsage: Double, hour: Int) {
        self.lowBattery = lowBattery
        let threshold = highCPU ? 75.0 : 85.0
        self.highCPU = cpuUsage >= threshold
        self.isNight = !(6..<23).contains(hour)
    }

    public mutating func react(_ next: PetState, duration: Double = 2.6) {
        reactionState = next
        reactionRemaining = duration
        age = 0
    }

    public var activeProp: PetProp? {
        switch state {
        case .worried where lowBattery:
            return .battery
        case .awake where highCPU, .curious where highCPU:
            return .fan
        case .dozing where isNight, .sleeping where isNight:
            return .blanket
        default:
            return nil
        }
    }

    public var musicPose: PetMusicPose {
        let index = Int(musicAge / 12.0) % PetMusicPose.allCases.count
        return PetMusicPose(rawValue: index) ?? .microphone
    }

    public static func pointerGaze(dx: Double, dy: Double) -> (Double, Double) {
        let scale = sqrt(dx * dx + dy * dy + 76.0 * 76.0)
        return (4.5 * dx / scale, 2.5 * dy / scale)
    }

    public mutating func step(
        baseState: PetState,
        time t: Double,
        dt: Double,
        targetGaze: (Double, Double),
        visible: Bool
    ) {
        if visible, reactionRemaining > 0 {
            reactionRemaining -= dt
            if reactionRemaining <= 0 {
                reactionRemaining = 0
                reactionState = nil
            }
        }

        let desired = reactionState ?? baseState
        if desired != state {
            state = desired
            age = 0
        }
        if visible {
            age += dt
        }
        if state == .music && visible {
            musicAge += dt
        }

        var goalL = PetEye.open(4.4)
        var goalR = PetEye.open(4.4)
        var goalY = sin(t * 1.7) * 0.35
        var look = targetGaze

        switch state {
        case .awake:
            break
        case .curious:
            goalL.height = 5.6
            goalR.height = 6.3
            goalL.y = 0.6
            goalR.y = -0.6
        case .happy:
            goalL = .arc(spread: 2.6, curve: -1.8)
            goalR = .arc(spread: 2.6, curve: -1.8)
            goalY = -abs(sin(age * 7.5)) * 2.0 * exp(-age * 0.65)
        case .satisfied:
            goalL = .arc(spread: 2.2, curve: -1.2)
            goalR = .arc(spread: 2.2, curve: -1.2)
            goalY = sin(age * 8.0) * 1.2 * exp(-age * 0.8)
        case .music:
            let sway = sin(musicAge * 1.4)
            look = (0, 0)
            goalY = -0.5 + sway * 0.25
            switch musicPose {
            case .microphone:
                goalL = .arc(spread: 2.5, curve: 0.7)
                goalR = .arc(spread: 2.5, curve: 0.7)
            case .hum:
                goalL = .arc(spread: 2.5, curve: 0.7)
                goalR = .arc(spread: 2.5, curve: 0.7)
                goalY = sway * 0.3
            case .sideSing:
                goalL = .open(1.6)
                goalR = .open(1.6)
                goalL.y = -0.5
                goalR.y = 0.5
                look = (0.4, 0)
                goalY = sway * 0.35
            case .squint:
                goalL = .arc(spread: 1.6, curve: 0.0)
                goalR = .arc(spread: 1.6, curve: 0.0)
                goalY = sway * 0.45
            case .highNote:
                goalL = .arc(spread: 2.3, curve: -0.7)
                goalR = .arc(spread: 2.3, curve: -0.7)
                goalL.tilt = -0.3
                goalR.tilt = 0.3
                goalY = -1.5 + sway * 0.2
            case .smile:
                goalL = .arc(spread: 2.3, curve: -0.8)
                goalR = .arc(spread: 2.3, curve: -0.8)
                goalL.y = -0.5
                goalR.y = 0.5
                look = (sway * 0.5, 0)
            }
        case .worried:
            goalL = PetEye(height: 2.8, spread: -0.6, curve: 0, y: 0.4, tilt: -0.7)
            goalR = PetEye(height: 1.8, spread: 0.6, curve: 0, y: 1.0, tilt: 0.7)
        case .focused:
            goalL = .open(1.8)
            goalR = .open(1.8)
            look = (targetGaze.0 * 0.2, 0)
            goalY = 0
        case .dozing:
            goalL = .open(0.6)
            goalR = .open(0.6)
            goalY = 1.0
            look = (0, 0)
        case .sleeping:
            goalL = .arc(spread: 2.4, curve: 1.0)
            goalR = .arc(spread: 2.4, curve: 1.0)
            goalY = 0.8 + sin(t * 1.2) * 0.4
            look = (0, 0)
        }

        switch activeProp {
        case .battery:
            look = (targetGaze.0 * 0.45, 0.25)
            goalY = -1.0
        case .fan:
            look = (-2.4 + targetGaze.0 * 0.4, targetGaze.1 * 0.55)
            goalR.height *= 0.55
        default:
            break
        }

        // Natural blinking in awake/curious/focused/worried states
        if [.awake, .curious, .focused, .worried].contains(state) {
            let cycle = floor(t / 5.6)
            let start = 2.0 + hash01(UInt64(max(0, cycle))) * 2.7
            let phase = t.truncatingRemainder(dividingBy: 5.6)
            let blink = (phase - start) / 0.18
            if blink >= 0 && blink <= 1 {
                let factor = 1.0 - sin(blink * .pi)
                goalL.height *= factor
                goalR.height *= factor
            }
        }

        let eyeDT = state == .music ? dt * 0.25 : dt
        leftEye.follow(goalL, dt: eyeDT)
        rightEye.follow(goalR, dt: eyeDT)
        gazeX = approach(gazeX, look.0, speed: 15.0, dt: dt)
        gazeY = approach(gazeY, look.1, speed: 15.0, dt: dt)
        yOffset = approach(yOffset, goalY, speed: 14.0, dt: dt)
    }
}

private func approach(_ current: Double, _ target: Double, speed: Double, dt: Double) -> Double {
    let factor = 1.0 - exp(-speed * max(0, dt))
    return current + (target - current) * factor
}

private func hash01(_ n: UInt64) -> Double {
    var x = n &+ 0x9E37_79B9_7F4A_7C15
    x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
    x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
    x = x ^ (x >> 31)
    return Double(x & 0xFFFF) / 65535.0
}
