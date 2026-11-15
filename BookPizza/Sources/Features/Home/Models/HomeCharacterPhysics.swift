import CoreGraphics
import Foundation

/// 여섯 원형 캐릭터의 2D 운동. 센서·화면 갱신과 분리해 같은 입력으로 재현할 수 있다.
nonisolated struct HomeCharacterPhysics {
    struct Body {
        var position: CGPoint
        var velocity: CGVector = .zero
        var angle: Double
        var spin: Double = 0
        var mass: CGFloat = 1
        var restitution: CGFloat = 0.74
        var throwTimeRemaining: CGFloat = 0
    }

    private(set) var bodies: [Body] = []
    private(set) var size: CGSize = .zero
    private(set) var radius: CGFloat = 1
    private(set) var isPhone = false
    private(set) var draggedIndex: Int?
    private var releaseVelocity: CGVector = .zero

    mutating func beginDrag(index: Int) {
        guard bodies.indices.contains(index) else { return }
        endDrag(cancelled: true)
        draggedIndex = index
        bodies[index].velocity = .zero
        bodies[index].spin = 0
        bodies[index].throwTimeRemaining = 0
    }

    mutating func moveDrag(to point: CGPoint, velocity: CGVector) {
        guard let index = draggedIndex, point.x.isFinite, point.y.isFinite,
              velocity.dx.isFinite, velocity.dy.isFinite else { return }
        bodies[index].position = point
        let limit = max(size.width, size.height) * 2.8
        let factor = min(1, limit / max(1, hypot(velocity.dx, velocity.dy)))
        releaseVelocity = CGVector(dx: velocity.dx * factor, dy: velocity.dy * factor)
        // 잡힌 몸체는 적분하지 않지만, 손의 속도는 다른 캐릭터와의 충돌에 전달한다.
        bodies[index].velocity = releaseVelocity
        for _ in 0..<10 { confine(); resolveContacts() }
        confine()
    }

    mutating func endDrag(cancelled: Bool = false, velocity: CGVector? = nil) {
        guard let index = draggedIndex else { return }
        let input = velocity ?? releaseVelocity
        let speed = hypot(input.dx, input.dy)
        let limit = max(size.width, size.height) * 2.8
        let scale = min(1, limit / max(1, speed))
        let valid = !cancelled && input.dx.isFinite && input.dy.isFinite
        bodies[index].velocity = valid ? CGVector(dx: input.dx * scale, dy: input.dy * scale) : .zero
        bodies[index].spin = valid ? Double(bodies[index].velocity.dx / max(radius, 1)) * 12 : 0
        // 던진 캐릭터만 잠깐 중력 영향을 줄여 손을 뗀 방향의 관성을 유지한다.
        // 속도를 증폭하지 않으므로 주변 캐릭터에 전달되는 충돌 힘은 기존과 같다.
        bodies[index].throwTimeRemaining = valid && speed > 120 ? 0.65 : 0
        draggedIndex = nil
        releaseVelocity = .zero
    }

    private static func material(for character: RoomCardCharacter) -> (mass: CGFloat, restitution: CGFloat) {
        switch character {
        case .tomato: (0.96, 0.62)
        case .mushroom: (1.2, 0.48)
        case .basil: (0.64, 0.78)
        case .olive: (0.88, 0.66)
        case .pineapple: (1.08, 0.56)
        case .shrimp: (0.52, 0.86)
        }
    }

    mutating func resize(to newSize: CGSize, isPhone: Bool = false) {
        guard newSize.width > 0, newSize.height > 0, (newSize != size || isPhone != self.isPhone) else { return }
        let previousSize = size
        endDrag(cancelled: true)
        size = newSize
        self.isPhone = isPhone
        radius = HomeCharacterGeometry.physicsRadius(in: size, isPhone: isPhone)
        if bodies.isEmpty {
            bodies = (0..<6).map { index in
                let material = Self.material(for: RoomCardCharacter.homeDisplayOrder[index])
                return Body(position: CGPoint(x: HomeCharacterGeometry.position(for: index, in: size, selectedIndex: nil, compact: false, isPhone: isPhone).x,
                                               y: size.height * (index.isMultiple(of: 2) ? 0.4 : 0.65)),
                            angle: HomeCharacterGeometry.angle(for: index),
                            mass: material.mass, restitution: material.restitution)
            }
        } else {
            for index in bodies.indices {
                bodies[index].position.x *= size.width / previousSize.width
                bodies[index].position.y *= size.height / previousSize.height
            }
        }
        // 초기 배치나 창 크기 변경에서 생긴 겹침도 속도를 주지 않고 풀어 준다.
        for _ in 0..<20 { resolveContacts(); confine() }
    }

    /// 선택 해제 시 과거의 공중 위치와 속도로 돌아가지 않고, 정렬된 자세에서 다시 움직인다.
    mutating func arrange(selectedIndex: Int, compact: Bool, isPhone: Bool = false, recommendationHeight: CGFloat? = nil) {
        endDrag(cancelled: true)
        for index in bodies.indices {
            bodies[index].position = HomeCharacterGeometry.position(for: index, in: size, selectedIndex: selectedIndex,
                                                                   compact: compact, isPhone: isPhone, recommendationHeight: recommendationHeight)
            bodies[index].angle = HomeCharacterGeometry.angle(for: index, nearest: bodies[index].angle)
            bodies[index].velocity = .zero
            bodies[index].spin = 0
            bodies[index].throwTimeRemaining = 0
        }
    }

    mutating func scatterFromPizza(center: CGPoint? = nil) {
        settleAtRest()
        let center = center ?? CGPoint(x: size.width / 2, y: size.height * 0.55)
        for index in bodies.indices {
            let angle = CGFloat(index) * .pi / 3
            bodies[index].position = CGPoint(x: center.x + cos(angle) * radius * 2,
                                              y: center.y + sin(angle) * radius * 2)
            bodies[index].velocity = CGVector(dx: cos(angle) * 450, dy: sin(angle) * 450 - 180)
            bodies[index].throwTimeRemaining = 0.65
        }
        confine()
    }

    mutating func settleAtRest() {
        endDrag(cancelled: true)
        for index in bodies.indices {
            bodies[index].velocity = .zero
            bodies[index].spin = 0
            bodies[index].throwTimeRemaining = 0
        }
        for _ in 0..<120 { resolveContacts(); confine() }
        for index in bodies.indices { bodies[index].velocity = .zero }
    }

    mutating func step(deltaTime: TimeInterval, acceleration: CGVector) {
        guard !bodies.isEmpty, deltaTime.isFinite, deltaTime > 0,
              acceleration.dx.isFinite, acceleration.dy.isFinite else { return }
        // 화면이 멈췄다가 돌아와도 한 번에 멀리 이동하지 않도록 시간을 제한하고 세분한다.
        let elapsed = min(deltaTime, 1.0 / 20)
        let count = max(1, Int(ceil(elapsed / (1.0 / 120))))
        let dt = CGFloat(elapsed / Double(count))
        let strength = max(size.width, size.height) * 4.4
        for _ in 0..<count {
            for index in bodies.indices {
                if index == draggedIndex { continue }
                var body = bodies[index]
                let gravityScale: CGFloat = body.throwTimeRemaining > 0 ? 0.25 : 1
                body.throwTimeRemaining = max(0, body.throwTimeRemaining - dt)
                body.velocity.dx += min(10, max(-10, acceleration.dx)) * strength * dt * gravityScale
                body.velocity.dy += min(10, max(-10, acceleration.dy)) * strength * dt * gravityScale
                let damping = pow(0.93, dt)
                body.velocity.dx *= damping
                body.velocity.dy *= damping
                let speed = hypot(body.velocity.dx, body.velocity.dy)
                let limit = max(size.width, size.height) * 3.4
                if speed > limit {
                    body.velocity.dx *= limit / speed
                    body.velocity.dy *= limit / speed
                }
                body.position.x += body.velocity.dx * dt
                body.position.y += body.velocity.dy * dt
                body.spin *= pow(0.35, Double(dt))
                body.angle += Double(body.velocity.dx * dt / radius) * 180 / .pi + body.spin * Double(dt)
                bodies[index] = body
            }
            for _ in 0..<10 { resolveContacts(); confine() }
        }
    }

    /// 강한 흔들림의 순간 힘. 같은 방향으로만 뭉치지 않도록 약간의 위쪽 튕김과 회전도 준다.
    mutating func applyShake(direction: CGVector, intensity: CGFloat) {
        guard !bodies.isEmpty, intensity.isFinite, intensity >= 1.2,
              direction.dx.isFinite, direction.dy.isFinite else { return }
        let amount = min(intensity, 3.5)
        let speed = max(size.width, size.height) * (0.4 + amount * 0.55)
        let length = hypot(direction.dx, direction.dy)
        for index in bodies.indices {
            if index == draggedIndex { continue }
            let sign: CGFloat = index.isMultiple(of: 2) ? -1 : 1
            let dx = length > 0.05 ? direction.dx / length : sign * 0.7
            let dy = length > 0.05 ? direction.dy / length : -0.7
            let variation = 0.88 + CGFloat(index) * 0.045
            let response = 1 / sqrt(bodies[index].mass)
            bodies[index].velocity.dx += speed * (dx * variation + sign * 0.12) * response
            bodies[index].velocity.dy += speed * (dy * variation - 0.4) * response
            bodies[index].spin = Double(sign * response) * min(1000, Double(amount) * 360)
        }
    }

    private mutating func resolveContacts() {
        for first in bodies.indices {
            for second in bodies.indices where second > first {
                var a = bodies[first]
                var b = bodies[second]
                let dx = b.position.x - a.position.x
                let dy = b.position.y - a.position.y
                let distance = hypot(dx, dy)
                guard distance < radius * 2 else { continue }
                let nx: CGFloat = distance > 0.001 ? dx / distance : 1
                let ny: CGFloat = distance > 0.001 ? dy / distance : 0
                let inverseA: CGFloat = first == draggedIndex ? 0 : 1 / a.mass
                let inverseB: CGFloat = second == draggedIndex ? 0 : 1 / b.mass
                let correction = (radius * 2 - distance) / (inverseA + inverseB)
                a.position.x -= nx * correction * inverseA
                a.position.y -= ny * correction * inverseA
                b.position.x += nx * correction * inverseB
                b.position.y += ny * correction * inverseB
                let approachingSpeed = (b.velocity.dx - a.velocity.dx) * nx + (b.velocity.dy - a.velocity.dy) * ny
                if approachingSpeed < 0 {
                    let impulse = -approachingSpeed * (1 + min(a.restitution, b.restitution)) / (inverseA + inverseB)
                    a.velocity.dx -= impulse * nx * inverseA
                    a.velocity.dy -= impulse * ny * inverseA
                    b.velocity.dx += impulse * nx * inverseB
                    b.velocity.dy += impulse * ny * inverseB
                }
                bodies[first] = a
                bodies[second] = b
            }
        }
    }

    private mutating func confine() {
        let diameter = HomeCharacterGeometry.diameter(in: size, isPhone: isPhone)
        let horizontalInset = diameter * 0.54
        // 패드에서도 그림 전체가 보이도록 벽의 여유를 확보한다.
        let verticalInset = isPhone ? radius : max(radius, diameter * 0.6)
        for index in bodies.indices {
            var body = bodies[index]
            if body.position.x < horizontalInset {
                body.position.x = horizontalInset
                body.velocity.dx = abs(body.velocity.dx) * body.restitution
            } else if body.position.x > size.width - horizontalInset {
                body.position.x = size.width - horizontalInset
                body.velocity.dx = -abs(body.velocity.dx) * body.restitution
            }
            if body.position.y < verticalInset {
                body.position.y = verticalInset
                body.velocity.dy = abs(body.velocity.dy) * body.restitution
            } else if body.position.y > size.height - verticalInset {
                body.position.y = size.height - verticalInset
                body.velocity.dy = -abs(body.velocity.dy) * body.restitution
                body.velocity.dx *= 0.996
            }
            bodies[index] = body
        }
    }
}

