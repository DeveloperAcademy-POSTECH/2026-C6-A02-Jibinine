<div align="center">

  <img src="docs/images/reto-app-icon.png" width="160" alt="RETO 앱 아이콘" />

  # RETO · 리토

  **같은 책을 읽고, 서로의 생각을 나누는 시간**

  혼자 읽던 책에 서로의 시선을 더해요.<br />
  한 사람 한 사람의 이야기가 모여, 우리만의 독서가 완성됩니다.

  <br />

  ![Platform](https://img.shields.io/badge/Platform-iPadOS%2026%2B-9A6342?style=flat-square)
  ![Swift](https://img.shields.io/badge/Swift-5.0-C47A50?style=flat-square&logo=swift&logoColor=white)
  ![UI](https://img.shields.io/badge/UI-SwiftUI-E8AA7C?style=flat-square&logo=swift&logoColor=white)
  ![Backend](https://img.shields.io/badge/Backend-Firebase-F2C98C?style=flat-square&logo=firebase&logoColor=493326)

  <br />

  [서비스 소개](#-reto-소개) &nbsp;·&nbsp; [주요 기능](#-주요-기능) &nbsp;·&nbsp; [기술 구성](#-기술-구성) &nbsp;·&nbsp; [시작하기](#-시작하기)
</div>

<br />

## 🍕 RETO 소개

**RETO는 같은 책을 읽으며 서로의 생각을 나누고 쌓아가는 교환독서 서비스**예요.

책을 읽다가 마음에 남는 문장에 메모를 남기고, 다른 사람의 시선을 발견하고, 이야기를 이어갈 수 있어요. 각자의 생각은 피자의 토핑처럼 차곡차곡 쌓이고, 모두가 책을 끝까지 읽으면 함께 만든 피자 한 판이 완성됩니다.

<br />

## 📖 주요 기능

### 01 &nbsp; 함께 읽을 책과 친구를 만나요

책을 골라 교환독서 방을 만들고, 초대코드를 공유해 함께할 사람을 초대해요. 각자 고른 토핑으로 방 안에서 나만의 개성을 표현할 수 있어요.

### 02 &nbsp; 책 위에 생각을 남겨요

EPUB 책을 읽으며 글, 손글씨, 사진, 음성으로 떠오른 생각을 기록해요. 같은 페이지에 남겨진 서로의 메모를 보며 나와 다른 시선도 발견할 수 있어요.

### 03 &nbsp; 이야기를 이어가요

책을 읽으며 나누고 싶은 이야기를 대화의 장에 남겨요. 댓글과 투표로 서로의 생각을 더 깊이 나눌 수 있어요.

### 04 &nbsp; 함께한 독서를 간직해요

독서를 마친 뒤 별점과 한줄평을 남겨요. 모두가 완독하면 홈에서 우리가 함께 완성한 피자를 만나볼 수 있어요.

<br />

## 🛠 기술 구성

| 영역 | 기술 |
| :--- | :--- |
| 앱 | Swift, SwiftUI |
| 전자책 | Readium Swift Toolkit, EPUB |
| 백엔드 | Firebase Authentication, Cloud Firestore, Cloud Storage, Cloud Functions |
| 알림 | Firebase Cloud Messaging |
| 분석 | Microsoft Clarity |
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

## 🚀 시작하기

1. 저장소를 클론하고 `BookPizza.xcodeproj`를 Xcode에서 열어요.
2. 팀에서 공유받은 `GoogleService-Info.plist`를 저장소 루트에 놓아요. 이 파일은 Git에 포함되지 않아요.
3. Xcode에서 Swift Package 의존성이 내려받아질 때까지 기다려요.
4. `BookPizza` 스킴과 iPad 시뮬레이터를 선택한 뒤 실행해요. 실제 기기에서 실행하려면 서명 설정도 확인해 주세요.

앱 타깃의 최소 지원 버전은 **iPadOS 26.0**입니다. Firebase 기능을 사용하려면 연결된 프로젝트와 데이터 설정이 필요해요.

<br />

---

<div align="center">
  <sub>함께 읽으면, 생각이 더 풍성해져요.</sub><br />
  <strong>Made with 🍕 by C6 Team 지빈이네</strong>
</div>
