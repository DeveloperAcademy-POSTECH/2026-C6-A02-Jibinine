import SwiftUI

/// 선택 전에는 여섯 컬러 캐릭터, 선택 후에는 컬러 한 개와 흰색 캐릭터를 고정 배치한다.
struct HomeCharacterStage: View {
    @Environment(HomeLaunchState.self) private var launch: HomeLaunchState?
    @Binding var selection: RoomCardCharacter?
    var isActive = true
    var usesCompactLayout = false
    var recommendationHeight: CGFloat? = nil
    var onBackgroundTap: () -> Void = {}
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.voiceOverLocalization) private var voiceOver
    @State private var motion = HomeCharacterMotionController()
    @State private var draggingCharacter: Int?
    @State private var suppressPizzaTapUntil = Date.distantPast
    @GestureState private var pizzaDragInProgress = false
    @State private var suppressTapUntil = Date.distantPast
    @GestureState private var dragInProgress = false
    @AccessibilityFocusState private var focusedCharacter: RoomCardCharacter?

    var body: some View {
        GeometryReader { geometry in
            let diameter = HomeCharacterGeometry.diameter(in: geometry.size, isPhone: AppLayout.isPhone)
            ZStack {
                Color.clear.contentShape(Rectangle())
                    .onTapGesture { selection = nil; onBackgroundTap() }
                    .accessibilityHidden(true)
                ForEach(Array(RoomCardCharacter.homeDisplayOrder.enumerated()), id: \.element) { index, character in
                    let isSelected = selection == character
                    Button {
                        guard Date() > suppressTapUntil else { return }
                        selection = isSelected ? nil : character
                    } label: {
                        Image(selection == nil || isSelected ? character.assetName : character.homeUnselectedAssetName)
                            .resizable().scaledToFit()
                            .opacity(colorScheme == .dark && selection != nil && !isSelected ? 0.12 : 1)
                            .frame(width: max(44, diameter), height: max(44, diameter))
                    }
                    .buttonStyle(.plain)
                    .simultaneousGesture(characterDrag(index: index, size: geometry.size))
                    .accessibilityIdentifier("home.character.\(character.rawValue)")
                    .rotationEffect(.degrees(displayAngle(for: index)))
                    .anchorPreference(key: HomeLaunchTargetsKey.self, value: .bounds) {
                        [character.rawValue: HomeLaunchTarget(bounds: $0, diameter: max(44, diameter),
                                                             angle: displayAngle(for: index))]
                    }
                    .position(motion.pizzaReady ? CGPoint(x: geometry.size.width / 2, y: geometry.size.height * 0.55) : position(for: index, in: geometry.size))
                    .scaleEffect(motion.pizzaReady ? 0.05 : 1)
                    .opacity(motion.pizzaReady ? 0 : 1)
                    .allowsHitTesting(!motion.pizzaReady)
                    .opacity(launch?.isPresenting == true ? 0 : 1)
                    .zIndex(isSelected ? 1 : 0)
                    .accessibilityLabel(character.homeContent.title)
                    .accessibilityFocused($focusedCharacter, equals: character)
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                    .accessibilitySortPriority(Double(6 - index))
                    .accessibilityHint(isSelected
                        ? voiceOver("home.character.deselectHint", "다시 누르면 선택을 해제해요.")
                        : voiceOver("home.character.selectHint", "추천 책을 확인해요."))
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: selection = HomeCharacterNavigation.neighbor(of: character, offset: 1)
                        case .decrement: selection = HomeCharacterNavigation.neighbor(of: character, offset: -1)
                        @unknown default: break
                        }
                    }
                }
                if motion.pizzaReady {
                    let pizzaSize = min(geometry.size.width * 0.82, geometry.size.height * 0.82, 420)
                    Button {
                        if Date() > suppressPizzaTapUntil { motion.scatterPizza() }
                    } label: {
                        RoomPizzaView(roomId: "home-shake-easter-egg", toppings: RoomCardCharacter.homeDisplayOrder, progress: 1)
                            .frame(width: pizzaSize, height: pizzaSize)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("피자 완성! 토핑으로 돌아가기")
                    .rotationEffect(.degrees(motion.pizzaPhysics.angle))
                    .position(motion.pizzaPhysics.position)
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 8, coordinateSpace: .named("home.characterStage"))
                            .updating($pizzaDragInProgress) { _, active, _ in active = true }
                            .onChanged { value in
                                suppressPizzaTapUntil = Date().addingTimeInterval(0.25)
                                motion.dragPizza(to: value.location)
                            }
                            .onEnded { value in
                                suppressPizzaTapUntil = Date().addingTimeInterval(0.25)
                                motion.releasePizza(velocity: CGVector(dx: value.velocity.width, dy: value.velocity.height))
                            }
                    )
                    .transition(.scale(scale: 0.1).combined(with: .opacity))
                }
                if let selection, !dynamicTypeSize.isAccessibilitySize {
                    speech(for: selection, in: geometry.size)
                        .zIndex(2)
                        .id(selection)
                        .transition(.opacity)
                }
            }
            .animation(.spring(response: 0.65, dampingFraction: 0.8), value: motion.pizzaReady)
            .preference(key: HomeShakePizzaToastKey.self, value: motion.pizzaReady)
            .task(id: motion.pizzaReady) {
                guard motion.pizzaReady else { return }
                do { try await Task.sleep(for: .seconds(10)) } catch { return }
                guard !Task.isCancelled, motion.pizzaReady else { return }
                motion.scatterPizza()
            }
            .coordinateSpace(name: "home.characterStage")
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("home.characterStage")
            .animation(reduceMotion || voiceOverEnabled ? nil : .spring(response: 0.5, dampingFraction: 0.88), value: selection)
            .onAppear { synchronizeMotion(in: geometry.size) }
            .onChange(of: geometry.size) { synchronizeMotion(in: geometry.size) }
            .onChange(of: selection) { old, new in
                draggingCharacter = nil
                synchronizeMotion(in: geometry.size, resetMomentum: old != nil && new == nil)
            }
            .onChange(of: selection) { _, character in
                if voiceOverEnabled, let character { focusedCharacter = character }
            }
            .onChange(of: isActive) { synchronizeMotion(in: geometry.size) }
            .onChange(of: scenePhase) { synchronizeMotion(in: geometry.size) }
            .onChange(of: reduceMotion) { synchronizeMotion(in: geometry.size) }
            .onChange(of: voiceOverEnabled) { synchronizeMotion(in: geometry.size) }
            .onChange(of: launch?.isPresenting) { synchronizeMotion(in: geometry.size) }
            .onChange(of: pizzaDragInProgress) { _, active in
                if !active {
                    Task { @MainActor in
                        await Task.yield()
                        if !pizzaDragInProgress { motion.releasePizza() }
                    }
                }
            }
            .onChange(of: dragInProgress) { _, active in
                if !active {
                    Task { @MainActor in
                        await Task.yield()
                        if !dragInProgress, draggingCharacter != nil { finishDrag() }
                    }
                }
            }
        }
        .onDisappear { motion.stop() }
    }

    private func characterDrag(index: Int, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .named("home.characterStage"))
            .updating($dragInProgress) { _, active, _ in active = true }
            .onChanged { value in
                guard selection == nil, isActive, !reduceMotion, !voiceOverEnabled, launch?.isPresenting != true else { return }
                if draggingCharacter == nil {
                    draggingCharacter = index
                    motion.beginDrag(index: index, location: value.startLocation, in: size)
                }
                guard draggingCharacter == index else { return }
                suppressTapUntil = Date().addingTimeInterval(0.2)
                motion.moveDrag(to: value.location, time: value.time)
            }
            .onEnded { value in
                if draggingCharacter == index {
                    finishDrag(velocity: CGVector(dx: value.velocity.width, dy: value.velocity.height))
                }
            }
    }

    private func finishDrag(velocity: CGVector? = nil) {
        motion.endDrag(velocity: velocity)
        draggingCharacter = nil
        suppressTapUntil = Date().addingTimeInterval(0.2)
    }

    private func synchronizeMotion(in size: CGSize, resetMomentum: Bool = false) {
        if launch?.isPresenting == true {
            motion.stop()
            motion.resize(in: size)
            return
        }
        if let selection, let index = RoomCardCharacter.homeDisplayOrder.firstIndex(of: selection) {
            motion.arrange(in: size, selectedIndex: index, compact: usesCompactLayout, isPhone: AppLayout.isPhone, recommendationHeight: recommendationHeight)
        } else if isActive && scenePhase == .active && !reduceMotion && !voiceOverEnabled {
            motion.start(in: size, resetMomentum: resetMomentum)
        } else {
            motion.stop()
        }
    }

    private func position(for index: Int, in size: CGSize) -> CGPoint {
        if selection == nil && !reduceMotion && !voiceOverEnabled && motion.bodies.indices.contains(index) {
            return motion.bodies[index].position
        }
        let selectedIndex = selection.flatMap { RoomCardCharacter.homeDisplayOrder.firstIndex(of: $0) }
        return HomeCharacterGeometry.position(for: index, in: size, selectedIndex: selectedIndex, compact: usesCompactLayout,
                                              isPhone: AppLayout.isPhone, recommendationHeight: recommendationHeight)
    }

    private func displayAngle(for index: Int) -> Double {
        guard !reduceMotion, !voiceOverEnabled, motion.bodies.indices.contains(index) else { return HomeCharacterGeometry.angle(for: index) }
        let current = motion.bodies[index].angle
        return selection == nil ? current : HomeCharacterGeometry.angle(for: index, nearest: current)
    }

    private func speech(for character: RoomCardCharacter, in size: CGSize) -> some View {
        let width = size.width
        let index = RoomCardCharacter.homeDisplayOrder.firstIndex(of: character) ?? 0
        let characterPosition = position(for: index, in: size)
        let isOnRight = characterPosition.x > width / 2
        let pointsDown = AppLayout.isPhone && character == .olive
        return HomeSpeechLayout(selectedIndex: index, compact: usesCompactLayout, isPhone: AppLayout.isPhone,
                                recommendationHeight: recommendationHeight) {
            Text(character.homeContent.speech)
                .font(.custom("GriunMyoeunHeullim-Regular", size: usesCompactLayout ? 15.5 : 18.5, relativeTo: .body))
                .foregroundStyle(Color.textOnAccent)
                .multilineTextAlignment(.center)
                .padding(.horizontal, usesCompactLayout ? 12 : 20)
                .padding(.vertical, usesCompactLayout ? 10 : 14)
                .padding(pointsDown ? .bottom : (isOnRight ? .trailing : .leading), pointsDown ? 12 : 10)
                .background(character.homeSpeechBackgroundColor, in: HomeSpeechBubbleShape(pointsRight: isOnRight, pointsDown: pointsDown))
                .accessibilityIdentifier("home.speech")
        }
        .allowsHitTesting(false)
    }
}

/// 말풍선의 실제 글 높이를 반영해 화면 끝에서 캐릭터와 겹치지 않게 배치한다.
private struct HomeSpeechLayout: Layout {
    let selectedIndex: Int
    let compact: Bool
    let isPhone: Bool
    let recommendationHeight: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let speech = subviews.first else { return }
        let width = HomeCharacterGeometry.speechWidth(in: bounds.size, selectedIndex: selectedIndex, compact: compact, isPhone: isPhone)
        let measured = speech.sizeThatFits(ProposedViewSize(width: width, height: nil))
        let frame = HomeCharacterGeometry.speechFrame(in: bounds.size, selectedIndex: selectedIndex,
                                                     compact: compact, bubbleSize: CGSize(width: width, height: measured.height),
                                                     isPhone: isPhone, recommendationHeight: recommendationHeight)
        speech.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                     anchor: .topLeading, proposal: ProposedViewSize(frame.size))
    }
}

struct HomeShakePizzaToastKey: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}
