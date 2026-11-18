//
//  AnnotationAuthorTag.swift
//  BookPizza
//

import SwiftUI

/// 다른 참여자의 메모를 눌렀을 때, 그 메모가 있는 쪽 상단에 잠깐 띄우는 작성자 이름표
/// - 메모는 참여자 색으로만 작성자를 구분해서, 색을 구별하기 어려운 사용자도 알 수 있게 토핑 캐릭터와 닉네임을 함께 보여 준다
struct AnnotationAuthorTag: Equatable {
    let annotationID: String
    let pageKey: String
    /// nil이면 방을 나간 참여자
    let nickname: String?
    /// nil이면 토핑 캐릭터가 없는 참여자 (나간 참여자, 예전 색)
    let character: RoomCardCharacter?
    /// 같은 메모를 다시 눌러도 표시 시간과 강조 효과를 새로 시작하기 위한 값
    let id = UUID()
}

/// 메모 작성자 이름. 화면 이름표와 VoiceOver 메모 라벨에서 함께 쓴다.
enum AnnotationAuthorName: Equatable {
    case named(String)
    /// 참여자 정보는 있지만 닉네임을 불러오지 못함
    case unnamed
    /// 방을 나간 참여자
    case departed

    /// 다른 참여자의 메모를 VoiceOver로 읽을 때의 값 (예: '영희의 메모')
    /// - 화면 이름표는 VoiceOver에서 숨기므로, 메모 자체에서 작성자를 읽어 준다
    func memoAccessibilityValue(using voiceOver: VoiceOverLocalization) -> String {
        switch self {
        case .named(let name): voiceOver("reading.annotation.otherAuthor", "\(name)의 메모")
        case .unnamed: voiceOver("reading.annotation.other", "다른 참여자의 메모")
        case .departed: voiceOver("reading.annotation.departedAuthor", "나간 참여자의 메모")
        }
    }
}

/// 작성자 이름표 모양: 왼쪽 동그란 아바타 + 오른쪽 닉네임, Liquid Glass 캡슐
/// - 아바타는 상단 접속자 아바타와 같은 모양 (원 안에 토핑 캐릭터, 배경은 참여자 색)
/// - glass에는 참여자 색을 섞지 않고, 색은 아바타 원 안에만 둔다
struct AnnotationAuthorChip: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    // 닉네임 글자 크기(헤드라인)에 맞춰 아바타와 여백도 함께 커진다
    @ScaledMetric(relativeTo: .headline) private var avatarSize: CGFloat = 28
    @ScaledMetric(relativeTo: .headline) private var characterSize: CGFloat = 20
    @ScaledMetric(relativeTo: .headline) private var spacing: CGFloat = 8
    @ScaledMetric(relativeTo: .headline) private var trailingPadding: CGFloat = 14
    let tag: AnnotationAuthorTag

    var body: some View {
        HStack(spacing: spacing) {
            avatar

            Text(tag.nickname ?? Self.departedTitle)
                .font(Font.Pretendard.headline)
                .foregroundStyle(Color.textPrimary)
                // 큰 글씨(접근성 크기)에서는 쪽 너비를 넘지 않도록 두 줄까지 허용한다
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, Layout.leadingPadding)
        .padding(.trailing, trailingPadding)
        .padding(.vertical, Layout.verticalPadding)
        // 두 줄이 되면 캡슐 대신 둥근 사각형으로 바뀌어 글자가 모서리에 잘리지 않게 한다
        .platformGlassEffect(in: RoundedRectangle(cornerRadius: (avatarSize + Layout.verticalPadding * 2) / 2))
        // 화면을 보지 않는 사용자에게는 메모 라벨에서 작성자를 읽어 준다
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var avatar: some View {
        if let character = tag.character {
            Image(character.assetName)
                .resizable()
                .scaledToFit()
                .frame(width: characterSize, height: characterSize)
                .frame(width: avatarSize, height: avatarSize)
                .background(Color(character.participantColor.annotationBackgroundUIColor), in: Circle())
        } else {
            Image("people")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(Color.iconSecondary)
                .frame(width: characterSize, height: characterSize)
                .frame(width: avatarSize, height: avatarSize)
                .background(Color.selectionChipBackgroundDefault, in: Circle())
        }
    }

    static let departedTitle = String(localized: "나간 참여자")

    private enum Layout {
        static let leadingPadding: CGFloat = 4
        static let verticalPadding: CGFloat = 4
    }
}

#Preview {
    VStack(spacing: 16) {
        AnnotationAuthorChip(tag: AnnotationAuthorTag(
            annotationID: "a", pageKey: "p", nickname: "영희", character: .tomato
        ))
        AnnotationAuthorChip(tag: AnnotationAuthorTag(
            annotationID: "b", pageKey: "p", nickname: nil, character: nil
        ))
    }
    .padding()
    .background(Color.white)
}
