//
//  HomeReadingRoomCard.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import SwiftUI

/// 홈 상단의 책 정보·피자 진도와 방 선택 메뉴. 완독한 방도 다시 읽을 수 있다.
struct HomeReadingRoomCard: View {
    let data: RoomCardDisplayData
    let rooms: [RoomCardDisplayData]
    let availableWidth: CGFloat
    let coverAssetName: String?
    let onSelectRoom: (String) -> Void
    let onReadBook: (String) -> Void
    let onOpenRoom: (String) -> Void

    private var contentWidth: CGFloat { max(0, availableWidth - 40) }
    // 표지·책 정보·두 피자를 한 행에 표시할 공간이 있을 때만 가로로 배치한다.
    private var showsWideContent: Bool { contentWidth >= 540 }
    private var stacksRoomPicker: Bool { contentWidth < 420 }

    var body: some View {
        HomeSectionCard(title: sectionTitle, iconName: "book", accessory: {
            if !stacksRoomPicker { roomPicker }
        }) {
            VStack(alignment: .leading, spacing: 16) {
                if stacksRoomPicker {
                    roomPicker.frame(maxWidth: .infinity, alignment: .trailing)
                }

                if showsWideContent {
                    wideContent
                } else {
                    compactContent
                }
            }
            .frame(maxWidth: .infinity, minHeight: 192, alignment: .topLeading)
        }
    }

    private var wideContent: some View {
        HStack(alignment: .top, spacing: 20) {
            bookCover

            VStack(spacing: 40) {
                HStack(alignment: .top, spacing: 16) {
                    bookInformation
                    progressSummary
                }
                .frame(minHeight: 100, alignment: .top)

                actionButtons
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var compactContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            let bookLayout = contentWidth >= 300
                ? AnyLayout(HStackLayout(alignment: .top, spacing: 20))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: 16))

            bookLayout {
                bookCover
                bookInformation
            }

            progressSummary
                .frame(maxWidth: .infinity, alignment: .trailing)
            actionButtons
        }
    }

    private var actionButtons: some View {
        let layout = contentWidth >= 312
            ? AnyLayout(HStackLayout(spacing: 12))
            : AnyLayout(VStackLayout(spacing: 12))

        return layout {
            Button { onReadBook(data.id) } label: {
                actionLabel(readButtonTitle, iconName: "book")
            }
            .buttonStyle(.primary)

            Button { onOpenRoom(data.id) } label: {
                actionLabel("방 들어가기", iconName: "room")
            }
            .buttonStyle(.secondary)
        }
    }

    private var sectionTitle: String {
        data.status == .finished ? "교환독서" : "진행 중인 교환독서"
    }

    private var readButtonTitle: String {
        // 홈에서는 전원 완독한 방도 다시 이어 읽을 수 있도록 같은 버튼을 유지한다.
        data.status == .finished ? "책 이어 읽기" : data.readButtonTitle
    }

    private var roomPicker: some View {
        Menu {
            Picker("교환독서 방", selection: Binding(
                get: { data.id },
                set: onSelectRoom
            )) {
                ForEach(rooms) { room in
                    Text(room.name).tag(room.id)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(data.name)
                    .font(Font.Pretendard.headline)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Image("chevron-down")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
            }
            .foregroundStyle(Color.textSecondary)
            .frame(maxWidth: 240, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var bookInformation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(data.bookTitle)
                .font(Font.Pretendard.title)
                .tracking(-0.44)
                .lineLimit(2)

            Text(data.bookSubtitle)
                .font(Font.Pretendard.body)
                .lineLimit(2)
        }
        .foregroundStyle(Color.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var progressSummary: some View {
        HStack(alignment: .top, spacing: 16) {
            RoomProgressView(
                roomId: data.id,
                toppings: data.members.compactMap(\.character),
                title: "전체 진도",
                progress: data.overallProgress
            )
            RoomProgressView(
                roomId: data.id,
                toppings: data.myCharacter.map { [$0] } ?? [],
                title: "내 진도",
                progress: data.myProgress
            )
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var bookCover: some View {
        BookCoverView(
            bookID: data.bookId,
            title: data.bookTitle,
            author: data.bookAuthor,
            coverImageURL: data.coverImageURL,
            coverAssetName: coverAssetName
        )
        .frame(width: 127, height: BookCoverView.height(forWidth: 127))
        .clipped()
        .id(data.bookId)
    }

    private func actionLabel(_ title: String, iconName: String) -> some View {
        HStack(spacing: 10) {
            Image(iconName)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
            Text(title)
                .lineLimit(1)
        }
    }
}
