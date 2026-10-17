# 텍스트 메모 연결 안내

## 사용 흐름

- 상단 T → 기준 페이지 안을 탭 → 텍스트 입력 → 손 아이콘으로 읽기 모드.
- 내 메모를 탭하면 편집한다. 위쪽 이동 핸들로 위치, 오른쪽 아래 핸들로 상자 크기를 조절한다.
- 휴지통은 내 메모만 삭제한다. 빈 메모는 편집 완료 시 제거한다.
- 다른 참여자의 메모를 탭하면 읽기 전용 상세 화면에서 긴 내용까지 볼 수 있다.
- T/편집 모드에서는 드래그 책장 넘기기를 막는다. 손 아이콘으로 읽기 모드로 돌아간다.
- 상단 바는 기존 text(T)/draw/image/mic/emoji/touch/comment-plus/eye-on 에셋과 Color.iconAccent를 사용한다.
- 대화 아이콘은 편집 중에도 그대로 유지한다. 입력 종료는 손 아이콘/빈 페이지 탭/페이지 이동으로 처리한다.
- 눈 버튼은 현재 비활성화 상태다. 다른 참여자의 필기 보이기/숨기기는 추후 구현한다.
- 아직 미구현인 필기/사진/음성/이모지/대화 버튼은 비활성화한다. 사용 안내/동기화 문구와 준비 중 팝업은 표시하지 않는다.
- 로딩 중에는 스피너만 표시하고 로딩 문구는 표시하지 않는다. 상단 버튼은 선택/누름 시 불투명한 iconAccent 배경과 iconOnAccent 아이콘을 사용한다.
- 키보드는 본문 위에 표시한다. 키보드와 오류 배너 때문에 본문 높이/배율이 변하지 않도록 처리한다.
- 본문과 메모를 같은 기준 페이지에서 함께 배율 변환한다. 세로 1쪽/가로 2쪽 모두 같은 저장 위치를 쓴다.

## 실제 Firebase 연결

ReadingView의 기본 서비스는 FirestoreAnnotationService다. 앱의 FirebaseApp.configure()가 먼저 실행되어야 한다.
로그인 사용자 uid와 전달된 Participant.userId가 같아야 한다. 방은 실제 rooms 문서,
참여자는 participants/{roomId}_{uid} 문서로 존재해야 한다. 가짜 room/user ID로는 실제 공유를 테스트할 수 없다.
기존 모델과 AppServices는 변경하지 않았다. 인증/방 진입 담당자가 실제 Book/Participant를 전달하면 된다.

저장 경로: rooms/{roomId}/annotations/{annotationId}

각 문서는 작성자, 책, 원본/레이아웃 버전, 페이지 키, 내용, 정규화 좌표, 색과 시각을 가진다.
표시 색은 participants를 방 단위로 실시간 구독해 작성자 ID로 현재 색을 찾는다.
RoomService.updateColor로 참여자의 색을 변경하면 이전 페이지를 포함한 기존 메모도 새 색으로 표시된다.
Annotation.color는 참여자가 방을 나가서 조회되지 않을 때 사용하는 대체 색이다. 기존 문서 일괄 수정/마이그레이션은 필요 없다.
팔레트는 ParticipantColor+Annotation.swift의 Reading 전용 임시 팔레트다.
자동 저장은 입력을 약 350ms 단위로 합치며, 같은 메모의 생성/수정/삭제는 순서대로 전송한다.
상대 화면에는 Firestore snapshot listener로 전달한다. 상대방의 매 키 입력이나 커서 위치를 전송하는 협업 편집기는 아니다.
실패하면 초안을 화면에 유지하고 재시도를 제공한다. 오프라인에서 이미 Firestore에 전달한 쓰기는 SDK 캐시를 사용한다.
아직 전송하지 않은 빈 초안까지 앱 강제 종료 후 복구하는 별도 초안 저장소는 없다.

## 보안 규칙 — 별도 병합/배포 필요

annotation.firestore.rules.example은 배포하지 않은 병합 예시다. 기존 팀 규칙 전체를 덮어쓰면 안 된다.
참여자만 읽고, 본인의 메모만 생성/수정/삭제하도록 하는 하위 match를 팀 규칙에 병합하고 에뮬레이터에서 검증해야 한다.
특히 기존 재귀 catch-all의 테스트 모드 또는 `request.auth != null` 허용이 남아 있으면,
규칙은 OR로 평가되므로 이 하위 규칙만 추가해도 소유권이 보호되지 않는다. 넓은 허용 규칙을 함께 정리해야 한다.
클라이언트의 작성자 검사만으로 서버 보안이 보장되는 것은 아니다. 이번 작업에서는 콘솔/운영 규칙을 변경하지 않았다.

권장 규칙 테스트: 비로그인 거부, 방 밖 사용자 읽기/쓰기 거부, 참여자 전체 읽기 허용,
본인 생성/수정/삭제 허용, 타인 수정/삭제 거부, author/room/book/page/color 변경 거부,
잘못된 좌표/길이/시각 거부. 참여자 색상 구독에는 participants의 해당 방 조회 권한도 필요하다.
기존 규칙이 본인 Participant 문서만 읽도록 되어 있다면 방 참여자 목록 조회를 허용하도록 Firebase 담당자와 함께 검토해야 한다.
실제 배포 전 Firebase 담당자와 함께 검증할 것.

## Preview / 로컬 개발

Preview는 MockAnnotationService를 명시적으로 주입하여 실제 Firebase를 호출하지 않는다.
로그인/백엔드 없이 시험하려면 ReadingView(..., annotationService: MockAnnotationService())로 실행한다.
같은 Mock 인스턴스를 서로 다른 Participant의 리더에 주입하면 메모를 공유할 수 있다.
Mock 색상 변경은 같은 MockAnnotationService 인스턴스의 setParticipantColor(roomID:userID:color:)로 재현한다.
기존 MockRoomService와는 별도 인메모리 저장소다. 실제 RoomService.updateColor 변경 구독은 Firestore 모드에서 동작한다.
Mock은 인메모리이므로 재실행 시 사라진다. 실제 저장 확인은 인증된 Firestore 모드에서 한다.

## 현재 지원 범위 및 실기기 확인

- 이번 구현은 텍스트 상자다. PencilKit 자유 필기/음성/사진은 아직 포함하지 않았다.
- 같은 책이어도 EPUB 바이트 또는 레이아웃 버전이 달라지면 메모를 섞지 않는다.
- WebKit/폰트 차이로 기기 OS가 다르면 분할이 달라질 여지가 있다. 같은 원본/설정의 서로 다른 iPad에서
  페이지 수와 문장 위치 일치를 검증해야 한다. 임의의 EPUB에서 영구적인 문장 앵커를 보장하는 구현은 아니다.
- 체크: 한글 조합 중 완료/회전, 긴 메모 스크롤, 상자 드래그/크기 조절, 마지막 홀수 쪽,
  빠른 생성 후 삭제, 오프라인 후 재연결, 두 계정 실시간 공유, 타인 메모 수정 불가.

관련 문서: https://firebase.google.com/docs/firestore/query-data/listen
https://firebase.google.com/docs/firestore/security/rules-conditions
https://firebase.google.com/docs/firestore/security/rules-fields
