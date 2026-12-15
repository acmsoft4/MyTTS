import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mytts/app.dart';
import 'package:mytts/core/storage/app_storage.dart';
import 'package:mytts/data/models/tts_models.dart';
import 'package:mytts/data/services/device_tts_service.dart';
import 'package:mytts/providers/app_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDeviceTtsService extends DeviceTtsService {
  @override
  Future<void> init({
    required VoidCallback onComplete,
    required void Function(String error) onError,
  }) async {}

  @override
  Future<List<VoiceOption>> loadKoreanVoices() async => const [
        VoiceOption(
          id: 'ko-KR-Yuna',
          name: 'Yuna',
          gender: VoiceGender.female,
          engine: TtsEngine.device,
        ),
        VoiceOption(
          id: 'ko-KR-Minsu',
          name: 'Minsu',
          gender: VoiceGender.male,
          engine: TtsEngine.device,
        ),
      ];

  @override
  Future<void> stop() async {}
}

void main() {
  testWidgets('MyTtsApp renders 4 tabs, preview, and Gemini voice console', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = AppStorage(prefs: prefs);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStorageProvider.overrideWithValue(storage),
          deviceTtsServiceProvider.overrideWithValue(_FakeDeviceTtsService()),
        ],
        child: const MyTtsApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Tab 1: Studio Screen
    expect(find.text('문장 읽어 주기'), findsOneWidget);
    expect(find.text('대기'), findsOneWidget);
    expect(find.text('읽기'), findsWidgets);

    // Toggle "읽는 대로 보기" preview
    await tester.tap(find.text('읽는 대로 보기'));
    await tester.pumpAndSettle();
    expect(find.text('실제로 읽는 문장 (숫자·기호 정규화 결과)'), findsOneWidget);

    // Tab 2: Voice & Style Console -> switch to Gemini and see Kore voice
    await tester.tap(find.text('음성·말투'));
    await tester.pumpAndSettle();
    expect(find.text('음성 엔진'), findsOneWidget);
    await tester.tap(find.text('Gemini (말투·복제)'));
    await tester.pumpAndSettle();
    expect(find.text('Gemini 모델 & 말투'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Kore'),
      200,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('Kore'), findsOneWidget);

    // Tab 3: Voice Clone Studio
    await tester.tap(find.text('내 목소리'));
    await tester.pumpAndSettle();
    expect(find.text('1. 평소 말투로 10~30초 읽기'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('2. 아래 동의 문장을 그대로 읽기'),
      250,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('2. 아래 동의 문장을 그대로 읽기'), findsOneWidget);

    // Tab 4: Dictionary & Settings
    await tester.tap(find.text('사전·설정'));
    await tester.pumpAndSettle();
    expect(find.text('Gemini API 키'), findsOneWidget);
    expect(find.text('한국어 읽기 정규화 & 사전'), findsOneWidget);
  });
}
