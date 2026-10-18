//
//  RoomSettingsView.swift
//  BookPizza
//
//  Created by JISEOK SONG on 10/17/26.
//

import SwiftUI
import UIKit

/// 방 이름·내 토핑·초대코드를 보여주는 방 설정 화면.
struct RoomSettingsView: View {
    @State private var viewModel: RoomSettingsViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isRoomNameFocused: Bool

    private let onRoomNameSaved: (String, String) -> Void

    init(
        viewModel: RoomSettingsViewModel,
        onRoomNameSaved: @escaping (String, String) -> Void = { _, _ in }
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onRoomNameSaved = onRoomNameSaved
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
        .overlay(alignment: .bottom) {
            if let feedback = viewModel.feedback {
                BookcaseFeedbackView(message: feedback.message)
                    .padding(.horizontal, 32)
                    // 하단 나가기 버튼을 가리지 않고 그 위에 표시한다.
                    .padding(.bottom, 56)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.feedback?.id)
        .task(id: viewModel.feedback?.id) {
            guard let feedback = viewModel.feedback else { return }
            do {
                try await Task.sleep(for: .seconds(2))
                viewModel.dismissFeedback(id: feedback.id)
            } catch {
                // 새 안내가 표시되거나 화면을 떠나면 이전 타이머를 취소한다.
            }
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
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    TextField("방 이름", text: $viewModel.roomName)
                        .font(Font.Pretendard.body)
                        .foregroundStyle(Color.textPrimary)
                        .autocorrectionDisabled()
                        .focused($isRoomNameFocused)
                        .submitLabel(.done)
                        .onSubmit(saveRoomName)
                        .disabled(viewModel.isSavingRoomName)
                        .padding(.horizontal, 20)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(Color.surfaceInput, in: RoundedRectangle(cornerRadius: 16))
                        .overlay {
                            if viewModel.roomNameErrorMessage != nil {
                                RoundedRectangle(cornerRadius: 16)
                                    .strokeBorder(Color.borderError, lineWidth: 1)
                            }
                        }

                    if let message = viewModel.roomNameErrorMessage {
                        Text(message)
                            .font(Font.Pretendard.caption)
                            .foregroundStyle(Color.textError)
                    }
                }

                Button(action: saveRoomName) {
                    if viewModel.isSavingRoomName {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                                .tint(Color.textOnAccent)
                            Text("저장 중")
                        }
                    } else {
                        Text("수정하기")
                    }
                }
                .buttonStyle(.primary)
                .frame(width: 140)
                .disabled(!viewModel.canSaveRoomName)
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
                    viewModel.copyInviteCode { UIPasteboard.general.string = $0 }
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

    private func saveRoomName() {
        guard viewModel.canSaveRoomName else { return }
        isRoomNameFocused = false
        Task {
            if let name = await viewModel.saveRoomName() {
                onRoomNameSaved(viewModel.roomId, name)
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
    @State private var roomService = MockRoomService()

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
                myCharacter: myMember?.character,
                roomService: roomService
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
