import CoreGraphics
import Foundation

func verify(_ condition: @autoclosure () -> Bool, _ message: String) {
    precondition(condition(), message)
}
let sizes = [CGSize(width: 1210, height: 400), CGSize(width: 820, height: 271), CGSize(width: 393, height: 240), CGSize(width: 320, height: 240)]
var steps = 0
for size in sizes {
    var physics = HomeCharacterPhysics()
    physics.resize(to: size)
    verify(physics.bodies.count == 6, "Six characters must exist")
    for tick in 0..<2400 {
        let direction = tick / 600
        let input = [CGVector(dx: 0, dy: 1), CGVector(dx: 1, dy: 0), CGVector(dx: 0, dy: -1), CGVector(dx: -1, dy: 0)][direction]
        physics.step(deltaTime: 1.0 / 60, acceleration: input)
        for body in physics.bodies {
            verify(body.position.x.isFinite && body.position.y.isFinite && body.angle.isFinite, "Physics must remain finite")
            verify(body.position.x >= physics.radius - 0.01 && body.position.x <= size.width - physics.radius + 0.01, "Horizontal bounds")
            verify(body.position.y >= physics.radius - 0.01 && body.position.y <= size.height - physics.radius + 0.01, "Vertical bounds")
        }
        steps += 1
    }
    for first in physics.bodies.indices {
        for second in physics.bodies.indices where second > first {
            let a = physics.bodies[first].position, b = physics.bodies[second].position
            verify(hypot(a.x - b.x, a.y - b.y) >= physics.radius * 2 - 1, "Bodies must separate after settling")
        }
    }
    // Strong shakes, a long interrupted frame, then a window resize must remain bounded.
    physics.step(deltaTime: 30, acceleration: CGVector(dx: 100, dy: -100))
    physics.resize(to: CGSize(width: 320, height: 240))
    verify(physics.bodies.allSatisfy { $0.position.x >= physics.radius && $0.position.x <= 320 - physics.radius }, "Resize bounds")
}
var down = HomeCharacterPhysics()
down.resize(to: CGSize(width: 393, height: 240))
let initialY = down.bodies.reduce(0) { $0 + $1.position.y }
for _ in 0..<120 { down.step(deltaTime: 1.0 / 60, acceleration: CGVector(dx: 0, dy: 1)) }
verify(down.bodies.reduce(0) { $0 + $1.position.y } > initialY, "Gravity must pull down")
for character in RoomCardCharacter.homeDisplayOrder {
    verify(HomeCharacterNavigation.neighbor(of: HomeCharacterNavigation.neighbor(of: character, offset: 1), offset: -1) == character, "Reversible navigation")
    verify(HomeCharacterNavigation.neighbor(of: character, offset: 6) == character, "Full cycle")
}
verify(HomeCharacterNavigation.neighbor(of: .shrimp, offset: 1) == .tomato, "Last wraps to first")
verify(HomeCharacterNavigation.neighbor(of: .tomato, offset: -1) == .shrimp, "First wraps to last")
verify(HomeCharacterNavigation.swipeOffset(translation: CGSize(width: -90, height: 8)) == 1, "Swipe left advances")
verify(HomeCharacterNavigation.swipeOffset(translation: CGSize(width: 90, height: 8)) == -1, "Swipe right reverses")
verify(HomeCharacterNavigation.swipeOffset(translation: CGSize(width: 25, height: 8)) == nil, "Small movement is not a swipe")
verify(HomeCharacterNavigation.swipeOffset(translation: CGSize(width: 80, height: 100)) == nil, "Vertical scrolling must not switch character")
print("PASS: \(steps) physics frames across four sizes, four gravity directions, contacts, shake/resize stability and cyclic gesture navigation")

for (orientation, gravity) in [
    (HomeCharacterMotionInput.Orientation.portrait, CGVector(dx: 0, dy: -1)),
    (.upsideDown, CGVector(dx: 0, dy: 1)),
    (.landscapeLeft, CGVector(dx: -1, dy: 0)),
    (.landscapeRight, CGVector(dx: 1, dy: 0))
] {
    let input = HomeCharacterMotionInput.acceleration(gravity: gravity, userAcceleration: .zero, orientation: orientation)
    verify(input.dx == 0 && input.dy == 1, "All interface orientations must map gravity to the screen's bottom")
}
let shaken = HomeCharacterMotionInput.acceleration(gravity: CGVector(dx: 0, dy: -1),
                                                  userAcceleration: CGVector(dx: 1, dy: 0), orientation: .portrait)
verify(shaken.dx < 0, "Character inertia opposes the device's acceleration")
print("PASS: orientation mapping and shake inertia")
