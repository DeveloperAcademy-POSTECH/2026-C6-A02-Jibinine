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
    (.landscapeLeft, CGVector(dx: 1, dy: 0)),
    (.landscapeRight, CGVector(dx: -1, dy: 0))
] {
    let input = HomeCharacterMotionInput.acceleration(gravity: gravity, userAcceleration: .zero, orientation: orientation)
    verify(input.dx == 0 && input.dy == 1, "All interface orientations must map gravity to the screen's bottom")
}
// UI landscapeLeft has the home edge on the left: device +x points down, +y right.
for (orientation, rightwardGravity) in [
    (HomeCharacterMotionInput.Orientation.landscapeLeft, CGVector(dx: 0, dy: 1)),
    (.landscapeRight, CGVector(dx: 0, dy: -1))
] {
    let tilt = HomeCharacterMotionInput.acceleration(gravity: rightwardGravity, userAcceleration: .zero, orientation: orientation)
    verify(tilt.dx == 1 && tilt.dy == 0, "Landscape rightward tilt rolls toward the screen's right")
    let inertia = HomeCharacterMotionInput.acceleration(gravity: .zero, userAcceleration: rightwardGravity, orientation: orientation)
    verify(inertia.dx < 0 && inertia.dy == 0, "Landscape shake inertia opposes screen-right acceleration")
}
let shaken = HomeCharacterMotionInput.acceleration(gravity: CGVector(dx: 0, dy: -1),
                                                  userAcceleration: CGVector(dx: 1, dy: 0), orientation: .portrait)
verify(shaken.dx < 0, "Character inertia opposes the device's acceleration")
print("PASS: orientation mapping and shake inertia")

var responsive = HomeCharacterPhysics()
responsive.resize(to: CGSize(width: 393, height: 240))
for _ in 0..<6 { responsive.step(deltaTime: 1.0 / 60, acceleration: CGVector(dx: 0, dy: 1)) }
let averageDownwardSpeed = responsive.bodies.reduce(0) { $0 + $1.velocity.dy } / 6
verify(averageDownwardSpeed > 393 * 0.3, "Gravity must respond briskly within the first 100ms")
let previousEnergy = responsive.bodies.reduce(0) { $0 + hypot($1.velocity.dx, $1.velocity.dy) }
responsive.applyShake(direction: CGVector(dx: 1, dy: -1), intensity: 2)
let shakeEnergy = responsive.bodies.reduce(0) { $0 + hypot($1.velocity.dx, $1.velocity.dy) }
verify(shakeEnergy > previousEnergy * 3, "A strong shake must add an immediate burst of movement")
verify(responsive.bodies.allSatisfy { abs($0.spin) > 0 }, "A shake also adds rotation")
for tick in 0..<1200 {
    if tick.isMultiple(of: 9) {
        responsive.applyShake(direction: CGVector(dx: tick.isMultiple(of: 2) ? 1 : -1, dy: -0.3), intensity: 3)
    }
    responsive.step(deltaTime: 1.0 / 60, acceleration: CGVector(dx: 0, dy: 1))
    verify(responsive.bodies.allSatisfy {
        $0.position.x.isFinite && $0.position.y.isFinite && $0.angle.isFinite &&
        $0.position.x >= responsive.radius && $0.position.x <= 393 - responsive.radius &&
        $0.position.y >= responsive.radius && $0.position.y <= 240 - responsive.radius
    }, "Repeated strong shakes must stay within the stage")
}
for width: CGFloat in [280, 353, 650, 756, 936] {
    let coverWidth = HomeRecommendationLayout.coverHeight(availableWidth: width) * 2 / 3
    verify(coverWidth * 3 + 32 <= width + 0.01, "Three covers must fit without horizontal scrolling")
    verify(HomeRecommendationLayout.stageHeight(containerWidth: width, coversOnly: true, isSelected: false) ==
           HomeRecommendationLayout.stageHeight(containerWidth: width, coversOnly: true, isSelected: true),
           "Selecting a character must not resize the compact stage")
}
verify(HomeRecommendationLayout.usesCoverOnly(isPhone: true, isCompactWindow: false), "iPhone landscape still uses covers only")
verify(HomeRecommendationLayout.usesCoverOnly(isPhone: false, isCompactWindow: true), "A narrow iPad window uses covers only")
verify(!HomeRecommendationLayout.usesCoverOnly(isPhone: false, isCompactWindow: false), "Regular iPads retain book descriptions in portrait and landscape")
verify(HomeRecommendationLayout.descriptionColumnCount(availableWidth: 756, isAccessibilitySize: false) == 2, "Portrait iPads show descriptions in two readable columns")
verify(HomeRecommendationLayout.descriptionColumnCount(availableWidth: 1146, isAccessibilitySize: false) == 3, "Wide iPads retain the original three-column design")
print("PASS: faster gravity, strong shake impulse/spin/stability, three-cover fit and constant compact stage height")

