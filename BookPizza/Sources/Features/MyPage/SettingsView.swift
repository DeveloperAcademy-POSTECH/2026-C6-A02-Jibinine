//
//  SettingsView.swift
//  BookPizza
//
//  Created by kosoobin on 10/16/26.
//

import SwiftUI

/// 마이페이지 설정 화면
/// TODO: 추후 마이페이지 관련 이슈 판 뒤에 디자인 적용 + 닉네임 수정, 알림 설정, 약관 등 추가 (지금은 로그아웃/탈퇴만 임시 디자인 적용)
struct SettingsView: View {
    @Environment(SessionStore.self) private var session
    @State private var viewModel: SettingsViewModel

    init(viewModel: SettingsViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        List {
            Section("계정") {
                Button("로그아웃") {
                    viewModel.isConfirmingSignOut = true
                }
                .foregroundStyle(Color.textPrimary)

                Button("탈퇴하기", role: .destructive) {
                    viewModel.requestDeletion()
                }
            }
        }
        .navigationTitle("설정")
        .disabled(viewModel.isProcessing)
        .overlay {
            if viewModel.isProcessing {
                ProgressView()
            }
        }
        .task {
            await viewModel.load()
        }
        // 로그아웃 확인
        .alert("로그아웃할까요?", isPresented: $viewModel.isConfirmingSignOut) {
            Button("취소", role: .cancel) {}
            Button("로그아웃", role: .destructive) {
                Task { await session.signOut() }
            }
        }
        // 탈퇴 확인 (Apple 계정)
        .alert("정말 탈퇴할까요?", isPresented: $viewModel.isConfirmingAppleDeletion) {
            Button("취소", role: .cancel) {}
            Button("탈퇴하기", role: .destructive) {
                Task { await deleteAccount { await viewModel.deleteWithApple() } }
            }
        } message: {
            Text(Self.deletionWarning + "\n본인 확인을 위해 Apple 로그인을 한 번 더 진행해요.")
        }
        // 탈퇴 확인 + 비밀번호 입력 (이메일 계정)
        .alert("정말 탈퇴할까요?", isPresented: $viewModel.isAskingPassword) {
            SecureField("비밀번호", text: $viewModel.password)
            Button("취소", role: .cancel) {
                viewModel.password = ""
            }
            Button("탈퇴하기", role: .destructive) {
                Task { await deleteAccount { await viewModel.deleteWithPassword() } }
            }
        } message: {
            Text(Self.deletionWarning + "\n본인 확인을 위해 비밀번호를 입력해 주세요.")
        }
        // 에러
        .alert(
            "탈퇴 실패",
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            )
        ) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    private static let deletionWarning = "참여 중인 교환독서에서 모두 나가고 계정 정보가 삭제돼요. 되돌릴 수 없어요."

    private func deleteAccount(_ action: () async -> Bool) async {
        if await action() {
            await session.refresh() // 계정이 없으므로 → signedOut → 로그인 화면
        }
    }
}

#Preview {
    let services = AppServices.mock
    NavigationStack {
        SettingsView(viewModel: SettingsViewModel(userId: "user-1", services: services))
    }
    .environment(SessionStore(services: services))
}
