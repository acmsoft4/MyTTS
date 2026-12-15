import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mytts/core/audio/wav_utils.dart';
import 'package:mytts/core/text/ko_normalize.dart';
import 'package:mytts/core/text/sentence_splitter.dart';

void main() {
  group('KoNormalize (parity with normalize.test.js)', () {
    test('sino & native numbers', () {
      expect(KoNormalize.sino('0'), '영');
      expect(KoNormalize.sino('10000'), '만');
      expect(KoNormalize.sino('15000'), '만 오천');
      expect(KoNormalize.sino('12345678'), '천이백삼십사만 오천육백칠십팔');
      expect(KoNormalize.sino('100000000'), '일억');
      expect(KoNormalize.sino('2026'), '이천이십육');
      expect(KoNormalize.native(1), '한');
      expect(KoNormalize.native(20), '스무');
      expect(KoNormalize.native(21), '스물한');
      expect(KoNormalize.native(120), '백스무');
    });

    test('full sentence normalization cases', () {
      final cases = <List<String>>[
        ['충전 요금은 15,000원입니다.', '충전 요금은 만 오천 원입니다.'],
        ['사과 3개와 배 2개', '사과 세 개와 배 두 개'],
        ['오후 3시 30분에 만나요', '오후 세 시 삼십분에 만나요'],
        ['14:30에 시작', '오후 두 시 삼십 분에 시작'],
        ['09:05 출발', '아홉 시 오 분 출발'],
        ['2026.12.15(화) 기준', '이천이십육 년 십이 월 십오 일 화요일 기준'],
        ['2026-06-10', '이천이십육 년 유 월 십 일'],
        ['6월과 10월', '유월과 시월'],
        ['문의 010-1234-5678', '문의 공일공, 일이삼사, 오육칠팔'],
        ['고객센터 1588-1234', '고객센터 일오팔팔, 일이삼사'],
        ['배터리 85% 충전', '배터리 팔십오 퍼센트 충전'],
        ['3.5kW 완속', '삼 점 오 킬로와트 완속'],
        ['총 42.7kWh 충전', '총 사십이 점 칠 킬로와트시 충전'],
        ['기온 -5℃', '기온 마이너스 오 도'],
        ['3~5개', '세 개에서 다섯 개'],
        ['10~20%', '십 퍼센트에서 이십 퍼센트'],
        ['3개월 동안', '삼개월 동안'],
        ['5달러', '오 달러'],
        ['\$3.5', '삼 점 오 달러'],
        ['1번째 손님', '첫 번째 손님'],
        ['2번씩 눌러 주세요', '두 번씩 눌러 주세요'],
        ['3번 충전기', '삼번 충전기'],
        ['20대 고객과 차량 2대', '이십 대 고객과 차량 두 대'],
        ['1시간 20분', '한 시간 이십분'],
        ['20살', '스무 살'],
        ['QR 코드를 찍어 주세요', '큐알 코드를 찍어 주세요'],
        ['EV 충전', '이브이 충전'],
      ];

      for (final c in cases) {
        expect(KoNormalize.normalize(c[0]), c[1], reason: 'Input: ${c[0]}');
      }

      expect(
        KoNormalize.normalize('QR 결제', dict: 'QR=큐 알'),
        '큐 알 결제',
      );
      expect(
        KoNormalize.normalize('EV 충전', spellCaps: false),
        'EV 충전',
      );
    });
  });

  group('SentenceSplitter & Pause tags', () {
    test('pause marker round-trip and engine formatting', () {
      final marked = SentenceSplitter.markPauses('첫째 [쉼] 둘째 [긴 쉼] 셋째');
      expect(
        SentenceSplitter.toGeminiNewPauseTags(marked),
        '첫째 <short pause> 둘째 <long pause> 셋째',
      );
      expect(
        SentenceSplitter.toGeminiLegacyPauseTags(marked),
        '첫째, 둘째… 셋째',
      );
      expect(SentenceSplitter.stripPauses(marked), '첫째 둘째 셋째');
      expect(SentenceSplitter.unmarkPauses(marked), '첫째 [쉼] 둘째 [긴 쉼] 셋째');
    });

    test('splits sentences and groups Gemini chunks within 300 chars per paragraph', () {
      final parts = SentenceSplitter.split('첫 문장입니다. 두 번째 문장입니다.\n새 문단입니다.');
      expect(parts.length, 3);
      expect(parts[0].hasParagraphBreak, false);
      expect(parts[1].hasParagraphBreak, true);
      expect(parts[2].hasParagraphBreak, false);
      expect(SentenceSplitter.geminiChunkEnd(parts, 0), 2);
      expect(SentenceSplitter.geminiChunkEnd(parts, 2), 3);
    });
  });

  group('WavUtils', () {
    test('wraps PCM16 into valid 24kHz mono WAV and parses back', () {
      final pcm = Uint8List(480); // 10ms at 24kHz 16-bit mono
      final wav = WavUtils.wavFromPcm16(pcm, sampleRate: 24000, channels: 1);
      expect(WavUtils.isRiffWav(wav), true);
      expect(wav.length, 44 + 480);

      final info = WavUtils.parseWav(wav);
      expect(info, isNotNull);
      expect(info!.sampleRate, 24000);
      expect(info.channels, 1);
      expect(info.bitsPerSample, 16);
      expect(info.durationSeconds, closeTo(0.01, 0.0001));
    });

    test('encodes Float32 samples into 16-bit WAV matching JS test', () {
      final wav = WavUtils.encodeWavFromFloat32(
        Float32List.fromList([0.0, 1.0, -1.0, 0.5]),
        sampleRate: 24000,
      );
      final view = ByteData.sublistView(wav);
      expect(view.getInt16(44 + 2, Endian.little), 32767);
      expect(view.getInt16(44 + 4, Endian.little), -32768);
    });

    test('concatenates WAV chunks with optional silence gap', () {
      final c1 = WavUtils.wavFromPcm16(Uint8List(4800), sampleRate: 24000); // 0.1s
      final c2 = WavUtils.wavFromPcm16(Uint8List(4800), sampleRate: 24000); // 0.1s
      final combined = WavUtils.concatWavChunks([c1, c2], gapSeconds: 0.5);
      final info = WavUtils.parseWav(combined)!;
      expect(info.durationSeconds, closeTo(0.7, 0.001));
    });
  });
}
