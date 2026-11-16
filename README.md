<div align="center">

  <img src="docs/images/reto-app-icon.png" width="80" alt="RETO 앱 아이콘" />

  # RETO(리토)

  **같은 책, 서로 다른 생각을 한 판에.**

  같은 책을 각자의 속도로 읽으며 메모와 대화를 나누고,<br />
문장 위에서 서로의 생각을 쌓아가는 온라인 교환독서 앱

  <br />

  ![Platform](https://img.shields.io/badge/Platform-iPadOS%2026%2B-9A6342?style=flat-square)
  ![Swift](https://img.shields.io/badge/Swift-5.0-C47A50?style=flat-square&logo=swift&logoColor=white)
  ![UI](https://img.shields.io/badge/UI-SwiftUI-E8AA7C?style=flat-square&logo=swift&logoColor=white)
  ![Backend](https://img.shields.io/badge/Backend-Firebase-F2C98C?style=flat-square&logo=firebase&logoColor=493326)

  <br />

  [서비스 소개](#-reto-소개) &nbsp;·&nbsp; [주요 기능](#-주요-기능) &nbsp;·&nbsp; [기술 구성](#-기술-구성)
</div>

<br />

## 🍕 RETO 소개

**RETO는 같은 책을 읽으며 서로의 생각을 나누고 쌓아가는 교환독서 앱**이에요.

책을 읽다가 마음에 남는 문장에 메모를 남기고, 다른 사람의 시선을 발견하고, 이야기를 이어갈 수 있어요. 각자의 생각은 피자의 토핑처럼 차곡차곡 쌓이고, 모두가 책을 끝까지 읽으면 함께 만든 피자 한 판이 완성됩니다.

<br />

## 📖 주요 기능

### 01 &nbsp; 함께 읽을 책과 친구를 만나요

책을 골라 교환독서 방을 만들고, 초대코드를 공유해 함께할 사람을 초대해요. 각자 고른 토핑으로 방 안에서 나만의 개성을 표현할 수 있어요.

### 02 &nbsp; 책 위에 생각을 남겨요

각자의 속도로 책을 읽으며 글, 손글씨, 사진, 음성으로 떠오른 생각을 기록해요. 같은 페이지에 남겨진 서로의 메모를 보며 나와 다른 시선도 발견할 수 있어요.

### 03 &nbsp; 이야기를 이어가요

책을 읽으며 나누고 싶은 이야기를 대화의 장에 남겨요. 댓글과 투표로 서로의 생각을 더 깊이 나눌 수 있어요.

### 04 &nbsp; 함께한 독서를 간직해요

독서를 마친 뒤 별점과 한줄평을 남겨요. 모두가 완독하면 홈에서 우리가 함께 완성한 피자를 만나볼 수 있어요.

<br />

## ♿ 손쉬운 사용

### 보이스오버 (VoiceOver)

화면을 보지 않고도 교환독서 방을 탐색하고 책을 읽을 수 있어요. 읽다가 문단 주변에 메모가 있다는 안내를 들으면, 친구의 텍스트 메모를 읽거나 음성 메모를 재생하고 대화의 장을 열 수 있어요.

### 음성 명령 (Voice Control)

iPhone이나 iPad의 음성 명령을 켜면, 버튼 이름이나 화면에 표시된 번호를 말해 버튼을 선택할 수 있어요. 리토는 VoiceOver 사용자를 위한 독서 음성 명령도 제공해요. 책을 읽다가 “다음”이나 “이전”이라고 말하면 페이지를 넘길 수 있어요.

### 더 큰 텍스트 (Larger Text)

기기의 글자 크기를 키우면 로그인, 책장, 교환독서 방, 설정 등에서 글자가 커지고 화면 배치도 달라져요. 전자책을 읽을 때는 두 손가락을 벌려 페이지를 최대 5배까지 확대할 수 있어요.

### 색상 사용 없이 구별 (Differentiate Without Color Alone)

입력에 오류가 있으면 경고 아이콘과 안내 문구로 어떤 내용을 고쳐야 하는지 알려줘요. 방을 만들 때는 선택한 책에 체크 표시가 나타나고, 방에서는 독서 진도를 숫자로도 볼 수 있어요.

### 색상 대비 (Sufficient Contrast)

입력 영역과 방 카드의 일부 색상을 조정했어요. 로그인 입력칸의 안내 문구처럼 대비를 더 높여야 하는 부분은 보완 중이에요.

### 동작 줄이기 (Reduced Motion)

기기에서 동작 줄이기를 켜면, 종이가 말리는 책장 넘김 대신 페이지가 부드럽게 바뀌어요. 홈 캐릭터의 움직임과 피자 제작·완독 축하 애니메이션도 줄어들어요.

<br />

## 🛠 기술 구성

| 영역 | 기술 |
| :--- | :--- |
| 앱 | Swift, SwiftUI |
| 전자책 | Readium Swift Toolkit, EPUB |
| 백엔드 | Firebase Authentication, Cloud Firestore, Cloud Storage, Cloud Functions |
| 알림 | Firebase Cloud Messaging |
| 의존성 관리 | Swift Package Manager |

<br />

## 🗂 프로젝트 구조

```text
BookPizza/
├── Sources/
│   ├── App/             앱 진입점과 공통 환경
│   ├── Features/        화면과 기능별 구성
│   ├── Models/          앱 데이터 모델
│   ├── Services/        데이터 접근 및 외부 서비스
│   └── Shared/          공통 컴포넌트와 유틸리티
├── Assets.xcassets/     이미지와 컬러 에셋
└── Resources/           앱 리소스

functions/               Firebase Cloud Functions
firestore.rules          Firestore 보안 규칙
storage.rules            Storage 보안 규칙
```

<br />


---

<div align="center">
  <sub>Apple Developer Academy @ POSTECH Cohort 5<br />C6 Team JIBIN</sub>
</div>