var gentleShake = HomeCharacterPhysics()
gentleShake.resize(to: CGSize(width: 393, height: 400))
let resting = gentleShake.bodies.map(\.velocity)
gentleShake.applyShake(direction: CGVector(dx: 1, dy: 0), intensity: 0.95)
verify(zip(resting, gentleShake.bodies).allSatisfy { previous, current in
    previous.dx == current.velocity.dx && previous.dy == current.velocity.dy && current.spin == 0
}, "Ordinary hand movement must not trigger a shake impulse")
for height: CGFloat in [600, 740, 900, 1100] {
    let expanded = HomeRecommendationLayout.stageHeight(containerWidth: 393, coversOnly: true, isSelected: false, availableHeight: height)
    verify(expanded >= 340, "Compact physics stage should extend through the middle of the screen")
    verify(expanded == HomeRecommendationLayout.stageHeight(containerWidth: 393, coversOnly: true, isSelected: true, availableHeight: height),
           "Expanded stage stays the same size when book covers appear")
}
print("PASS: moderate movement does not trigger shake, and compact stage expands without selection reflow")

// Every character selected mid-shake returns to the canonical order, clears momentum,
// and chooses the nearest equivalent fixed angle instead of spinning several turns.
for size in [CGSize(width: 393, height: 400), CGSize(width: 820, height: 271), CGSize(width: 1210, height: 266)] {
    for compact in [false, true] {
        for selectedIndex in 0..<6 {
            var arranging = HomeCharacterPhysics()
            arranging.resize(to: size)
            arranging.applyShake(direction: CGVector(dx: -1, dy: -1), intensity: 3)
            for _ in 0..<90 { arranging.step(deltaTime: 1.0 / 60, acceleration: CGVector(dx: 1, dy: -1)) }
            let movingAngles = arranging.bodies.map(\.angle)
            arranging.arrange(selectedIndex: selectedIndex, compact: compact)
            for (index, body) in arranging.bodies.enumerated() {
                let target = HomeCharacterGeometry.position(for: index, in: size, selectedIndex: selectedIndex, compact: compact)
                verify(body.position == target, "Selection restores the canonical position at every size")
                verify(body.velocity == .zero && body.spin == 0, "Selection clears movement before physics resumes")
                verify(abs(body.angle - movingAngles[index]) <= 180.001, "Return to the fixed pose uses the shortest rotation")
                if index > 0 {
                    verify(body.position.x > arranging.bodies[index - 1].position.x, "Canonical character order is stable")
                }
            }
        }
    }
    if size.width >= 650 {
        verify(HomeCharacterGeometry.diameter(in: size) <= min(size.width * 0.26, 330) * 0.82,
               "iPad characters are at least 18 percent smaller")
    }
}
verify(HomeCharacterGeometry.diameter(in: CGSize(width: 393, height: 400)) <= 393 * 0.24, "Phone character size reduces edge clipping")
print("PASS: mid-shake selection restores all six canonical poses, clears momentum, uses short rotations and reduces iPad character size")

var weighted = HomeCharacterPhysics()
weighted.resize(to: CGSize(width: 820, height: 400))
verify(Set(weighted.bodies.map(\.mass)).count == 6, "Each character has a distinct mass")
verify(Set(weighted.bodies.map(\.restitution)).count == 6, "Each character has a distinct bounce response")
weighted.applyShake(direction: CGVector(dx: 0, dy: -1), intensity: 2)
verify(abs(weighted.bodies[5].velocity.dy) > abs(weighted.bodies[1].velocity.dy) * 1.3,
       "Light shrimp responds more strongly than heavy mushroom to the same shake")
let materials = weighted.bodies.map { ($0.mass, $0.restitution) }
weighted.arrange(selectedIndex: 3, compact: false)
verify(zip(materials, weighted.bodies).allSatisfy { $0.0 == $1.mass && $0.1 == $1.restitution },
       "Selecting a character preserves its physical material")