nonisolated enum HomeCharacterNavigation {
    static func neighbor(of character: RoomCardCharacter, offset: Int) -> RoomCardCharacter {
        let order = RoomCardCharacter.homeDisplayOrder
        let index = order.firstIndex(of: character) ?? 0
        return order[((index + offset) % order.count + order.count) % order.count]
    }

    /// 세로 스크롤과 짧은 탭 움직임을 캐릭터 전환으로 처리하지 않는다.
    static func swipeOffset(translation: CGSize) -> Int? {
        guard abs(translation.width) >= 48,
              abs(translation.width) > abs(translation.height) * 1.4 else { return nil }
        return translation.width < 0 ? 1 : -1
    }
}

nonisolated enum HomeCharacterMotionInput {
    // UIInterfaceOrientation 기준. 가로 방향은 UIDeviceOrientation의 이름과 반대다.
    enum Orientation { case portrait, upsideDown, landscapeLeft, landscapeRight }

    static func acceleration(gravity: CGVector, userAcceleration: CGVector, orientation: Orientation) -> CGVector {
        let x = gravity.dx - userAcceleration.dx * 3.2
        let y = gravity.dy - userAcceleration.dy * 3.2
        switch orientation {
        case .portrait: return CGVector(dx: x, dy: -y)
        case .upsideDown: return CGVector(dx: -x, dy: y)
        case .landscapeLeft: return CGVector(dx: y, dy: x)
        case .landscapeRight: return CGVector(dx: -y, dy: -x)
        }
    }
}

