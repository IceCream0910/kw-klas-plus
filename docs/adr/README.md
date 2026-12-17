# ADR 목록

왜 이 방식을 선택했는지 알고 싶을 때 아래 기록을 참고해 주세요. 파일명은 `ADR-NNN-topic.md`로 통일합니다. 상태가 `Proposed`인 문서는 아직 구현 결정이 아닙니다.

| 문서 | 결정 | 상태 |
|---|---|---|
| [ADR-018](ADR-018-public-notice-push.md) | 공개 공지 서버 푸시(FCM 토픽·키워드 알림)와 공지 조회 API | Proposed; 공지 서버 구현, 앱·웹 미구현 |
| [ADR-017](ADR-017-ios-web-floating-back.md) | iOS WebView 헤더와 네이티브 뒤로가기 통합 | 로컬 구현; 배포·실기기 검증 별도 |
| [ADR-016](ADR-016-review-demo-mode.md) | 심사용 데모 인증·세션·데이터·요청 격리 | 구현·자동 검증 완료; 실기기·배포 검증 별도 |
| [ADR-012](ADR-012-unified-search.md) | 통합 검색 및 기존 Agent로 일회성 컨텍스트 전달 | 구현; 실제 KLAS·실기기 검증 대기 |
| [ADR-001](ADR-001-ios-player-pip.md) | iOS 온라인 강의 WKWebView/PIP | Accepted; 실기기 검증 별도 |
| [ADR-002](ADR-002-ios-library-qr-widget.md) | 개인정보를 공유하지 않는 도서관 QR 위젯 | Accepted |
| [ADR-003](ADR-003-min-platform-versions.md) | Android/iOS 최소 지원 OS | Accepted |
| [ADR-004](ADR-004-android-academic-widgets.md) | Android 학사 시간표·캘린더 위젯 | 구현 기준; 실기기 검증 대기 |
| [ADR-005](ADR-005-ios-academic-widgets.md) | iOS 학사 WidgetKit 확장 | Accepted; 새로고침은 [ADR-006](ADR-006-ios-widget-interactive-refresh.md), Clear/Tinted는 구현 후 실기기 검증 대기 |
| [ADR-006](ADR-006-ios-widget-interactive-refresh.md) | iOS 17 캘린더 위젯 AppIntent 새로고침 | Accepted; 실기기 검증 별도 |
| [ADR-007](ADR-007-native-home-navigation.md) | 네이티브 홈 하단 탐색과 웹 라우터 연결 | Accepted; 웹 저장소 동시 배포 대기 |
| [ADR-008](ADR-008-native-onboarding.md) | 네이티브 최초 온보딩 | Accepted; 실기기 검증 대기 |
| [ADR-009](ADR-009-login-funnel.md) | 인증 후 설정을 포함한 로그인 퍼널 | Accepted; 약관 전문 및 실기기 검증 대기 |
| [ADR-010](ADR-010-ios-liquid-glass.md) | iOS 26/27 Liquid Glass 적용 범위 | Accepted; 실기기 검증 대기 |
| [ADR-011](ADR-011-deadline-notifications.md) | DEADLINE 최신 조회 알림·웹 토글/네이티브 권한 시트 | Accepted; DEADLINE 전용 구현·자동 검증, 실기기/배포 검증 대기 |
| [ADR-012](ADR-012-deadline-notifications-native-implementation.md) | DEADLINE 알림 구현 구조 및 검증 기록 | ADR-011 구현 기록; 실기기/배포 검증 별도 |
| [ADR-013](ADR-013-deadline-notifications-webview-contract.md) | DEADLINE WebView 토글·Native 권한 시트 계약 | ADR-011 구현 계약; 웹 호환 배포 검증 별도 |

| [ADR-015](ADR-015-native-klas-api.md) | KLAS API Native bridge·구 빌드 서버 호환 | 구현; 실제 KLAS·실기기 검증 대기 |
| [ADR-014](ADR-014-native-sentry-observability.md) | Native Sentry 오류·운영 로그의 수집 경계 | Accepted; 실기기 crash·심볼 업로드 검증 별도 |

현재 코드의 모듈 경계는 [아키텍처](../ARCHITECTURE.md), M1~M7 당시 진행 상황은 [마이그레이션 기록](../kmp-migration/kmp_migration_tasks.md)에 있어요.
