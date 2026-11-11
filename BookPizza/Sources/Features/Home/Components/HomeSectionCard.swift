//
//  HomeSectionCard.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import SwiftUI

/// 홈 섹션의 아이콘·제목과 카드 외형을 공통으로 적용한다.
struct HomeSectionCard<Content: View, Accessory: View>: View {
    @Environment(\.appWindowLayout) private var windowLayout
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String
    let accessibilityTitle: String
    let iconName: String
    let iconColor: Color
    let titleColor: Color
    private let titleLineLimit: Int?
    private let titleMinimumScaleFactor: CGFloat
    private let cornerRadius: CGFloat
    private let content: Content
    private let accessory: Accessory

    init(
        title: String,
        accessibilityTitle: String,
        iconName: String,
        iconColor: Color = .iconAccent,
        titleColor: Color = .textAccent,
        titleLineLimit: Int? = nil,
        titleMinimumScaleFactor: CGFloat = 1,
        cornerRadius: CGFloat = 16,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder content: () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.title = title
        self.accessibilityTitle = accessibilityTitle
        self.iconName = iconName
        self.iconColor = iconColor
        self.titleColor = titleColor
        self.titleLineLimit = titleLineLimit
        self.titleMinimumScaleFactor = titleMinimumScaleFactor
        self.content = content()
        self.accessory = accessory()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if stacksAccessibleHeader {
                VStack(alignment: .leading, spacing: 12) {
                    headerTitle
                    accessory
                }
            } else {
                HStack(spacing: 6) {
                    headerTitle
                    Spacer(minLength: 12)
                    accessory
                }
                .frame(height: usesCompactLayout ? nil : 24)
            }

            content
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: cornerRadius)
                .fill(Color.surfaceEmphasized)
                .shadow(color: .shadowCard, radius: 10)
        }
        .accessibilityElement(children: .contain)
    }
    private var usesCompactLayout: Bool { AppLayout.isPhone || windowLayout.isCompact }

    private var stacksAccessibleHeader: Bool {
        usesCompactLayout && dynamicTypeSize.isAccessibilitySize && titleLineLimit != nil
    }

    private var headerTitle: some View {
        HStack(spacing: 6) {
            Image(iconName)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(iconColor)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)

            Text(title)
                .font(Font.Pretendard.headline)
                .tracking(-0.36)
                .foregroundStyle(titleColor)
                .lineLimit(stacksAccessibleHeader ? nil : titleLineLimit)
                .minimumScaleFactor(stacksAccessibleHeader ? 1 : titleMinimumScaleFactor)
                .layoutPriority(titleLineLimit == 1 ? 1 : 0)
                .fixedSize(horizontal: false, vertical: usesCompactLayout)
                .accessibilityLabel(accessibilityTitle)
                .accessibilityAddTraits(.isHeader)
        }
        .layoutPriority(titleLineLimit == 1 ? 1 : 0)
    }

}

// 제목 옆 메뉴가 없는 섹션은 accessory를 전달하지 않아도 같은 카드 외형을 사용한다.
extension HomeSectionCard where Accessory == EmptyView {
    init(
        title: String,
        accessibilityTitle: String,
        iconName: String,
        iconColor: Color = .iconAccent,
        titleColor: Color = .textAccent,
        cornerRadius: CGFloat = 16,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: title,
            accessibilityTitle: accessibilityTitle,
            iconName: iconName,
            iconColor: iconColor,
            titleColor: titleColor,
            cornerRadius: cornerRadius,
            accessory: { EmptyView() },
            content: content
        )
    }
}
