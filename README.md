<div align="center">

<img width="100%" alt="KLAS+ 배너" src="https://github.com/user-attachments/assets/07fe0e11-a03e-4a2c-8912-9a6c1b3d8739" />

<br />
<br />

**광운대학교 학사포털 KLAS 모바일 앱 개선 프로젝트**

<p>
  <img src="https://img.shields.io/badge/Kotlin_Multiplatform-7F52FF?style=flat-square&logo=kotlin&logoColor=white" alt="Kotlin Multiplatform" />
  <img src="https://img.shields.io/badge/Android-Jetpack_Compose-3DDC84?style=flat-square&logo=android&logoColor=white" alt="Android Jetpack Compose" />
  <img src="https://img.shields.io/badge/iOS-SwiftUI-000000?style=flat-square&logo=apple&logoColor=white" alt="iOS SwiftUI" />
</p>

<p>
  <a href="https://play.google.com/store/apps/details?id=com.icecream.kwklasplus">
    <img src="https://github.com/user-attachments/assets/7ff71270-ff8d-4093-83bb-365a0f9fb48f" alt="Google Play에서 다운로드" width="170" />
  </a>
  &nbsp;&nbsp;
  <a href="https://apps.apple.com/kr/app/klas/id6820491776?itscg=30200&itsct=apps_box_badge&mttnsubad=6820491776">
    <img src="https://toolbox.marketingtools.apple.com/api/v2/badges/download-on-the-app-store/black/ko-kr?releaseDate=1794182400" alt="App Store에서 다운로드" width="160" />
  </a>
</p>

<p>
  <a href="#주요-기능">주요 기능</a> &nbsp;·&nbsp;
  <a href="#프로젝트-구성">프로젝트 구성</a> &nbsp;·&nbsp;
  <a href="#프로젝트-빌드">프로젝트 빌드</a> &nbsp;·&nbsp;
  <a href="#기여-및-보안">기여 및 보안</a>
</p>

</div>

---

KLAS+는 기존 광운대학교 학사포털 KLAS 모바일 앱의 사용성을 개선한 비공식 앱입니다. 자주 사용하는 학사 기능을 더 빠르게 확인하고 처리할 수 있도록 모바일에 최적화된 UI와 여러 편의 기능을 제공합니다.

> [!WARNING]
> KLAS+는 광운대학교의 공식 앱이 아니며, 스마트 인증 우회 및 푸시 알림 등 일부 기능을 지원하지 않으므로 공식 앱의 보조 수단으로 사용해 주시기 바랍니다. 본 앱을 불법적인 목적으로 사용하여 발생하는 모든 불이익에 대해 개발자는 어떠한 책임도 지지 않습니다.

---

## 주요 기능

### 학사 정보를 한곳에서
- **시간표 조회**: 오늘의 수업과 전체 시간표를 한눈에 확인
- **할 일 관리**: 미수강 온라인 강의 및 미제출 과제를 빠르게 파악
- **학사 캘린더**: 학사 일정 조회 및 캘린더 연동
- **캠퍼스 소식**: 학사 공지사항 및 오늘의 학식 메뉴 확인
- **학기 전환**: 학기 선택을 통한 이전·현재 학기 정보 조회
- **홈 화면 위젯**: 시간표 및 캘린더 위젯으로 앱 실행 없이 즉시 확인

### 강의와 과제
- **과목별 강의 홈**: 수강 과목별 핵심 정보와 공지·게시글 통합 조회
- **빠른 바로가기**: 과제·퀴즈·시험 및 강의계획서 즉시 접근
- **파일 입출력**: 강의 자료 다운로드 및 과제 파일 업로드 지원
- **모바일 UI 개선**: KLAS 메뉴 검색 및 모바일 환경에 최적화된 웹 화면 제공

### 온라인 강의
- **인앱 플레이어**: 앱 내 온라인 강의 직접 재생
- **편의 컨트롤**: 재생 위치 탐색 및 배속 조절 지원
- **진도 연동**: 시청 기록 기반 학습 진도 자동 반영
- **PiP 모드**: Picture-in-Picture(PiP) 지원으로 멀티태스킹 환경에서 수강 가능

### 출석과 학생증
- **QR 출석**: 모바일에 최적화된 QR 스캔 및 출석 화면 빠른 진입
- **모바일 신분증**: 학생증 및 중앙도서관 이용증 QR 조회
- **빠른 접근**: 홈 화면 위젯과 딥링크를 통한 즉시 실행