/// 완성된 피자 한 판의 이동과 벽 반사. 좌표는 토핑과 같은 무대를 사용한다.
nonisolated struct HomeShakePizzaPhysics {
    private(set) var position = CGPoint.zero
    private(set) var angle: Double = 0
    private(set) var isDragging = false
    private var velocity = CGVector.zero
    private var size = CGSize.zero
    private var dragOffset = CGSize.zero
    private var radius: CGFloat { min(size.width * 0.82, size.height * 0.82, 420) / 2 }

    mutating func reset(in size: CGSize) {
        self.size = size
        position = CGPoint(x: size.width / 2, y: size.height * 0.55)
        velocity = .zero
        angle = 0
        isDragging = false
        confine()
    }

    mutating func resize(to size: CGSize) {
        guard size != self.size else { return }
        reset(in: size)
    }

    mutating func drag(to location: CGPoint) {
        guard location.x.isFinite, location.y.isFinite else { return }
        if !isDragging {
            dragOffset = CGSize(width: position.x - location.x, height: position.y - location.y)
            isDragging = true
        }
        position = CGPoint(x: location.x + dragOffset.width, y: location.y + dragOffset.height)
        velocity = .zero
        confine()
    }

    mutating func release(velocity: CGVector = .zero) {
        guard isDragging else { return }
        isDragging = false
        guard velocity.dx.isFinite, velocity.dy.isFinite else { return }
        self.velocity = velocity
        limitSpeed()
    }

    mutating func step(deltaTime: TimeInterval, acceleration: CGVector) {
        guard !isDragging, deltaTime > 0, deltaTime.isFinite,
              acceleration.dx.isFinite, acceleration.dy.isFinite else { return }
        let elapsed = min(deltaTime, 0.05)
        let steps = max(1, Int(ceil(elapsed * 120)))
        let dt = CGFloat(elapsed / Double(steps))
        for _ in 0..<steps {
            let strength = max(size.width, size.height) * 3
            velocity.dx += min(10, max(-10, acceleration.dx)) * strength * dt
            velocity.dy += min(10, max(-10, acceleration.dy)) * strength * dt
            velocity.dx *= pow(0.93, dt)
            velocity.dy *= pow(0.93, dt)
            limitSpeed()
            position.x += velocity.dx * dt
            position.y += velocity.dy * dt
            angle += Double(velocity.dx * dt / max(1, radius)) * 180 / .pi
            confine()
        }
    }

    private mutating func limitSpeed() {
        let speed = hypot(velocity.dx, velocity.dy)
        let limit = max(size.width, size.height) * 3.4
        if speed > limit {
            velocity.dx *= limit / speed
            velocity.dy *= limit / speed
        }
    }

    private mutating func confine() {
        if position.x < radius {
            position.x = radius
            velocity.dx = abs(velocity.dx) * 0.72
        } else if position.x > size.width - radius {
            position.x = size.width - radius
            velocity.dx = -abs(velocity.dx) * 0.72
        }
        if position.y < radius {
            position.y = radius
            velocity.dy = abs(velocity.dy) * 0.72
        } else if position.y > size.height - radius {
            position.y = size.height - radius
            velocity.dy = -abs(velocity.dy) * 0.72
        }
    }
}
