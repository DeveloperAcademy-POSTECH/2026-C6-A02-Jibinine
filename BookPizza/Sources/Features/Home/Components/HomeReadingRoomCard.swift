//
//  HomeReadingRoomCard.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/19/26.
//

import SwiftUI

/// 홈 상단의 책 정보·피자 진도와 진행 중인 방 선택 메뉴.
struct HomeReadingRoomCard: View {
    let data: RoomCardDisplayData
    let rooms: [RoomCardDisplayData]
    let coverAssetName: String?
    let onSelectRoom: (String) -> Void
    let onReadBook: (String) -> Void
    let onOpenRoom: (String) -> Void

    var body: some View {
        HomeSectionCard(title: "진행 중인 교환독서", iconName: "book", accessory: {
            roomPicker
        }) {
            HStack(alignment: .top, spacing: 20) {
                bookCover

                VStack(spacing: 40) {
                    HStack(alignment: .top, spacing: 16) {
                        bookInformation
                        progressSummary
                    }
                    .frame(minHeight: 100, alignment: .top)

                    HStack(spacing: 12) {
                        Button { onReadBook(data.id) } label: {
                            actionLabel(data.readButtonTitle, iconName: "book")
                        }
                        .buttonStyle(.primary)

                        Button { onOpenRoom(data.id) } label: {
                            actionLabel("방 들어가기", iconName: "room")
                        }
                        .buttonStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, minHeight: 192, alignment: .topLeading)
        }
    }

    private var roomPicker: some View {
        Menu {
            Picker("진행 중인 교환독서", selection: Binding(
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
        Group {
            if let coverAssetName {
                Image(coverAssetName)
                    .resizable()
                    .scaledToFill()
            } else {
                AsyncImage(url: data.coverImageURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Rectangle()
                            .fill(Color.surfaceInput)
                            .overlay {
                                Image("book")
                                    .renderingMode(.template)
                                    .resizable()
                                    .scaledToFit()
                                    .foregroundStyle(Color.iconSecondary)
                                    .frame(width: 40, height: 40)
                            }
                    }
                }
            }
        }
        .frame(width: 127, height: 186.44)
        .clipped()
        .id(data.id)
    }

    private func actionLabel(_ title: String, iconName: String) -> some View {
        HStack(spacing: 10) {
            Image(iconName)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
            Text(title)
        }
    }
}
