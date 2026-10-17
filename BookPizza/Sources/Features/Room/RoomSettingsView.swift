//
//  RoomSettingsView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/17/26.
//

import SwiftUI

/// 방 이름·내 토핑·초대코드를 보여주는 방 설정 화면.
struct RoomSettingsView: View {
    @State private var viewModel: RoomSettingsViewModel
    @Environment(\.dismiss) private var dismiss

    init(viewModel: RoomSettingsViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                Text("방 설정")
                    .font(Font.Pretendard.display)
                    .tracking(-0.56)

                roomNameSection
                characterSection
                inviteCodeSection
            }
            .foregroundStyle(Color.textPrimary)
            .padding(.horizontal, 32)
            .padding(.top, 48)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.surfaceCanvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                // TODO: 마지막 참여자 여부에 따른 나가기 확인과 Service 처리를 연결한다.
            } label: {
                Text("방 나가기")
                    .font(Font.Pretendard.caption)
                    .foregroundStyle(Color.textSecondary)
                    .padding(.vertical, 12)
                    .padding(.horizontal, 32)
            }
            .buttonStyle(.plain)
            .background(Color.surfaceCanvas)
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(Color.iconPrimary)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .buttonSizing(.flexible)
                .frame(width: 50, height: 50)
                .padding(.leading, 16)
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    private var roomNameSection: some View {
        @Bindable var viewModel = viewModel

        return section("방 이름 수정") {
            HStack(spacing: 10) {
                TextField("방 이름", text: $viewModel.roomName)
                    .font(Font.Pretendard.body)
                    .foregroundStyle(Color.textPrimary)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(Color.surfaceInput, in: RoundedRectangle(cornerRadius: 16))

                Button("수정하기") {
                    // TODO: 방 이름 검증·저장과 방 상세 이름 갱신을 연결한다. 모든 참여자가 수정할 수 있다.
                }
                .buttonStyle(.primary)
                .frame(width: 140)
            }
        }
    }

    private var characterSection: some View {
        section("내 토핑 바꾸기") {
            HStack(spacing: 12) {
                HStack(spacing: 10) {
                    fieldLabel("현재 내 토핑", icon: "pizza")
                    Spacer(minLength: 10)

                    if let character = viewModel.myCharacter {
                        HStack(spacing: 6) {
                            Image(character.assetName)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 28, height: 28)
                            Text(character.title)
                                .font(Font.Pretendard.headline)
                                .foregroundStyle(characterTextColor(character))
                        }
                    } else {
                        Text("토핑 정보 없음")
                            .font(Font.Pretendard.body)
                            .foregroundStyle(Color.textSecondary)
                    }
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Color.surfaceCard, in: RoundedRectangle(cornerRadius: 16))

                Button {
                    // TODO: 이브의 토핑 선택 화면이 완성되면 현재 방·내 토핑을 전달한다.
                } label: {
                    Image("chevron-right")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.primary)
                .frame(width: 52)
                .clipShape(.circle)
            }
        }
    }

    private var inviteCodeSection: some View {
        section("방 초대코드") {
            HStack(spacing: 12) {
                HStack(spacing: 10) {
                    fieldLabel("초대코드", icon: "invite")
                    Spacer(minLength: 10)
                    Text(viewModel.inviteCode ?? "확인할 수 없음")
                        .font(Font.Pretendard.body)
                        .foregroundStyle(viewModel.inviteCode == nil ? Color.textSecondary : Color.textPrimary)
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Color.surfaceCard, in: RoundedRectangle(cornerRadius: 16))

                Button {
                    // TODO: 실제 초대코드 복사와 완료 피드백을 연결한다.
                } label: {
                    HStack(spacing: 4) {
                        Image("copy")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                        Text("복사하기")
                    }
                }
                .buttonStyle(.primary)
                .frame(width: 140)
                .disabled(viewModel.inviteCode == nil)
            }
        }
    }

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(Font.Pretendard.title2)
                .tracking(-0.36)
            content()
        }
    }

    private func fieldLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(icon)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 20, height: 20)
            Text(title)
                .font(Font.Pretendard.headline)
        }
        .foregroundStyle(Color.textAccent)
    }

    private func characterTextColor(_ character: RoomCardCharacter) -> Color {
        switch character {
        case .basil: .textCharacterBasil
        case .mushroom: .textCharacterMushroom
        case .tomato: .textCharacterTomato
        case .olive: .textCharacterOlive
        case .shrimp: .textCharacterShrimp
        case .pineapple: .textCharacterCheese
        }
    }
}

private struct RoomSettingsPreview: View {
    init() {
        RoomPreviewFonts.registerIfNeeded()
    }

    var body: some View {
        let detail = RoomDetailPreviewData.reading
        let myMember = detail.members.first { $0.id == detail.myMemberId }

        NavigationStack {
            RoomSettingsView(viewModel: RoomSettingsViewModel(
                roomId: detail.id,
                roomName: detail.name,
                inviteCode: detail.inviteCode,
                myCharacter: myMember?.character
            ))
        }
    }
}

#Preview("방 설정 · 세로", traits: .portrait) {
    RoomSettingsPreview()
}

#Preview("방 설정 · 가로", traits: .landscapeRight) {
    RoomSettingsPreview()
}