for size in [CGSize(width: 320, height: 340), CGSize(width: 393, height: 400), CGSize(width: 500, height: 400), CGSize(width: 1180, height: 260)] {
    let compact = size.width < 650
    let diameter = HomeCharacterGeometry.diameter(in: size)
    for index in 0..<6 {
        let center = HomeCharacterGeometry.position(for: index, in: size, selectedIndex: index, compact: compact)
        verify(center.x - diameter / 2 >= 0 && center.x + diameter / 2 <= size.width, "Canonical characters fit within both side edges")
        let bubbleWidth = HomeCharacterGeometry.speechWidth(in: size, selectedIndex: index, compact: compact)
        let bubble = HomeCharacterGeometry.speechFrame(in: size, selectedIndex: index, compact: compact,
                                                      bubbleSize: CGSize(width: bubbleWidth, height: compact ? 120 : 100))
        let character = CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)
        verify(!bubble.intersects(character), "Speech must not overlap the selected character")
        verify(bubble.minX >= 0 && bubble.maxX <= size.width && bubble.maxY <= size.height, "Speech stays within the stage")
    }
}
print("PASS: character-specific weight and bounce, unclipped fixed positions, and speech separation at phone/window/iPad sizes")

// A held character stays under the pointer, pushes its neighbours, and keeps release momentum.
for size in [CGSize(width: 393, height: 400), CGSize(width: 820, height: 500)] {
    var dragging = HomeCharacterPhysics()
    dragging.resize(to: size, isPhone: size.width < 500)
    dragging.beginDrag(index: 0)
    let target = CGPoint(x: size.width * 0.45, y: size.height * 0.3)
    dragging.moveDrag(to: target, velocity: CGVector(dx: 1000, dy: 0))
    for _ in 0..<30 { dragging.step(deltaTime: 1.0 / 60, acceleration: CGVector(dx: 0, dy: 1)) }
    verify(hypot(dragging.bodies[0].position.x - target.x, dragging.bodies[0].position.y - target.y) < 0.01,
           "Gravity and contacts must not displace a held character")
    dragging.endDrag()
    verify(dragging.draggedIndex == nil && dragging.bodies[0].velocity.dx > 0, "Releasing a drag retains throw velocity")
    var rebounded = false
    for _ in 0..<240 {
        dragging.step(deltaTime: 1.0 / 60, acceleration: .zero)
        rebounded = rebounded || dragging.bodies[0].velocity.dx < 0
        verify(dragging.bodies.allSatisfy { $0.position.x.isFinite && $0.position.y.isFinite && $0.angle.isFinite },
               "Thrown characters remain finite through repeated collisions")
    }
    verify(rebounded, "A thrown character rebounds inside the stage")
    dragging.beginDrag(index: 0)
    dragging.moveDrag(to: CGPoint(x: -1000, y: -1000), velocity: CGVector(dx: -1000, dy: -1000))
    verify(dragging.bodies[0].position.x >= dragging.radius && dragging.bodies[0].position.y >= dragging.radius,
           "Dragging cannot pull a character outside the stage")
    dragging.endDrag(cancelled: true)
    verify(dragging.bodies[0].velocity == .zero, "A cancelled drag clears release momentum")
    dragging.beginDrag(index: 0)
    dragging.resize(to: CGSize(width: size.width, height: size.height + 20))
    verify(dragging.draggedIndex == nil, "Resizing releases a held character")
}
print("PASS: drag hold, release inertia, wall/contact rebound, boundaries, cancellation and resize")

// Release velocity comes from the actual finger lift, without boosting collision impulses.
var thrown = HomeCharacterPhysics()
thrown.resize(to: CGSize(width: 820, height: 1000))
thrown.beginDrag(index: 0)
thrown.moveDrag(to: CGPoint(x: 410, y: 250), velocity: .zero)
let otherVelocities = thrown.bodies.dropFirst().map(\.velocity)
thrown.endDrag(velocity: CGVector(dx: 0, dy: -900))
verify(thrown.bodies[0].velocity.dy == -900, "Finger-lift velocity overrides a slow last drag sample")
verify(thrown.bodies.dropFirst().map(\.velocity) == otherVelocities, "Releasing never boosts other characters")
for _ in 0..<12 { thrown.step(deltaTime: 1.0 / 120, acceleration: CGVector(dx: 0, dy: 1)) }
verify(thrown.bodies[0].velocity.dy < -750, "The thrown character retains upward momentum after release")
verify(thrown.bodies.dropFirst().allSatisfy { $0.throwTimeRemaining == 0 }, "Reduced gravity applies only to the thrown character")
thrown.beginDrag(index: 0)
thrown.endDrag(cancelled: true)
verify(thrown.bodies[0].throwTimeRemaining == 0 && thrown.bodies[0].velocity == .zero, "Cancellation clears throw assistance")
print("PASS: finger-lift inertia persists without amplifying other characters")

