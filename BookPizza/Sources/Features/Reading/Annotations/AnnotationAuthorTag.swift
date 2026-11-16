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
    let tag: AnnotationAuthorTag

    var body: some View {
        HStack(spacing: Layout.spacing) {
            avatar

            Text(tag.nickname ?? Self.departedTitle)
                .font(Font.Pretendard.headline)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(1)
        }
        .padding(.leading, Layout.leadingPadding)
        .padding(.trailing, Layout.trailingPadding)
        .padding(.vertical, Layout.verticalPadding)
        .platformGlassEffect(in: Capsule())
        .fixedSize()
        // 화면을 보지 않는 사용자에게는 메모 라벨에서 작성자를 읽어 준다
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var avatar: some View {
        if let character = tag.character {
            Image(character.assetName)
                .resizable()
                .scaledToFit()
                .frame(width: Layout.characterSize, height: Layout.characterSize)
                .frame(width: Layout.avatarSize, height: Layout.avatarSize)
                .background(Color(character.participantColor.annotationBackgroundUIColor), in: Circle())
        } else {
            Image("people")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(Color.iconSecondary)
                .frame(width: Layout.characterSize, height: Layout.characterSize)
                .frame(width: Layout.avatarSize, height: Layout.avatarSize)
                .background(Color.selectionChipBackgroundDefault, in: Circle())
        }
    }

    static let departedTitle = "나간 참여자"

    private enum Layout {
        static let spacing: CGFloat = 8
        static let avatarSize: CGFloat = 28
        static let characterSize: CGFloat = 20
        static let leadingPadding: CGFloat = 4
        static let trailingPadding: CGFloat = 14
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
