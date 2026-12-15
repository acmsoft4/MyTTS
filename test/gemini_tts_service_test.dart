import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mytts/core/audio/wav_utils.dart';
import 'package:mytts/core/text/sentence_splitter.dart';
import 'package:mytts/data/services/gemini_tts_service.dart';

void main() {
  group('GeminiTtsService (parity with gemini.test.js)', () {
    test('1) 3.8 model payload: speech_metadata.style, pause tags, voiceConfig.voice', () {
      final md = SentenceSplitter.markPauses('첫째 [쉼] 둘째 [긴 쉼] 셋째');
      final b1 = GeminiTtsService.buildGenerateBody(
        modelId: 'gemini-3.8-flash-tts',
        voice: 'Charon',
        text: md,
        style: 'news anchor',
      );
      final part1 = (b1['contents'] as List).first['parts'][0] as Map;
      expect(part1['text'], '첫째 <short pause> 둘째 <long pause> 셋째');
      expect(part1['speech_metadata'], {'style': 'news anchor'});
      expect(b1['generationConfig']['responseModalities'], ['AUDIO']);
      expect(
        b1['generationConfig']['speechConfig']['voiceConfig'],
        {'voice': 'Charon'},
      );

      final b2 = GeminiTtsService.buildGenerateBody(
        modelId: 'gemini-3.8-flash-tts',
        voice: 'voice_abc',
        text: '안녕',
        style: '',
      );
      final part2 = (b2['contents'] as List).first['parts'][0] as Map;
      expect(
        b2['generationConfig']['speechConfig']['voiceConfig'],
        {'voice': 'voice_abc'},
      );
      expect(part2.containsKey('speech_metadata'), false);
    });

    test('2) 2.5 preview model payload: prompt prefix, punctuation pause, prebuiltVoiceConfig', () {
      final md = SentenceSplitter.markPauses('첫째 [쉼] 둘째 [긴 쉼] 셋째');
      final b3 = GeminiTtsService.buildGenerateBody(
        modelId: 'gemini-2.5-flash-preview-tts',
        voice: 'Kore',
        text: md,
        style: 'calm',
      );
      final part = (b3['contents'] as List).first['parts'][0] as Map;
      expect(
        (part['text'] as String).startsWith(
          'Read the following Korean text aloud in this style: calm\nText: 첫째, 둘째… 셋째',
        ),
        true,
      );
      expect(
        b3['generationConfig']['speechConfig']['voiceConfig'],
        {
          'prebuiltVoiceConfig': {'voiceName': 'Kore'},
        },
      );
    });

    test('3) wraps raw PCM16 (audio/L16) with WAV header and passes through WAV', () async {
      final calls = <http.Request>[];
      final pcm = Uint8List(480);
      final wav = WavUtils.wavFromPcm16(Uint8List(4), sampleRate: 24000);
      var callIdx = 0;

      final client = MockClient((req) async {
        calls.add(req);
        callIdx++;
        if (callIdx == 1) {
          return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {
                        'inlineData': {
                          'mimeType': 'audio/L16;codec=pcm;rate=24000',
                          'data': base64Encode(pcm),
                        },
                      },
                    ],
                  },
                },
              ],
            }),
            200,
          );
        }
        if (callIdx == 2) {
          return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {
                        'inlineData': {
                          'mimeType': 'audio/wav',
                          'data': base64Encode(wav),
                        },
                      },
                    ],
                  },
                },
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'finishReason': 'OTHER',
                'content': {'parts': []},
              },
            ],
          }),
          200,
        );
      });

      final service = GeminiTtsService(client: client);
      final bytes1 = await service.synthesize(
        apiKey: 'KEY',
        modelId: 'gemini-3.8-flash-tts',
        voice: 'Kore',
        text: '안녕하세요',
        style: 'x',
      );
      expect(WavUtils.isRiffWav(bytes1), true);
      expect(ByteData.sublistView(bytes1).getUint32(24, Endian.little), 24000);
      expect(bytes1.length, 44 + 480);
      expect(
        calls.first.url.toString(),
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash-tts:generateContent',
      );
      expect(calls.first.headers['x-goog-api-key'], 'KEY');

      final bytes2 = await service.synthesize(
        apiKey: 'KEY',
        modelId: 'gemini-3.8-flash-tts',
        voice: 'Kore',
        text: 'a',
      );
      expect(bytes2.length, wav.length);

      await expectLater(
        service.synthesize(
          apiKey: 'KEY',
          modelId: 'gemini-3.8-flash-tts',
          voice: 'Kore',
          text: 'a',
        ),
        throwsA(
          isA<GeminiException>()
              .having((e) => e.kind, 'kind', GeminiErrorKind.empty)
              .having((e) => e.detail, 'detail', 'OTHER'),
        ),
      );
    });

    test('4) classifies API error responses accurately', () async {
      final responses = <Future<http.Response> Function()>[
        () async => http.Response(
              jsonEncode({
                'error': {
                  'code': 400,
                  'message': 'API key not valid.',
                  'details': [
                    {'reason': 'API_KEY_INVALID'},
                  ],
                },
              }),
              400,
            ),
        () async => http.Response(jsonEncode({'error': {'message': 'quota'}}), 429),
        () async => http.Response(jsonEncode({'error': {'message': 'not found'}}), 404),
        () async => http.Response(jsonEncode({'error': {'message': 'denied'}}), 403),
        () async => throw http.ClientException('offline'),
      ];
      var i = 0;
      final service = GeminiTtsService(
        client: MockClient((_) => responses[i++]()),
      );

      final expected = [
        GeminiErrorKind.auth,
        GeminiErrorKind.limit,
        GeminiErrorKind.model,
        GeminiErrorKind.denied,
        GeminiErrorKind.network,
      ];
      for (final kind in expected) {
        await expectLater(
          service.synthesize(
            apiKey: 'K',
            modelId: 'gemini-3.8-flash-tts',
            voice: 'Kore',
            text: 'a',
          ),
          throwsA(isA<GeminiException>().having((e) => e.kind, 'kind', kind)),
        );
      }
      for (final kind in GeminiErrorKind.values) {
        expect(GeminiException(kind).userMessage.length, greaterThan(10));
      }
    });

    test('5) voice replication create, list, and delete', () async {
      final calls = <http.Request>[];
      final client = MockClient((req) async {
        calls.add(req);
        if (req.method == 'POST' && req.url.path.endsWith('/voices')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'id': 'voice_123',
                'type': 'replicated',
                'display_name': '남 목소리',
              }),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (req.method == 'GET' && req.url.query == 'type=replicated') {
          return http.Response(
            jsonEncode({
              'voices': [
                {'id': 'voice_1', 'display_name': 'A'},
                {'name': 'voices/voice_2', 'displayName': 'B'},
              ],
            }),
            200,
          );
        }
        if (req.method == 'DELETE') {
          return http.Response('{}', 200);
        }
        return http.Response('', 404);
      });

      final service = GeminiTtsService(client: client);
      final created = await service.createVoice(
        apiKey: 'KEY',
        modelId: 'gemini-3.8-flash-tts',
        name: '남 목소리',
        sourceWavBytes: Uint8List.fromList([83, 82, 67]),
        consentWavBytes: Uint8List.fromList([67, 79, 78]),
      );
      expect(created.id, 'voice_123');
      expect(created.name, '남 목소리');

      final createBody = jsonDecode(calls.first.body) as Map<String, dynamic>;
      expect(createBody['store'], true);
      expect(createBody['voice']['model'], 'gemini-3.8-flash-tts');
      expect(createBody['voice']['type'], 'replicated');
      expect(createBody['voice']['replicated']['source_audio']['data'], 'U1JD');
      expect(createBody['voice']['replicated']['consent_audio']['data'], 'Q09O');

      final list = await service.listMyVoices('KEY');
      expect(list.length, 2);
      expect(list[0].id, 'voice_1');
      expect(list[1].id, 'voice_2');
      expect(list[1].name, 'B');

      await service.deleteVoice('KEY', 'voice_1');
      expect(calls.last.method, 'DELETE');
      expect(
        calls.last.url.toString(),
        'https://generativelanguage.googleapis.com/v1beta/voices/voice_1',
      );
    });

    test('6) rejects non-Gemini voice names before making HTTP requests', () async {
      var callCount = 0;
      final service = GeminiTtsService(
        client: MockClient((_) async {
          callCount++;
          return http.Response('{}', 200);
        }),
      );

      await expectLater(
        service.synthesize(
          apiKey: 'KEY',
          modelId: 'gemini-3.8-flash-tts',
          voice: 'ko-KR-SunHiNeural',
          text: '안녕',
        ),
        throwsA(
          isA<GeminiException>()
              .having((e) => e.kind, 'kind', GeminiErrorKind.voice),
        ),
      );
      expect(callCount, 0);
      expect(GeminiTtsService.validVoice('Kore'), true);
      expect(GeminiTtsService.validVoice('Charon'), true);
      expect(GeminiTtsService.validVoice('voice_abc'), true);
      expect(GeminiTtsService.validVoice('ko-KR-SunHiNeural'), false);
      expect(GeminiTtsService.validVoice(''), false);
    });
  });
}
