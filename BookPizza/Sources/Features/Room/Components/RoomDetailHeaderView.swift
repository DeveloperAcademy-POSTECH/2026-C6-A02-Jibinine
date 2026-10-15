//
//  RoomDetailHeaderView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/15/26.
//

import SwiftUI

/// 방 상세 상단의 책 표지, 방·책 정보, 화덕과 읽기 버튼.
struct RoomDetailHeaderView: View {
    let data: RoomDetailDisplayData
    let readingPeriodText: String
    let coverAssetName: String?
    let onReadBook: () -> Void
    let onOpenBook: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            bookCover

            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .top, spacing: 0) {
                    roomAndBookInformation
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Image("firepot-pizza")
                        .renderingMode(.original)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 183.26, height: 130)
                }
                .frame(minHeight: 130, alignment: .top)

                readButton
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var roomAndBookInformation: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(data.name)
                    .font(Font.Pretendard.headline)
                    .foregroundStyle(Color.textAccent)

                HStack(spacing: 6) {
                    Image("flag")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(Color.iconSecondary)
                        .frame(width: 18, height: 18)

                    Text(readingPeriodText)
                        .font(Font.Pretendard.caption)
                        .foregroundStyle(Color.textSecondary)
                }
            }

            Button(action: onOpenBook) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 4) {
                        Text(data.bookTitle)
                            .font(Font.Pretendard.title)
                            .tracking(-0.44)
                            .fixedSize(horizontal: false, vertical: true)

                        Image("chevron-right")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 24, height: 24)
                    }

                    Text(data.bookSubtitle)
                        .font(Font.Pretendard.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Color.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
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
    }

    private var readButton: some View {
        Button(action: onReadBook) {
            HStack(spacing: 10) {
                Image("book")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)

                // TODO: 개인 완독 상태에 따른 문구와 리뷰 버튼은 상태 분기 작업에서 추가한다.
                Text("책 이어읽기")
                    .font(Font.Pretendard.headline)
            }
            .foregroundStyle(Color.textOnAccent)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Color.actionPrimaryBackground, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}
