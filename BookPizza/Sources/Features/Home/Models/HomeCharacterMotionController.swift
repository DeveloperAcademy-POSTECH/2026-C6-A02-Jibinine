import CoreMotion
import Observation
import UIKit

@MainActor
@Observable
final class HomeCharacterMotionController {
    private(set) var pizzaReady = false
    private(set) var pizzaPhysics = HomeShakePizzaPhysics()

    func dragPizza(to location: CGPoint) { pizzaPhysics.drag(to: location) }
    func releasePizza(velocity: CGVector = .zero) { pizzaPhysics.release(velocity: velocity) }
    @ObservationIgnored private var strongShakes: [TimeInterval] = []
    @ObservationIgnored private var pizzaCooldown: TimeInterval = 0

    func scatterPizza() {
        pizzaReady = false
        strongShakes = []
        pizzaCooldown = CACurrentMediaTime() + 3
        physics.scatterFromPizza(center: pizzaPhysics.position)
        bodies = physics.bodies
    }

    private(set) var bodies: [HomeCharacterPhysics.Body] = []
    @ObservationIgnored private var physics = HomeCharacterPhysics()
    @ObservationIgnored private var displayLink: CADisplayLink?
    @ObservationIgnored private var lastTimestamp: TimeInterval?
    @ObservationIgnored private var lastShakeTimestamp: TimeInterval = -.infinity
    @ObservationIgnored private let sensorOwner = UUID()
    @ObservationIgnored private var dragOffset = CGSize.zero
    @ObservationIgnored private var lastDragPoint: CGPoint?
    @ObservationIgnored private var lastDragTime: Date?

    func beginDrag(index: Int, location: CGPoint, in size: CGSize) {
        start(in: size)
        guard bodies.indices.contains(index) else { return }
        let center = bodies[index].position
        dragOffset = CGSize(width: center.x - location.x, height: center.y - location.y)
        lastDragPoint = center
        lastDragTime = nil
        physics.beginDrag(index: index)
    }

    func moveDrag(to location: CGPoint, time: Date) {
        guard let previous = lastDragPoint else { return }
        let point = CGPoint(x: location.x + dragOffset.width, y: location.y + dragOffset.height)
        let velocity = lastDragTime.map { previousTime in
            let elapsed = max(1.0 / 240, time.timeIntervalSince(previousTime))
            return CGVector(dx: (point.x - previous.x) / elapsed, dy: (point.y - previous.y) / elapsed)
        } ?? .zero
        physics.moveDrag(to: point, velocity: velocity)
        bodies = physics.bodies
        lastDragPoint = point
        lastDragTime = time
    }

    func endDrag(velocity: CGVector? = nil) {
        let stale = lastDragTime.map { Date().timeIntervalSince($0) > 0.15 } ?? true
        physics.endDrag(cancelled: velocity == nil && stale, velocity: velocity)
        bodies = physics.bodies
        lastDragPoint = nil
        lastDragTime = nil
    }

    func resize(in size: CGSize) {
        physics.resize(to: size, isPhone: AppLayout.isPhone)
        pizzaPhysics.resize(to: size)
        bodies = physics.bodies
    }

