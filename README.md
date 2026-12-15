# MyTTS — 한국어 문장 읽어 주기 (Android · iOS · Web)

`csnam-nature/TextToSpeech`의 `feature/gemini-tts` 기능을 바탕으로 Android, iOS, 그리고 Web에서 동일하게 동작하도록 구현한 Flutter TTS 앱입니다.

## 주요 기능

- **2종 음성 엔진**: **기기 내장 음성(무료)** + **Google Gemini TTS**
- **Gemini TTS 전체 기능**
  - 모델 선택: `gemini-3.8-flash-tts`, `gemini-3.8-flash-lite-tts`, `gemini-2.5-flash-preview-tts`
  - 말투 지시(Style): 아나운서(뉴스), PT 발표, 차분한 안내 방송, 밝고 친근하게, 지정하지 않음, 직접 입력
  - 기본 목소리 30종(여성 14 · 남성 16) 및 타 엔진 목소리 혼입 방지 검증
  - 문단 내 300자 단위 청크 묶음 합성 + 다음 묶음 백그라운드 프리페치
  - raw PCM16(`audio/L16`) 응답 자동 WAV 헤더 조립
- **내 목소리 만들기 (Gemini 3.8 음성 복제)**
  - 10~30초 평소 말투 녹음(실시간 유효 길이 게이지) + 한국어 동의 문장 녹음
  - 24kHz 모노 16-bit WAV 직접 녹음(Android · iOS · Web 지원), 파일 불러오기, 미리듣기
  - Google 서버 내 목소리 생성 · 목록 동기화 · 영구 삭제
- **한국어 읽기 정규화 & 읽기 사전**
  - 숫자(한자어·고유어·소수), 날짜·요일, 24시간 시각, 전화번호, 금액, 범위(`3~5개`), 단위(`kWh`, `℃`, `%`), 영문 대문자 약어(`QR → 큐알`), 사용자 사전(`단어=읽는 법`)
  - 문장 내 `[쉼]`, `[긴 쉼]` 원터치 태그 삽입 및 **읽는 대로 보기** 미리보기
- **모바일·웹 편의 기능**
  - 방송 부스(Broadcast Booth) + ON AIR 램프 라이트/다크 테마
  - 큐시트 모드(현재 읽는 문장·묶음 강조, 임의 문장 탭 점프)
  - **WAV 저장·공유**: Gemini 전체 스크립트 청크를 하나의 24kHz WAV로 병합해 모바일 공유 시트 또는 웹 파일 다운로드로 내보내기
  - **스크립트 저장함**: 자주 쓰는 대본 저장 · 불러오기 · 삭제
  - **보안 키 저장**: Android Keystore / iOS Keychain / WebCrypto 암호화 저장

## 플랫폼별 지원 현황

| 기능 | Android | iOS | Web |
|---|---|---|---|
| 기기 내장 음성 (`flutter_tts`) | 지원 | 지원 | 지원 (Web Speech API) |
| Gemini TTS 재생 & 프리페치 | 지원 (임시 파일 LRU 캐시) | 지원 (임시 파일 LRU 캐시) | 지원 (Blob URL LRU 캐시) |
| 내 목소리 24kHz WAV 녹음 | 지원 (마이크 권한) | 지원 (마이크 권한) | 지원 (HTTPS/localhost) |
| 외부 오디오 파일 가져오기 | WAV (16-bit PCM) | WAV (16-bit PCM) | WAV·MP3·M4A (Web Audio 변환) |
| WAV 전체 병합 공유/저장 | 네이티브 공유 시트 | 네이티브 공유 시트 | 브라우저 다운로드 / Web Share |
| 스크립트 저장함 & 읽기 사전 | 지원 | 지원 | 지원 (`localStorage`) |

## 실행 및 빌드

```bash
# 의존성 설치
flutter pub get

# 정적 분석 및 테스트
flutter analyze
flutter test

# 웹 실행 / 빌드
flutter run -d chrome
flutter build web

# Android APK 빌드
flutter build apk --debug

# iOS 빌드 (macOS + Xcode 환경)
flutter build ios --no-codesign
```

## CI/CD 및 자동 배포 (GitHub Actions)

- **CI ([`.github/workflows/ci.yml`](.github/workflows/ci.yml))**: `main` 푸시 및 PR마다 자동 실행됩니다.
  - `flutter analyze` & `flutter test`
  - Android Release APK 자동 빌드 → Actions 실행 페이지의 **`mytts-android-apk`** 아티팩트에서 다운로드 가능
  - Flutter Web 번들 빌드 검증 (`mytts-web-bundle`)
  - `main` 푸시 / 수동 실행 시 `macos-latest`에서 iOS 무서명 빌드(`flutter build ios --release --no-codesign`) 검증
- **웹 자동 배포 ([`.github/workflows/deploy-web.yml`](.github/workflows/deploy-web.yml))**: `main` 병합 시 GitHub Pages로 자동 배포됩니다.
  - 배포 주소: `https://acmsoft4.github.io/MyTTS/` (HTTPS 환경이므로 브라우저 마이크 녹음 · 내 목소리 만들기까지 동작)
  - 최초 1회 자동 활성화가 권한상 보류되면 저장소 **Settings → Pages → Build and deployment → Source**를 **GitHub Actions**로 설정한 뒤 워크플로우를 다시 실행하세요.

## API 키 보안 안내

Gemini API 키는 코드나 저장소에 포함하지 않으며, 앱의 **[사전·설정]** 탭에서 사용자가 직접 입력합니다.
