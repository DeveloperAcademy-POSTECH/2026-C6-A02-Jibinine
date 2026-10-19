//
//  PolicyDocument+AccountDeletion.swift
//  BookPizza
//
//  Created by kosoobin on 10/19/26.
//

import Foundation

/// 회원 탈퇴 정책 (탈퇴 안내 화면에 표시)
/// - 애플 App Store 심사 기준(계정 삭제 기능 제공)과 개인정보 보호 원칙에 맞춰 작성
/// - 문구를 바꿀 때는 실제 탈퇴 로직(SettingsViewModel.deleteAccount)과 내용이 일치하는지 함께 확인할 것
nonisolated extension PolicyDocument {
    static let accountDeletion = PolicyDocument(
        title: "\(PolicyInfo.appName) 회원 탈퇴 정책",
        introduction: "\(PolicyInfo.operatorName)는 회원이 원하는 때에 \(PolicyInfo.appName) 이용을 종료하고 개인정보 삭제를 요청할 수 있도록 다음과 같이 회원 탈퇴 정책을 운영합니다.",
        sections: [
            Section(
                title: "1. 탈퇴 신청 방법",
                body: """
                회원은 앱 내 [마이페이지 > 설정 > 탈퇴하기]에서 직접 탈퇴할 수 있습니다. 탈퇴 전 본인 확인을 위해 비밀번호 입력 또는 Apple 로그인을 한 번 더 진행합니다.

                앱 이용이 어려운 경우 \(PolicyInfo.contactEmail)로 탈퇴를 요청할 수 있으며, 이 경우 계정 소유자 확인에 필요한 최소한의 확인 절차를 진행할 수 있습니다.
                """
            ),
            Section(
                title: "2. 탈퇴 처리 및 개인정보 삭제",
                body: """
                탈퇴는 신청 즉시 처리되며, 처리가 완료되면 로그인 화면으로 이동합니다.

                탈퇴가 완료되면 해당 계정의 이용이 종료되며, 가입 시 수집한 이메일 주소, 닉네임과 로그인 정보를 지체 없이 삭제합니다. Apple로 로그인한 회원은 책을피자와 Apple 계정의 연결도 함께 해제됩니다.

                팀 지빈이네는 탈퇴한 회원의 개인정보를 별도로 보관하지 않습니다. 다만, 관계 법령에 따라 보관해야 하는 의무가 발생한 경우에는 해당 법령에서 정한 정보와 기간에 한하여 별도로 보관하고, 그 기간이 끝나면 지체 없이 파기합니다.
                """
            ),
            Section(
                title: "3. 이용 기록 및 작성 콘텐츠",
                body: """
                회원 계정에 연결된 위시리스트, 앱 알림 설정, 교환독서 참여 정보(읽은 페이지, 선택한 토핑 등)는 탈퇴 시 함께 삭제됩니다.

                회원이 작성해 다른 이용자에게 공개된 리뷰(별점, 한줄평)와 교환독서 방에 남긴 메모도 탈퇴 시 함께 삭제되며, 이후 다른 이용자에게 보이지 않습니다.

                참여 중이던 교환독서 방에서는 자동으로 나가게 되며, 회원이 만든 방은 다른 참여자의 이용을 위해 유지됩니다.
                """
            ),
            Section(
                title: "4. 복구 및 재가입",
                body: "탈퇴로 삭제된 계정과 개인정보, 작성한 콘텐츠는 복구할 수 없습니다. 이후 다시 가입하더라도 이전 계정의 정보와 이용 기록은 복원되지 않습니다."
            ),
            Section(
                title: "5. 앱 삭제와 회원 탈퇴",
                body: "기기에서 책을피자 앱을 삭제하는 것만으로는 회원 탈퇴 또는 개인정보 삭제가 완료되지 않습니다. 개인정보 삭제를 원하시는 경우 회원 탈퇴 절차를 진행해 주세요."
            ),
            Section(
                title: "6. 문의",
                body: """
                운영자: \(PolicyInfo.operatorName)
                문의 이메일: \(PolicyInfo.contactEmail)
                시행일: \(PolicyInfo.effectiveDate)
                """
            )
        ]
    )
}