    func start(in size: CGSize, resetMomentum: Bool = false) {
        resize(in: size)
        if resetMomentum {
            physics.settleAtRest()
            bodies = physics.bodies
            lastShakeTimestamp = CACurrentMediaTime() + 0.25
        }
        guard displayLink == nil else { return }
        HomeCharacterMotionSensor.shared.start(owner: sensorOwner)
        lastTimestamp = nil
        let link = CADisplayLink(target: DisplayLinkTarget(owner: self), selector: #selector(DisplayLinkTarget.tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func arrange(in size: CGSize, selectedIndex: Int, compact: Bool, isPhone: Bool = false, recommendationHeight: CGFloat? = nil) {
        stop()
        physics.resize(to: size, isPhone: AppLayout.isPhone)
        physics.arrange(selectedIndex: selectedIndex, compact: compact, isPhone: isPhone, recommendationHeight: recommendationHeight)
        // 선택 전 표시 위치에서 고정 배치로 애니메이션하고, 해제할 때도 이 상태에서 다시 시작한다.
        bodies = physics.bodies
    }

    func stop() {
        pizzaReady = false
        strongShakes = []
        physics.endDrag(cancelled: true)
        lastDragPoint = nil
        lastDragTime = nil
        displayLink?.invalidate()
        displayLink = nil
        lastTimestamp = nil
        HomeCharacterMotionSensor.shared.stop(owner: sensorOwner)
    }

    private func tick(_ link: CADisplayLink) {
        defer { lastTimestamp = link.timestamp }
        guard let lastTimestamp else { return }
        let sensor = HomeCharacterMotionSensor.shared.manager
        var acceleration = CGVector(dx: 0, dy: 1)
        if let data = sensor.deviceMotion {
            // 기기를 가속하면 캐릭터는 관성으로 반대쪽에 밀리고, 이후 중력을 따라 굴러간다.
            let interfaceOrientation = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive }?.interfaceOrientation ?? .portrait
            let orientation: HomeCharacterMotionInput.Orientation
            switch interfaceOrientation {
            case .landscapeLeft: orientation = .landscapeLeft
            case .landscapeRight: orientation = .landscapeRight
            case .portraitUpsideDown: orientation = .upsideDown
            default: orientation = .portrait
            }
            acceleration = HomeCharacterMotionInput.acceleration(
                gravity: CGVector(dx: data.gravity.x, dy: data.gravity.y),
                userAcceleration: CGVector(dx: data.userAcceleration.x, dy: data.userAcceleration.y),
                orientation: orientation
            )
            let shakeIntensity = sqrt(pow(data.userAcceleration.x, 2) + pow(data.userAcceleration.y, 2) + pow(data.userAcceleration.z, 2))
            if !pizzaReady, shakeIntensity >= 1.2, link.timestamp - lastShakeTimestamp >= 0.22 {
                let direction = HomeCharacterMotionInput.acceleration(
                    gravity: .zero,
                    userAcceleration: CGVector(dx: data.userAcceleration.x, dy: data.userAcceleration.y),
                    orientation: orientation
                )
                physics.applyShake(direction: direction, intensity: shakeIntensity)
                lastShakeTimestamp = link.timestamp
                if shakeIntensity >= 1.65, link.timestamp > pizzaCooldown, physics.draggedIndex == nil {
                    strongShakes.removeAll { link.timestamp - $0 > 2.5 }
                    strongShakes.append(link.timestamp)
                    if strongShakes.count >= 4 {
                        pizzaPhysics.reset(in: physics.size)
                        pizzaReady = true
                        strongShakes = []
                    }
                }
            }
        }
        if pizzaReady {
            pizzaPhysics.step(deltaTime: link.timestamp - lastTimestamp, acceleration: acceleration)
            return
        }
        physics.step(deltaTime: link.timestamp - lastTimestamp, acceleration: acceleration)
        bodies = physics.bodies
    }

    /// CADisplayLink가 컨트롤러를 강하게 붙잡아 화면 이탈 후 남지 않게 한다.
    private final class DisplayLinkTarget: NSObject {
        weak var owner: HomeCharacterMotionController?
        init(owner: HomeCharacterMotionController) { self.owner = owner }
        @objc func tick(_ link: CADisplayLink) {
            guard let owner else { link.invalidate(); return }
            owner.tick(link)
        }
    }
}

/// 앱에서 CMMotionManager는 하나만 생성한다. 이전 화면의 종료가 새 화면의 센서를 끄지 않도록 소유자를 확인한다.
@MainActor
private final class HomeCharacterMotionSensor {
    static let shared = HomeCharacterMotionSensor()
    let manager = CMMotionManager()
    private var owner: UUID?

    func start(owner: UUID) {
        self.owner = owner
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60
        manager.startDeviceMotionUpdates()
    }

    func stop(owner: UUID) {
        guard self.owner == owner else { return }
        manager.stopDeviceMotionUpdates()
        self.owner = nil
    }
}
