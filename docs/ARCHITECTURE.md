# KLAS+ 아키텍처

KLAS+는 KMP 공통 코어 위에 Android Compose와 iOS SwiftUI 앱을 얹습니다. 대부분의 화면은 별도 배포되는 [WebView 웹 앱](https://github.com/IceCream0910/kw-klas-plus-webview)이 맡아요.

## 모듈과 의존 방향

통합 검색은 기존 학습 응답에서 추출한 최소 DTO를 웹으로 전달하며 검색·제한된 메타데이터 캐시는 WebView가 소유합니다. 신규 검색 브리지는 KLAS+ origin의 최상위 프레임에만 노출합니다. 검색 오버레이는 기존 Agent UI를 공유하며, 질문과 검색 결과 컨텍스트를 별도로 표시하고 사용자가 전송하기 전에는 AI 요청을 시작하지 않습니다. 기존 `/agent` 이동에는 Native 메모리의 60초 일회성 컨텍스트 전달 계약도 유지합니다. 계약·캐시 무효화·검증 범위·롤백은 [ADR-012](adr/ADR-012-unified-search.md)를 따릅니다. 기존 SESSION 저장 경로는 변경하지 않습니다.

| 모듈 | 소유권 |
|---|---|
| `shared/commonMain` | Ktor API/DTO, 인증·세션·도메인 정책, repository/use case, 플랫폼 중립 상태, URL·브리지 명령/이벤트 모델과 port |
| `shared/androidMain`, `shared/iosMain` | HTTP engine, 저장소·암호화·쿠키 및 UI 수명주기와 무관한 작은 OS adapter |
| `androidApp` | Compose/Activity, Android WebView holder, QR·PIP·위젯·파일·생체인식 등의 앱/화면 adapter |
| `iosApp` | SwiftUI/WKWebView holder, WidgetKit, 파일·카메라·LocalAuthentication 및 앱 수명주기 |

```mermaid
flowchart LR
    A[androidApp<br/>Compose · WebView · OS 기능] --> C[shared/commonMain<br/>공통 정책 · API · 계약]
    I[iosApp<br/>SwiftUI · WKWebView · OS 기능] --> C
    A --> D[shared/androidMain<br/>작은 OS adapter]
    I --> E[shared/iosMain<br/>작은 OS adapter]
    D --> C
    E --> C
```

`commonMain`에는 `Context`, `Activity`, `WebView`, `UIViewController`, `WKWebView`, Compose·SwiftUI 타입을 넣지 마세요. 공통 의미는 port/result로 표현하고, 화면이나 WebView 수명주기에 묶인 구현은 각 앱에 둡니다. 큰 OS 기능을 무조건 `expect/actual`로 만들 필요도 없어요.

## 인증·세션·저장소

심사용 데모 모드는 [ADR-016](adr/ADR-016-review-demo-mode.md)을 따른다. 예약 계정은 실제 암호화·인증 전에 분리하고 잘못된 데모 비밀번호도 학교에 전송하지 않는다. 데모 SESSION과 fixture는 메모리에만 존재하며 기존 계정·SESSION·cookie는 보존한다. 데모 로그인 여부는 별도 플랫폼 설정의 `demo_session_active`에 기록해 명시적 로그아웃 전까지 복원하고, 프로세스 재시작 시 fixture 데이터는 초기화한다. Android 공통 의존성과 위젯 관찰 대상은 일반 계정 `AppPrefs.MAIN`에 고정하고 화면용 preferences만 전환한다. iOS 위젯의 데모 종료 정리는 앱 수명에 맞춰 한 번 등록한다. Native Ktor·WebView 학교 요청과 웹 legacy proxy fallback을 차단하고 공통 fixture만 사용한다. 신뢰된 origin의 document-start 마커로 Native·웹 상태를 공유하며 브리지 검증은 유지한다. 데모 캘린더·제출·진행률은 메모리에서만 변경하고 로그아웃 시 폐기한다. 위협: 잘못된 데모 계정의 실서버 전송, 미지원 경로의 실서버 fallback, 실제 웹 캐시 노출, 로그아웃 후 늦은 응답, 실계정 알림 ledger·위젯 cache·출입증 저장소의 의도하지 않은 변경이다. 관련 회귀 테스트와 호환 배포·롤백은 ADR에 기록한다.

데모에서도 QR 스캐너·출석 Repository·Native 강의 플레이어·PIN/생체인식 화면·알림 동의 UI·위젯 렌더러는 실계정 경로를 사용한다. 학교 요청만 `DemoFixtures`가 응답한다. 샘플 출석 QR은 `KLASPLUS-DEMO-ATTENDANCE`이며 다른 QR은 거절한다. 앱 잠금은 계정과 무관한 실제 기기 설정으로 사용자 조작에 따라 보안 저장소에 저장하고, 데모 로그아웃으로 해제하지 않는다. 마감 알림의 데모 동의와 ledger는 메모리에서 별도로 관리하며 실계정 ledger/알림을 취소하지 않는다. 권한 동의 뒤 5초 후 OS 로컬 테스트 알림을 등록한다. APNs/FCM/학교 서버는 사용하지 않는다. 데모용 Native 동의 요청은 음수 attempt로 구분해 종료 후 실제 계정의 동의 요청을 완료할 수 없게 한다. iOS 위젯은 별도 App Group 표시 파일과 데모 marker를 사용하고 확장 새로고침에서 학교 요청을 하지 않는다. Android는 일반 cache를 유지하며 더미 snapshot만 렌더러에 전달한다. 종료 시 테스트 알림과 데모 위젯 표시를 제거한다. 데모 영상의 제어 호환 객체와 상태 모니터는 Native 공통 `DemoPlayer.installController()`가 주입한다. Android 데모 재생도 기존 단일 재생 소유권을 획득하며 버튼/PiP 액션은 공통 플레이어 스크립트를 실행한다. 웹의 키보드 핸들러 또는 호환 객체 제공에 의존하지 않는다. 데모 영상 URL은 실배포 리디렉션 목적지 `/demo/native-player`와 기존 `.html` 경로만 동일 HTTPS origin에서 허용한다. 이동 명령의 변수는 지역 범위로 격리해 배포 페이지의 전역 선언과 충돌하지 않게 한다. 데모 할일 시작·마감은 조회 시점의 Clock 기준 상대 날짜로 생성한다.

iOS 배포 앱과 위젯의 App Group은 `group.com.icecream.kwklasplus.Q2C928H69W`다. `Config.xcconfig`의 `APP_GROUP_IDENTIFIER`가 단일 출처이며 entitlement와 앱·위젯 `Info.plist`의 `KLASAppGroupIdentifier`를 거쳐 공통 iOS 저장소, Swift 위젯 저장소가 같은 그룹을 사용한다. 다른 팀의 로컬 실기기 테스트만 `Config.local.xcconfig`에서 덮어쓴다. 이 그룹은 표시 캐시·세션 동시성 잠금·세대 표시만 공유한다. 기존 개발 그룹은 삭제하지 않고 새 배포 앱이 표시 캐시를 다시 생성한다. 공유 Keychain의 `academic-session` 계약은 유지한다. 앱·확장 모두 동일 그룹이 포함된 프로파일로 서명해야 하며 그룹 접근 실패를 프로세스 내부 저장소로 우회하지 않는다.

로그인 순서와 오류 결과는 공통 `KlasHttpAuthDriver`가 다루고, HTTP/RSA 실행은 플랫폼 adapter가 맡습니다. `SessionLeaseManager`는 서버 `/session/info`로 세션 만료와 연장을 판단해요. 명시적으로 만료됐을 때만 SESSION을 지우고, 일시적인 네트워크·서버 오류라면 보존한 뒤 재시도합니다. 저장소와 WebView cookie의 동기화 순서는 `SessionCoordinator`가 맡습니다.

암호화 비밀번호, SESSION, 도서관 키, 앱 잠금 hash/salt는 비밀로 다뤄주세요. Android 비밀은 Keystore 보호 저장소에, iOS 비밀은 Keychain에 둡니다. SESSION 원문은 일반 preferences에 새로 기록하지 않고 보안 저장소와 WebView cookie만 동기화합니다. iOS 17 캘린더 위젯 새로고침은 App Group 파일이 아니라 Keychain Access Group `$(AppIdentifierPrefix)com.icecream.kwklasplus.academic-session`에서 `SESSION_TOKEN`과 서버 암호화 KLAS 비밀번호만 메인 앱과 공유합니다. 각 타깃 `keychain-access-groups`의 첫 항목은 해당 타깃 App ID이고, 공유 키만 academic-session을 `kSecAttrAccessGroup`에 명시합니다. 공유 그룹을 쓸 수 없으면 SESSION·암호화 비밀번호는 기본 그룹에 넣지 않고 저장을 실패합니다. 앱 잠금 hash/salt와 도서관 비밀은 앱 App ID 그룹에 남기고, 확장은 WKWebView cookie를 만들지 않습니다. 확장 재인증 뒤에는 App Group의 cookie 동기화 필요 표시를 메인 앱이 `SessionCoordinator.restore()`로 소비합니다. 비밀 저장 파일은 백업·기기 이전에서 제외해요. 평문 비밀번호는 저장하거나 로그에 남기지 마세요. 앱 잠금(PIN·생체인식) 설정은 기기 설정이므로 로그아웃 후에도 유지합니다.

iOS 시뮬레이터에서 인증을 검증할 때는 앱의 Keychain Access Group 권한을 포함한 서명 빌드를 설치해야 합니다. 기존 로그인 데이터가 있는 시뮬레이터에 `CODE_SIGNING_ALLOWED=NO`로 빌드한 테스트 앱을 설치하면 권한이 빠져 저장 자격증명 조회와 재로그인 저장이 실패합니다. 빌드만 검증할 때는 설치하지 않고, 실행 테스트는 동일한 `AppIdentifierPrefix`로 서명된 앱을 사용합니다. 앱 삭제·Keychain 초기화로 이 문제를 우회하지 않습니다.

iOS 앱과 위젯 확장은 App Group의 `academic_session.lock`을 `flock`으로 함께 잠그고 `academic_session_generation`의 변경 세대·백그라운드 재인증 허용 상태를 읽습니다. 이 파일에는 인증 비밀을 넣지 않습니다. 세션 복원·저장·삭제와 실패 시 복원은 잠금 안에서 처리하고, 로그아웃은 세대를 먼저 증가시키고 백그라운드 재인증을 차단합니다. 위젯은 자격증명을 읽기 전에 세대를 캡처하며, 저장할 때 같은 세대인지 확인합니다. 새 대화형 로그인만 차단 상태를 해제합니다. App Group이나 잠금·세대 파일을 사용할 수 없으면 저장소 실패로 처리하며 프로세스 내부 잠금으로 대체하지 않습니다. 세션 연장 응답은 저장된 토큰이 요청 토큰과 같을 때에만 관찰 시각을 갱신합니다.

### 인증과 세션에서 지킬 동작

| 상황 | 동작 |
|---|---|
| 저장 정보가 없거나 수동 로그인을 요청함 | ID/PW를 받아 서버 암호화 API에 전달하고, 평문은 저장하지 않아요. |
| 저장된 자격증명으로 로그인 | 양 플랫폼이 공통 `KlasHttpAuthDriver`의 `LoginSecurity` → `LoginCaptcha` → `LoginConfirm` 순서를 사용해요. CAPTCHA·임시 비밀번호·추가 인증은 사용자 조치로 분리합니다. |
| 저장 SESSION으로 시작하거나 새 SESSION을 관찰함 | 서버 유효성을 확인하고 `SessionCoordinator`가 세션 저장소·WebView cookie·관찰 시각을 맞춥니다. Cookie 이름은 `SESSION`, 도메인은 `.kw.ac.kr`, 경로는 `/`이며 `Secure; HttpOnly`입니다. |
| 서버가 세션 만료를 명시함 | 세션과 cookie를 지운 뒤 재인증 경로로 돌아갑니다. 네트워크 오류·timeout·서버 오류만으로는 비밀을 지우지 않아요. |
| 로그아웃·계정 변경 | 세션·cookie·계정 자격증명을 정책대로 정리하되 기기 잠금 설정은 유지합니다. 로그아웃 전 시작한 위젯 재인증은 완료되어도 세션·cookie를 다시 만들지 못합니다. |

신규 수동 로그인은 학번 → 비밀번호 → 공통 HTTP KLAS 인증 → 개인정보 처리방침·이용약관 필수 동의 → 완료 안내(약 2초 후 자동 이동) → 홈 순서로 진행합니다. 인증 실패는 비밀번호 단계로 돌아가며, 인증 성공 후에도 필수 동의 저장 전에는 홈을 열지 않습니다. 기존 `setup` 상태의 재진입 위치는 필수 동의이며 선택 설정을 거치지 않습니다. Android 일반 설정 키 `login_funnel_status`는 `not_started`, `authenticating`, `setup`, `complete` 중 하나로 저장합니다. 앱 프로세스 시작 시 이 키가 없는 기존 설치는 `kwID` 계정 식별자가 있으면 한 번만 `complete`로, 없으면 `not_started`로 이전합니다. 이전 기록에 실패해 키가 여전히 없더라도 홈과 QR 위젯은 차단합니다. `complete`만 홈·위젯을 허용하고, `authenticating` 또는 `setup` 상태에서 앱이 재시작되면 남은 퍼널을 표시합니다. 실제 KLAS 인증·세션 관찰은 기존 `LoginUseCase`와 `SessionCoordinator`를 사용합니다. 자세한 결정과 이용약관 URL은 [ADR-009](adr/ADR-009-login-funnel.md)를 따릅니다.

출입증 전화번호는 기존 `library_phone` 값이 있으면 재사용합니다. Android는 새 번호를 직접 입력하며 전화번호 읽기 권한을 요청하지 않습니다. iOS는 회선 번호를 직접 읽는 공개 API가 없어 전화번호 자동 완성과 직접 입력을 사용합니다. 사용자가 출입증 저장을 선택할 때에만 기존 `library_phone` 키에 기록합니다.

출입증 저장 단계에서는 iOS Keychain 기록과 일반 설정 저장이 성공한 경우에만 다음 설정 단계로 이동합니다. 로그아웃 뒤에도 앱 잠금 비밀번호가 저장되어 있으면 Android·iOS 모두 잠금 안내를 생략하고 마감 알림 단계로 바로 이동하며, 뒤로가기에서도 잠금 안내를 건너뜁니다. 로그인 전 잠금 화면 우회와 저장된 잠금 설정은 구분하며 실제 잠금 해제 상태·PIN·생체인식·필수 약관 gate는 변경하지 않습니다. 저장 실패는 화면에 표시하고 입력값을 유지해 재시도할 수 있게 합니다. Android와 iOS 모두 저장된 퍼널 상태가 `setup`인 경우에만 출입증 저장·건너뛰기·약관 완료를 진행하며, 완료 전 상태가 어긋나면 오류를 표시하고 홈 진입을 막습니다.

전화번호 입력창은 숫자 이외의 문자를 즉시 제거합니다. 기존 저장값에 하이픈이 포함돼 있어도 공통 `LibraryHttpGateway`가 `tel_no` 요청 값을 숫자로 정규화하므로 도서관 서버에는 하이픈을 전송하지 않습니다.

위협: 신규 설치에서 온보딩을 시작하지 않은 상태, 자격증명 저장과 인증 사이, 또는 인증과 동의 사이에 앱이 종료되면 준비 중 상태의 자격증명·세션만으로 홈에 진입해서는 안 됩니다. 양 플랫폼은 `login_funnel_status`를 인증 시작 전에 기록하고 완료 시에만 `complete`로 바꿉니다. iOS는 상태 기록과 재조회가 성공해야 다음 단계로 이동하며, 실패하면 홈 진입을 차단합니다. 상태가 없는 기존 iOS 설치는 유효한 세션을 확인한 뒤 `complete` 기록에 성공해야 홈으로 이동합니다. 이 상태에는 비밀을 저장하지 않으며, 비밀번호는 플랫폼 보안 저장소에만 남깁니다. Android는 `complete` 이외 상태에서 학사 위젯 데이터를 표시·갱신하지 않고, 도서관 QR 위젯과 `HomeActivity` 진입을 퍼널로 돌려보냅니다. Android `LoginFunnelStatusTest`·`LoginFunnelMigrationTest`·`AcademicWidgetsTest`와 iOS 인증 컨트롤러 테스트에서 재시작·위젯 경로를 검증합니다.

정확한 상태 전이는 [`AuthStateMachine`](../shared/src/commonMain/kotlin/com/icecream/kwklasplus/core/auth/AuthStateMachine.kt), HTTP 순서는 [`KlasHttpAuthDriver`](../shared/src/commonMain/kotlin/com/icecream/kwklasplus/core/auth/KlasHttpAuthDriver.kt), 저장소·cookie 동기화는 [`SessionCoordinator`](../shared/src/commonMain/kotlin/com/icecream/kwklasplus/core/session/SessionCoordinator.kt)가 기준입니다.

### 보존할 저장 키

키 이름은 기존 설치 데이터와 연결돼 있어요. 새 모델을 도입해도 이름·의미를 임의로 바꾸지 마세요.

| 용도 | 기존 키 |
|---|---|
| 계정·자격증명 | `kwID`, `kwPWD` |
| 세션 | `kwSESSION`(기존 설치 이전 전용), `kwSESSION_timestamp` |
| 일반 설정 | `appTheme`, `yearHakgi`, `yearHakgiList` |
| 도서관 | `library_stdNumber`, `library_phone`, `library_password`, `library_secure_prefs/secret_*`, `library_secure_prefs/authKey_*` |
| 앱 잠금 | `a_l_e`, `b_m_e`, `p_w_h`, `p_w_s` |
| 신규 로그인 퍼널 | `login_funnel_status`(일반 설정) |

`kwPWD`·SESSION 토큰·도서관 비밀번호/키·잠금 hash/salt는 비밀로, `kwSESSION_timestamp`와 일반 설정은 분리해 저장합니다. 기존 Android 버전의 일반 sharedPreference에 저장된 `kwSESSION` 값은 공통 세션 API가 업그레이드 때 한 번 읽어 보안 저장소에 기록하고 재조회로 검증한 뒤 삭제합니다. 이때 `kwSESSION_timestamp`는 보안 세션에서도 쓰므로 유지합니다. 이전·검증에 실패하면 원문을 남겨 다음 시작에서 재시도하고, 보안 저장소 읽기에 실패하면 평문 fallback을 사용하지 않습니다. 새 세션은 일반 preferences에 미러링하지 않으며 `HomeActivity`의 네 읽기 경로도 공통 세션 API를 사용합니다. 로그아웃은 보안 세션과 잔존 `kwSESSION`을 모두 지웁니다. 롤백 시 구버전 앱이 새로 발급된 세션을 일반 preferences에서 읽을 수 없으므로 재로그인이 필요할 수 있습니다. 기존 키 이름은 [`LegacyPreferenceKeys`](../shared/src/commonMain/kotlin/com/icecream/kwklasplus/core/legacy/LegacyContracts.kt)에 있습니다.

## 오류·운영 로그

Android는 기존 `kw-klas-plus-android`, iOS 앱은 `kw-klas-plus-ios` Sentry 프로젝트를 사용한다. 플랫폼별 `SentryTelemetry`가 SDK 초기화를 한 번 소유하며 위젯 확장에는 SDK를 연결하지 않는다. Errors와 Logs만 사용하고 iOS 네트워크 자동 추적·실패 요청 수집·자동 breadcrumb·화면 캡처·view hierarchy를 끈다. Android의 기존 오류 SDK는 유지하되 자동 초기화를 끄고 Application에서 필터와 함께 초기화한다.

로그는 고정 `TelemetryEvent`와 허용된 KLAS 진단 이벤트만 받는다. 전송 직전 사용자·scope·임의 속성을 제거하고 이벤트 이름·플랫폼·릴리스·환경과 허용된 진단 필드만 다시 구성한다. Web API 진단의 endpoint는 등록된 고정 식별자 또는 `UNKNOWN`이며, 요청 허용 여부를 결정하지 않는다. 알림 갱신 실패 로그에는 계정·과목·알림 본문·예외 문자열을 포함하지 않는다. 오류 이벤트는 사용자·요청·message·extra·tags·breadcrumb과 임의 context를 제거하고 예외 값은 가리되 예외 타입·stack trace·앱/기기/OS/runtime 진단은 유지한다. 알려진 KLAS 실패는 허용된 필드로 오류 요약과 태그를 다시 구성한다. SESSION·암호화 비밀번호·도서관 키·PIN·브리지 payload가 Sentry로 전송되지 않아야 하며 양 플랫폼 필터 회귀 테스트로 검증한다. iOS 검증용 오류 인자는 Debug에만 있고 XCTest host에서는 SDK를 시작하지 않는다. 수집 경계·예제·롤백은 [ADR-014](adr/ADR-014-native-sentry-observability.md)를 따른다.

## WebView·Native 브리지

웹은 `KlasNativeBridge.*`를 호출하고 Bridge v1 `KlasNativeBridgeNative.postMessage`로 앱과 통신합니다. 구 Android 앱용 `window.Android` fallback은 [웹 adapter](https://github.com/IceCream0910/kw-klas-plus-webview)에만 있어요. 각 앱의 WebView holder는 생성·이동·폐기를 맡고, 공통 router는 HTTPS origin, main frame, 허용 메서드, 인자·크기·URL을 검증합니다. Bridge는 검증된 도메인(KLAS+ webview 페이지, 학교 공식 페이지)에서만 작동하도록 되어있습니다. JS 값은 JSON으로 직렬화하고 비밀은 로그에 남기지 마세요.

웹과 앱은 따로 배포됩니다. 브리지 이름·인자·callback이나 저장 키를 바꾸려면 양쪽 계약 테스트, 구버전 호환 경로, 롤백을 함께 준비해 주세요. 아래 현행 계약은 코드·계약 테스트와 함께 갱신합니다. [마이그레이션 패리티 기록](kmp-migration/feature_parity_matrix.md)은 당시 기능 상태를 확인할 때만 참고하세요.

### iOS WebView 상단 배치

iOS 빌드 9 이상은 자사 WebView의 지원 화면에서 웹 헤더 왼쪽에 네이티브 뒤로가기 버튼을 겹쳐 표시합니다. 읽기 화면의 문서 제목과 목록의 제목·필터는 웹이 소유하고, iOS는 safe area·버튼·뒤로가기 제스처를 관리합니다. 현재 문서의 레이아웃 지원을 확인할 수 없으면 기존 툴바를 사용합니다. 별도 배포, Android 호환, 로컬 테스트와 롤백은 [ADR-017](adr/ADR-017-ios-web-floating-back.md)을 따릅니다.

### Bridge v1 요청과 검증

웹 요청은 `{"version":1,"id":"...","method":"openPage","arguments":["..."]}` 형태입니다. 응답은 같은 `version`·`id`와 `ok`, `result` 또는 `error.code`를 돌려줘요. `id`는 비어 있으면 안 되고 최대 128자, payload는 UTF-8 기준 최대 64 KiB입니다. 인자 목록·타입은 surface별 카탈로그와 일치해야 합니다. iOS adapter와 공통 JSON router는 파싱 전에 origin·main frame·실제 UTF-8 크기를 검사합니다. 크기 측정은 문자 수로 먼저 제한하고 제한 안의 문자열만 인코딩합니다. 파싱 전 거부 응답은 `id: null`이며 기존 오류 코드를 사용합니다. 허용된 요청의 메서드·인자·콜백 계약은 유지합니다. JSON 중첩은 트리 생성 전에 제한합니다.

일반 surface는 `https://klas.kw.ac.kr` 또는 `https://klasplus.yuntae.in`의 정확한 origin과 main frame만 허용합니다. Video surface는 추가로 HTTPS `*.kw.ac.kr`을 허용하지만 루트 `kw.ac.kr`, 사용자 정보·포트가 붙은 URL은 허용하지 않아요. 알 수 없는 메서드와 잘못된 인자·origin은 거부합니다. [`BridgeValidator`](../shared/src/commonMain/kotlin/com/icecream/kwklasplus/core/bridge/BridgeValidator.kt)와 [`BridgeJsonCodec`](../shared/src/commonMain/kotlin/com/icecream/kwklasplus/core/bridge/BridgeJsonCodec.kt)이 검증 기준입니다.

로컬 테스트에서 `KlasUrls.KLAS_PLUS_BASE`를 HTTP IP 주소로 임시 지정한 경우에는 그 정확한 scheme·host·port만 홈 URL 및 Bridge v1 origin으로 추가 허용합니다. Android는 Debug·Release 모두 cleartext 트래픽을 차단합니다. iOS는 기존 Debug Info.plist에서만 웹 콘텐츠의 평문 HTTP 로드를 허용하며 Release에서는 차단합니다. 운영 도메인은 테스트 주소를 지정해도 계속 허용합니다. 테스트 설정을 배포용 URL로 사용하지 마세요.

### Native KLAS API 전송

Android 빌드 34·iOS 빌드 2부터 WebView `nativeApp.js`의 `klasApi` 분기로 기존 KLAS 요청을 Native에 전달한다. 하위 빌드는 서버 API를 유지하며 양 경로 모두 KLAS core의 호스트 제한을 사용한다. Native `KlasApiCore`는 보안 저장소의 SESSION으로 HTTPS `klas.kw.ac.kr`에만 요청하며 redirect를 자동 추적하지 않는다. 기존 인증·저장 키·학교 WebView·플레이어 경로는 유지한다.

모든 surface의 `requestKlasApi(operationId, endpoint, payloadJson)`, `readKlasApiChunk(responseId, index)`, `cancelKlasApi(operationId)`는 정확한 KLAS+ origin·top-level frame에만 허용한다. 응답은 4 MiB 제한과 분할 전달, 문서·계정·학기 변경 시 폐기를 적용한다. 지원 웹에는 토큰 callback의 첫 인자를 null로 전달하고 `klasSessionToken`을 제거하며 구 웹은 기존 계약을 유지한다. 쓰기 timeout은 결과 불명으로 분리하고 자동 재전송·proxy fallback을 하지 않는다. 위협·오류·집계 계약·구 버전 호환과 롤백은 [ADR-015](adr/ADR-015-native-klas-api.md)를 따른다.

### Web → Native 메서드

현재 카탈로그는 7개 surface, 92개 명령입니다. 아래 이름은 공개 계약이므로 오타처럼 보이는 `evaluteKLASScript`도 바꾸지 마세요. 정확한 인자 개수·타입은 [`LegacyBridgeCatalog`](../shared/src/commonMain/kotlin/com/icecream/kwklasplus/core/bridge/LegacyBridgeCatalog.kt), typed 대응은 [`BridgeMethodId`](../shared/src/commonMain/kotlin/com/icecream/kwklasplus/core/bridge/BridgeMethodId.kt)가 기준입니다.

| Surface | 메서드 |
|---|---|
| Home | `changeTab`, `evaluate`, `openPage`, `openExternalPage`, `completePageLoad`, `openLibraryQR`, `openLibraryQRSettingsModal`, `openLectureActivity`, `qrCheckIn`, `openDateTimePicker`, `syncCalendar`, `openWebViewBottomSheet`, `closeWebViewBottomSheet`, `openOptionsMenu`, `openYearHakgiBottomSheet`, `reload`, `performHapticFeedback`, `requestIdCardQRValue`, `getNotificationCapabilities`, `openDeadlineNotificationSettings`, `getDeadlineNotificationState`, `setDeadlineNotificationsEnabled` |
| Lecture | `completePageLoad`, `openPage`, `getBoardPath`, `openBoardList`, `openBoardView`, `openExternalLink`, `evaluteKLASScript`, `openOnlineLecture`, `openLecturePlan`, `openQRScan`, `openWebViewBottomSheet`, `closeWebViewBottomSheet` |
| Board | `openPage`, `openExternalLink`, `completePageLoad` |
| Lecture plan | `completePageLoad`, `openPage`, `openExternalPage` |
| Link | `openPage`, `openLecturePlanPage`, `openWebViewBottomSheet`, `closeWebViewBottomSheet`, `completePageLoad` |
| Video | `completePageLoad`, `openExternalLink`, `openInKLAS`, `requestOnlineLecture`, `receivePlayerStates`, `receiveInitSpeed`, `receiveVideoData`, `receiveVideoURL`, `performHapticFeedback` |
| Settings | `completePageLoad`, `changeAppTheme`, `openYearHakgiSelectModal`, `openLibraryQRSettingsModal`, `openExternalLink`, `performHapticFeedback`, `setAppLockEnabled`, `setAppLockPassword`, `setBiometricEnabled`, `getAppLockSettings`, `getNotificationCapabilities`, `openDeadlineNotificationSettings`, `getDeadlineNotificationState`, `setDeadlineNotificationsEnabled` |

### Native → Web callback

아래 이름과 인자 수는 현재 [`LegacyWebCallback`](../shared/src/commonMain/kotlin/com/icecream/kwklasplus/core/web/WebScript.kt)이 지원하는 JS 주입 계약입니다. 각 화면이 실제 호출하는 부분집합은 플랫폼 앱 코드에서 확인해 주세요. `receivedData`는 화면에 따라 2·3·4개 인자를 받고, `onAppLockSettingChanged`는 boolean 또는 설정 JSON 형태를 사용합니다. 토큰·학생증 QR 같은 비밀은 로그에 남기지 마세요.

| 용도 | callback |
|---|---|
| 로그인·세션 | `appLogin.setInitial(3)`, `window.receiveToken(1)` |
| 화면 데이터 | `window.receivedData(2~4)`, `window.receiveTimetableData(1)`, `window.receiveDeadlineData(1)`, `window.receiveIdCardQRValue(2)` |
| 학기·설정 | `window.updateYearHakgiBtnText(1)`, `window.setDateTime(2)`, `window.receiveTheme(1)`, `window.receiveYearHakgi(1)`, `window.receiveVersion(1)`, `window.onAppLockSettingChanged(1)`, `window.onBiometricSettingChanged(1)` |
| 화면 제어 | `window.closeWebViewBottomSheet(0)`, `window.pageReload(0)` |

홈 화면의 네이티브 하단 탭(`feed`, `timetable`, `calendar`, `menu`)은 `window.klasNativeNavigate(tab)`을 호출합니다. 웹은 이를 받아 기존 탭 경로로 `router.push`하고, 이동 후 기존 `changeTab(tab)`으로 네이티브 선택 상태를 동기화하며 `completePageLoad`로 화면 데이터를 다시 요청합니다. 웹에 함수가 없는 구버전에서는 검증된 KLAS+ 탭 URL로 이동합니다. Android는 `location.assign`, iOS는 기존 `WebViewHolder.load` 경로를 사용합니다. 웹의 기존 bottom navigation은 새 앱 배포가 확인된 후 제거하고, 구 앱에는 유지해야 합니다. 네이티브 탭은 홈 WebView에만 표시합니다.

iPadOS 26 이상 iOS 홈 WebView에는 헤더 배치용 CSS 변수를 `<html>` 인라인 스타일로 주입하고, 창 크기가 바뀌거나 문서를 새로 읽을 때 다시 넣습니다. `--klas-window-controls-inset-left`는 창 제어 버튼과 창 모서리를 피해 헤더를 시작할 수 있는 왼쪽 위치(px)입니다. 전체 화면에서는 창 제어 버튼이 헤더 줄과 겹치지 않고, 창 모드에서 전체 화면으로 바꾼 직후에는 시스템이 창 모드 값을 그대로 주므로 창 모드에서만 넣고 그 밖에는 0px을 넣습니다. 웹은 `max()`로 기존 여백과 비교해 적용합니다. `--klas-top-bar-top`·`--klas-top-bar-height`는 iPad 상단 탭 바나 창 제어 버튼이 놓이는 줄의 WebView 기준 위치와 높이이며, 웹 헤더 줄을 이 줄에 맞춰 창 제어 버튼·탭 바·헤더 버튼을 한 줄에 둡니다. 탭 바가 아래에 있는 전체 화면이거나 이 줄이 상태 바와 겹치면 두 변수를 지우고 기존 헤더 배치를 씁니다. 변수가 없으면 웹은 기존 배치를 쓰므로 구버전 앱·Android·브라우저와 배포 순서에 묶이지 않습니다. 값은 JS 인자로 전달하고 스크립트 문자열에 이어 붙이지 않습니다.

숫자는 인자 수입니다. `appLogin.setInitial`은 현재 제품의 기본 HTTP 인증이 아니라 보존된 iOS WebView 인증 경로에서 사용하며, `window.pageReload`는 공통 스크립트에 정의돼 있지만 현재 제품 화면의 호출은 확인되지 않았습니다. JS 문자열은 [`LegacyWebScripts`](../shared/src/commonMain/kotlin/com/icecream/kwklasplus/core/web/WebScript.kt)로 이스케이프해요. `window.receiveSubjList`처럼 과거 패리티 표에만 있는 항목은 현행 callback 목록으로 취급하지 않습니다.

## 플랫폼 기능과 ADR

QR 출석, 앱 잠금, PIP, 위젯, 파일·외부 URL은 공통 요청/결과와 OS 실행을 분리합니다.

Android QR 출석은 Google Code Scanner를 먼저 호출합니다. 스캐너 초기화·실행 실패, 모듈 미설치, 사용할 수 없거나 오래된 Google Play 서비스, Google 스캐너 카메라 권한 오류가 발생하면 앱 카메라 권한을 확인하고 CameraX 미리보기로 전환합니다. 기존 Google 스캐너 취소는 출석 화면을 닫습니다. 앱에 카메라 권한이 없으면 폴백에서만 요청하며, 거부하면 출석 요청을 보내지 않습니다. ZXing은 기기에서 QR만 읽으며, 카메라 프레임은 저장·전송하지 않고 폴백 화면의 캡처를 차단합니다. 스캔 결과는 기존 출석 요청에만 사용하고 로그에 남기지 않습니다.

DEADLINE 알림은 [ADR-011](adr/ADR-011-deadline-notifications.md)을 따릅니다. 캘린더 일정 알림은 제거하며 기존 CRUD·위젯은 유지합니다. ReminderEngine은 최신 전체 조회·60초 신선도, KST 항목별 하루 한 번 claim, 새 항목 추가 안내, 계정 generation/설정 revision/최신 request 검사를 소유합니다. 홈 피드는 새 DeadlineRepository 응답만 전달하며 같은 응답의 알림 projection으로 과목·종류·건수·남은 시간을 구성합니다. 실패 시 과거 feed로 fallback하지 않습니다.

Android·iOS는 KST 00:00~08:00에 발송하지 않는다. 공통 엔진과 OS 게시 adapter에서 검사하고 제한 시간 중 미게시 claim은 소비하지 않는다. 08:00 이후 다음 OS 갱신에서 최신 데이터를 다시 조회하며 고정 시각 예약은 없다.

홈 조회 및 재활성화/권한 허용 완료에서는 알림을 게시하지 않으며 홈 조회는 당일 claim을 소비하지 않습니다. 백그라운드 JobService/BGAppRefreshTask가 WebView 없이 Native source를 조회하고 앱이 표시되지 않을 때만 게시합니다. 홈과 background 요청 번호를 분리하고 더 최신의 검증된 홈 성공보다 오래된 background 결과를 폐기한다. Native source는 최대 4과목 병렬 조회를 사용한다. 플랫폼 상태 port를 공통 엔진에 주입하고 권한 조회·claim 저장 뒤에도 재확인합니다. 저장 중 앱을 열면 미게시 claim을 해제합니다. OS adapter가 확정 미게시(`postDetailed=false`)를 반환하면 게시 전 claims를 먼저 저장해 복구하고 현재 foreground·권한·야간 여부에 따른 상태를 기록합니다. 권한 재조회 실패 시에도 복구된 claim을 유지하며 다음 최신 조회에서 재시도합니다. 결과 불명 예외·취소는 중복 방지를 위해 claim을 유지합니다. iOS BG 요청은 기존 pending 요청이 1시간 목표보다 늦으면 앞당기고 이미 더 이른 요청은 유지해 재진입마다 실행 가능 시점을 미루지 않습니다. Debug 진단 로그는 알림 상태/권한/등록 성공 여부만 포함하며 계정·항목·본문을 출력하지 않습니다. iOS Debug 전용 KlasDeadlineDebug는 LLDB의 Objective-C runtime 호출로 갱신 함수를 수동 실행합니다. Release/Web 브리지에는 노출하지 않으며 실제 background 상태·권한·계정·claim을 유지하고 짧은 실행 시간의 만료 시 작업을 취소합니다.

iOS 원장 읽기 실패는 STORAGE_FAILED로 전달하며 손상 JSON과 구분한다. 로그아웃은 pending BG 요청과 등록 callback을 취소한다. Android Job은 기존 interval·flex를 함께 검사해 1시간/15분 flex로 등록하고 BIND_JOB_SERVICE 권한을 유지한다.

Android NotificationManager/1시간 JobScheduler와 iOS UNUserNotificationCenter/BGAppRefreshTask를 사용합니다. 미래 예약·정확 알람 권한은 없으며 갱신 실행 주기를 보장하지 않습니다. 기본값은 꺼짐이고 웹 ON/OFF 토글은 Native 상태를 읽고 해제 저장 또는 활성화 시트를 요청합니다. Android Compose/iOS SwiftUI bottom sheet의 권한 허용하기 CTA에서만 OS 권한 요청·ON 저장을 처리하며 완료 안내를 표시한 뒤 별도 닫기 버튼으로 닫습니다. 거부/취소/저장 실패는 ON으로 확정하지 않습니다. getDeadlineNotificationState/setDeadlineNotificationsEnabled(Boolean)를 추가하고 기존 opener를 호환 별칭으로 유지합니다. 기존 58개 메서드·콜백·DTO는 유지하고 새 메서드는 KLAS+ origin·main frame으로 제한합니다. 자세한 계약은 [WebView 계약](adr/ADR-013-deadline-notifications-webview-contract.md)에 있습니다.

원장은 백업 제외 academic_reminders_v1 파일이며 설치별 HMAC으로 계정·항목·배치 키를 저장합니다. 세션·과목명·원본 학번은 원장/로그/Intent/userInfo에 저장하지 않습니다. 과목명은 최신 메모리와 요청한 OS 본문에만 사용합니다. 이전 미출시 calendar 필드는 읽을 때 무시하고 저장에서 제거합니다. 세션 복구는 기존 HTTP 인증·SessionCoordinator checkpoint를 이용하며 캘린더 조회를 하지 않습니다. 로그아웃/계정 전환/해제는 표시 알림과 작업을 정리합니다.

위협: 권한 없는 웹 호출은 origin/frame 검증으로 거부하고 웹의 ON 요청은 attempt/generation/revision으로 보호한 네이티브 권한 시트만 시작하며 OFF는 저장 후 반영합니다. 중복/재시작은 영속 claim으로 억제하며 늦은 응답은 generation/revision/request/학기 검사로 차단합니다. 권한 거절은 claim 미소비, 저장 실패는 미게시, ID/완료/시각 검증 불가는 미게시입니다. 공통 엔진·원본·브리지 테스트와 Native/Web 계약 테스트를 수행하며 실제 서버 fixture와 실기기 전달 검증은 별도 출시 조건입니다.

| 기능 | 플랫폼별 구현·차이 |
|---|---|
| 강의 재생·PIP | Android는 Activity PIP, iOS는 WKWebView HTML5 PIP를 사용합니다. iOS PIP 창의 ±10초 조작은 Android와 같지 않아요. [ADR-001](adr/ADR-001-ios-player-pip.md) |
| 도서관 QR 위젯 | Android·iOS 모두 정적 아이콘에서 앱의 QR 화면을 엽니다. iOS 위젯에는 개인정보를 공유하지 않아요. [ADR-002](adr/ADR-002-ios-library-qr-widget.md) |
| 학사 시간표·캘린더 위젯 | Android 구현은 [ADR-004](adr/ADR-004-android-academic-widgets.md)를 따릅니다. iOS WidgetKit 표시·딥링크는 [ADR-005](adr/ADR-005-ios-academic-widgets.md), iOS 17 캘린더 새로고침은 [ADR-006](adr/ADR-006-ios-widget-interactive-refresh.md)를 따릅니다. iOS 캘린더 새로고침은 SESSION 원문을 App Group에 두지 않고 Keychain Access Group의 SESSION·암호화 비밀번호만 확장과 공유합니다. |
| iOS Liquid Glass | iOS 26 이상에서만 시스템 컴포넌트와 플로팅 오버레이에 glass를 적용하고, iOS 16~18과 Android 화면은 유지합니다. [ADR-010](adr/ADR-010-ios-liquid-glass.md) |

iOS 학사 위젯은 `widgetRenderingMode`의 `.accented`에서 투명 콘텐츠 배경과 일정·수업·오늘 날짜의 윤곽선을 사용한다. iOS 17 이상 배경은 시스템이 관리하는 `containerBackground`에 두며 iOS 16은 기존 배경을 유지한다. 일반 모드의 배경은 기본 표면의 `systemBackground`를 사용하고 글자·과목 팔레트와 갱신·딥링크·저장 계약은 유지한다. 강조 그룹과 검증 범위는 [ADR-005의 Clear/Tinted 항목](adr/ADR-005-ios-academic-widgets.md#cleartinted-렌더링-대응-81)을 따른다.

Android 네이티브 화면은 compact(<600dp), medium(600~839dp), expanded(≥840dp)로 나눕니다. WebView 내부 레이아웃은 웹 앱이 맡아요. iOS에서는 safe area·키보드·Dynamic Type·회전 때문에 WKWebView holder를 새로 만들지 않도록 주의해 주세요.

## 홈 할 일 조회

Android·iOS 홈은 전체 학기 식별자를 유지하고 선택 학기의 과목 목록만 검증한다. 저장 학기가 없으면 홈 초기화에서 첫 학기를 선택한다. 백그라운드 알림은 요청한 학기가 없으면 미검증 결과로 끝낸다. 과목별 할 일 조회는 한 번에 최대 네 과목을 처리한다. 홈과 알림은 마감일 표기 보정 규칙을 공유한다. 해석할 수 없는 마감일이나 잘못된 항목 구조·진도는 해당 항목만 제외하며 홈 결과를 부분 성공으로 처리한다. 세션 만료는 부분 성공보다 우선한다. 백그라운드 조회에서 일부 항목만 검증되면 24시간 내 마감되는 검증 항목의 새 알림을 게시하고 해당 항목의 중복 방지 기록을 남길 수 있다. 기존 알림 취소와 마지막 완전 조회 시각 갱신에는 전체 결과가 필요하다. 홈 부분 성공은 새 알림을 게시하지 않는다.

홈의 데이터 전달·구 WebView 호환은 [ADR-013](adr/ADR-013-deadline-notifications-webview-contract.md), 인증·API·할 일 오류의 Sentry 로그 및 오류 이벤트 요약에 허용되는 진단 정보는 [ADR-014](adr/ADR-014-native-sentry-observability.md)를 따른다.

## 최초 온보딩

저장된 계정이 없는 신규 설치의 온보딩은 Android Compose와 iOS SwiftUI에서 로컬 데이터로 바로 그립니다. 두 플랫폼은 Android의 다섯 페이지 문구와 순서를 사용합니다. 이미지는 문구 바로 위에 하단 정렬하고, 각 페이지를 5초마다 자동으로 넘깁니다. 두 플랫폼은 할 일·메뉴·캘린더·AI 페이지에 라이트/다크 이미지를 사용하며 첫 페이지는 기존 더미 이미지를 유지합니다. 가로 스와이프로 페이지를 이동하고 모든 페이지의 우측 `로그인` 버튼은 기존 로그인 양식으로 이동합니다. 기존 웹 온보딩 파일과 WebView 브리지 계약은 변경하지 않습니다. 이 전환의 기준 Native 커밋은 `3c3590110910ff77be8a2e9ff0c739e53cbb674b`입니다. 되돌릴 때에는 이 변경을 되돌려 각 플랫폼의 이전 WebView 온보딩 경로를 복원할 수 있습니다. [ADR-008](adr/ADR-008-native-onboarding.md)을 따릅니다.

### 보안 위협과 회귀 검증

- 위젯 인증과 로그아웃이 겹쳐도 공유 SESSION이 다시 저장되지 않아야 합니다. `IosAcademicWidgetSessionContractTest`는 별도 파일 잠금 인스턴스와 두 코디네이터로 늦은 인증 결과·계정 변경·저장 중 로그아웃을 검증합니다.
- QR 잠금 예외는 QR만 허용합니다. iOS는 예외가 활성화되었거나 앱이 잠겨 있으면 홈을 불투명하게 가리고 접근성·터치를 차단합니다. 기존 홈 WebView 인스턴스와 QR 시트 크기는 유지합니다. `IosAppLockStoreTests`에서 보호 화면 렌더링을 검증합니다.
- 외부 프레임·큰 문자열·과도한 JSON 중첩은 파서 호출 전에 거부합니다. `JsonBridgeRouterTest`, `BridgeJsonCodecTest`, `IosBridgeMessageAdapterTests`에서 거부와 정상 요청을 함께 검증합니다.

이 변경을 롤백할 때에는 수정 커밋을 되돌립니다. 새 비밀 저장 키나 데이터 이전은 없으며, 세대·잠금 파일은 삭제하지 않아도 됩니다. 이전 앱은 이 파일을 사용하지 않아 위젯 동시 실행의 보호가 사라집니다.

선택 설정은 인증과 필수 동의 이후에 안내합니다. 첫 마감 데이터 조회 성공에는 알림, 전체 메뉴 첫 진입에는 출입증, 설정 화면 또는 두 번째 홈 실행에는 앱 잠금을 안내하며 이미 설정된 기능은 생략합니다. `setup_prompt_seen_*` 일반 설정은 설치별 표시 이력이며 실제 노출 시 기록합니다. 하단 안내는 배경 터치를 막지 않는 작은 오버레이이며 X로 닫을 수 있습니다. 앱 잠금과 알림의 상태 조회는 다른 단계를 자동 진행시키지 않습니다. 추천 알림 설정은 저장 성공 후 toast로 알리고 닫으며 일반 설정의 완료 시트는 유지합니다. 기존 `login_funnel_status`·브리지 메서드·권한 CTA 및 인증 저장 경계는 유지합니다.

Endpoint 확장: Native와 서버 core는 요청 허용을 위한 endpoint 목록을 유지하지 않는다. HTTPS klas.kw.ac.kr의 새 GET·JSON POST 경로와 query를 웹 배포만으로 추가한다. 사용자정보·비표준 포트·fragment·역슬래시·제어문자·dot segment·인코딩된 path와 redirect를 차단한다. 모든 POST는 경로에 관계없이 중복 억제와 네트워크/timeout 결과 불명 정책을 적용한다. query의 percent encoding은 허용한다.


세션·API 진단은 정상 만료와 확인된 로그인 리디렉션을 수집하지 않는다. 복원 실패는 저장소·쿠키 등 단계만 기록한다. 파싱 오류에는 스키마에서 확인한 필드명과 오류 종류를 포함할 수 있으나 값·원문·인증정보는 전송하지 않는다. 수집 경계와 회귀 검증은 [ADR-014](adr/ADR-014-native-sentry-observability.md)를 따른다.