// Both iPad orientations use the full central field, including its upper portion.
for size in [CGSize(width: 1180, height: 440), CGSize(width: 820, height: 820)] {
    var physics = HomeCharacterPhysics()
    physics.resize(to: size)
    for index in 0..<6 {
        physics.beginDrag(index: index)
        physics.moveDrag(to: CGPoint(x: size.width * (CGFloat(index) + 0.5) / 6, y: size.height * 0.85), velocity: .zero)
        physics.endDrag(cancelled: true)
    }
    physics.beginDrag(index: 3)
    physics.moveDrag(to: CGPoint(x: size.width / 2, y: size.height * 0.55), velocity: .zero)
    physics.endDrag(velocity: CGVector(dx: 0, dy: -1600))
    var highestY = physics.bodies[3].position.y
    for _ in 0..<60 {
        physics.step(deltaTime: 1.0 / 120, acceleration: CGVector(dx: 0, dy: 1))
        highestY = min(highestY, physics.bodies[3].position.y)
    }
    verify(highestY <= size.height * 0.31, "iPad throws can reach the upper third in both orientations")
}
print("PASS: iPad portrait and landscape throws reach the upper field")

var resumed = HomeCharacterPhysics()
resumed.resize(to: CGSize(width: 1180, height: 500))
resumed.beginDrag(index: 3)
resumed.moveDrag(to: CGPoint(x: 500, y: 250), velocity: CGVector(dx: 1500, dy: -1500))
resumed.endDrag()
resumed.arrange(selectedIndex: 3, compact: false)
resumed.settleAtRest()
verify(resumed.bodies.allSatisfy { $0.velocity == .zero && $0.spin == 0 && $0.throwTimeRemaining == 0 }, "Deselection clears all throw momentum and assistance")
let restingPositions = resumed.bodies.map(\.position)
resumed.step(deltaTime: 1.0 / 60, acceleration: .zero)
verify(zip(restingPositions, resumed.bodies).allSatisfy { hypot($0.x - $1.position.x, $0.y - $1.position.y) < 1 }, "Settled canonical positions do not jump when simulation resumes")
let phoneSize = CGSize(width: 393, height: 400)
let oliveWidth = HomeCharacterGeometry.speechWidth(in: phoneSize, selectedIndex: 3, compact: true, isPhone: true)
let oliveBubble = HomeCharacterGeometry.speechFrame(in: phoneSize, selectedIndex: 3, compact: true, bubbleSize: CGSize(width: oliveWidth, height: 65), isPhone: true)
let olivePosition = HomeCharacterGeometry.position(for: 3, in: phoneSize, selectedIndex: 3, compact: true, isPhone: true)
verify(olivePosition.y - HomeCharacterGeometry.diameter(in: phoneSize, isPhone: true) * 0.52 - oliveBubble.maxY == 6, "Olive bubble sits just above the character")
verify(RoomCardCharacter.olive.homeContent.speech == "너라면 어떻게 했을까?\n다른 선택이 가능했을까?", "Olive uses the requested two lines")
print("PASS: deselection clears stale throws, settles contacts, and phone olive speech uses a close two-line bubble")

for size in [CGSize(width: 393, height: 400), CGSize(width: 1180, height: 500)] {
    var pizza = HomeShakePizzaPhysics()
    pizza.reset(in: size)
    let start = pizza.position
    pizza.step(deltaTime: 0.05, acceleration: CGVector(dx: 0, dy: 1))
    verify(pizza.position.y > start.y, "Completed pizza responds to gravity")
    pizza.drag(to: pizza.position)
    pizza.drag(to: CGPoint(x: size.width / 2, y: size.height / 2))
    let held = pizza.position
    pizza.step(deltaTime: 0.05, acceleration: CGVector(dx: 8, dy: -8))
    verify(pizza.position == held, "Held pizza stays under the finger")
    pizza.release(velocity: CGVector(dx: 1400, dy: -600))
    pizza.release()
    for _ in 0..<240 {
        pizza.step(deltaTime: 1.0 / 120, acceleration: CGVector(dx: 0, dy: 1))
        let radius = min(size.width * 0.82, size.height * 0.82, 420) / 2
        verify(pizza.position.x >= radius && pizza.position.x <= size.width - radius &&
               pizza.position.y >= radius && pizza.position.y <= size.height - radius && pizza.angle.isFinite,
               "Thrown pizza remains inside the stage during rebounds")
    }
    verify(pizza.position != held, "Released pizza retains throw momentum")
    pizza.resize(to: CGSize(width: 320, height: 280))
    verify(!pizza.isDragging, "Resizing cancels held pizza")
}
print("PASS: completed pizza gravity, drag hold, release, rebound and resize")