### 성적과 학업 정보
- **성적 분석**: 학기별 성적 조회 및 성적 추이 시각화
- **학업 지표**: 석차 및 장학 관련 정보 확인
- **KLAS AI**: KLAS 학사 정보를 기반으로 질의응답을 제공하는 AI 어시스턴트

### 보안과 사용성
- **앱 잠금**: PIN 번호 및 지문·Face ID 생체인증 지원
- **테마 연동**: 시스템 설정에 따른 Light / Dark Mode 자동 전환
- **안전한 인증 저장**: 로그인 및 세션 정보의 안전한 로컬 저장
- **네이티브 연동**: 외부 링크 처리, 파일 다운로드·업로드 등 OS 기능과 매끄러운 통합

---

## 프로젝트 구성

KLAS+는 **Android**와 **iOS**를 모두 지원합니다. 공통 비즈니스 로직은 **Kotlin Multiplatform(KMP)**으로 공유하고, 플랫폼별 UI와 OS 연동 기능은 각각 **Jetpack Compose**와 **SwiftUI**로 구현합니다.

```mermaid
flowchart TB
    subgraph Clients["네이티브 앱 레이어"]
        Android["androidApp<br/>Jetpack Compose · Android WebView<br/>QR · PiP · Widget"]
        iOS["iosApp<br/>SwiftUI · WKWebView<br/>QR · PiP · WidgetKit"]
    end

    Shared["shared (Kotlin Multiplatform)<br/>인증 · 세션 · API · 모델 · 정책 · 브리지 계약"]
    WebView["kw-klas-plus-webview<br/>별도 배포 WebView UI · KlasNativeBridge"]

    Android --> Shared
    iOS --> Shared
    Android <--> WebView
    iOS <--> WebView
```

| 경로 | 역할 |
| :--- | :--- |
| [`shared`](shared/src) | Kotlin Multiplatform 공통 인증·세션·API·모델·정책·브리지 계약 및 플랫폼별 소형 어댑터 |
| [`androidApp`](androidApp/src/main) | Jetpack Compose UI, Android WebView, QR·PiP·위젯 및 Android OS 연동 |
| [`iosApp`](iosApp/iosApp) | SwiftUI UI, WKWebView, QR·PiP·WidgetKit 및 iOS 시스템 연동 |
| [`kw-klas-plus-webview`](https://github.com/IceCream0910/kw-klas-plus-webview) | 별도 배포되는 WebView 화면 및 `KlasNativeBridge` 어댑터 |

아키텍처 설계 및 모듈 간 의존성에 대한 자세한 내용은 [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)를 참고해 주세요.

---

## 프로젝트 빌드

### 개발 환경 요구 사항

| 대상 | 필수 요구 사항 | 비고 |
| :--- | :--- | :--- |
| **공통 / Android** | JDK 21, Android SDK | Windows PowerShell에서는 `./gradlew.bat` 사용 |
| **iOS** | macOS, Xcode | 실기기 빌드 시 개인 `Config.local.xcconfig` 설정 필요 |

### Android

```sh
# 디버그 APK 빌드
./gradlew :androidApp:assembleDebug

# 공통 모듈 및 Android 단위 테스트 실행
./gradlew :shared:testAndroidHostTest :androidApp:testDebugUnitTest
```

### iOS

1. Xcode에서 [`iosApp/iosApp.xcodeproj`](iosApp/iosApp.xcodeproj) 프로젝트를 엽니다.
2. 실기기에서 실행·서명하려면 개인 `Config.local.xcconfig` 파일에 서명 정보를 설정한 뒤 빌드합니다.

---

## 기여 및 보안

### 기여하기
버그 제보, 기능 제안, 코드 기여는 언제나 환영합니다. 이슈 등록이나 Pull Request를 보내기 전에 [기여 가이드](CONTRIBUTING.md)를 먼저 확인해 주세요.

### 보안 취약점 제보

> [!IMPORTANT]
> 보안 취약점이나 계정·세션과 관련된 민감한 문제는 **절대 공개 이슈에 비밀 값이나 재현 정보를 남기지 마시고**, [hey@yuntae.in](mailto:hey@yuntae.in)으로 비공개 제보해 주시기 바랍니다.
