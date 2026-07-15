import 'package:flutter_test/flutter_test.dart';
import 'package:chatbill/data/services/stt_service.dart';

void main() {
  group('SttTranscriptAssembler', () {
    test(
      'replaces interim text with the final correction for one sentence',
      () {
        final assembler = SttTranscriptAssembler();

        expect(
          assembler.addResult(sentenceId: 1, text: '明天下午三点开会', isFinal: false),
          '明天下午三点开会',
        );
        expect(
          assembler.addResult(
            sentenceId: 1,
            text: '明天的会议安排在下午三点。',
            isFinal: true,
          ),
          '明天的会议安排在下午三点。',
        );
      },
    );

    test('repeated final packets for one sentence are idempotent', () {
      final assembler = SttTranscriptAssembler();

      assembler.addResult(sentenceId: 1, text: '记得买牛奶。', isFinal: true);
      expect(
        assembler.addResult(sentenceId: 1, text: '记得买牛奶。', isFinal: true),
        '记得买牛奶。',
      );
    });

    test('keeps separate final sentences in sentence ID order', () {
      final assembler = SttTranscriptAssembler();

      assembler.addResult(sentenceId: 1, text: '先去开会。', isFinal: true);
      expect(
        assembler.addResult(sentenceId: 2, text: '然后提醒我买咖啡。', isFinal: true),
        '先去开会。然后提醒我买咖啡。',
      );
    });

    test('keeps separate sentences even when their openings are similar', () {
      final assembler = SttTranscriptAssembler();

      assembler.addResult(
        sentenceId: 1,
        text: '今天下午开会。',
        isFinal: true,
      );
      expect(
        assembler.addResult(
          sentenceId: 2,
          text: '今天下午吃饭。',
          isFinal: true,
        ),
        '今天下午开会。今天下午吃饭。',
      );
    });

    test('does not let a late interim packet overwrite a final sentence', () {
      final assembler = SttTranscriptAssembler();

      assembler.addResult(sentenceId: 1, text: '下午五点跑步。', isFinal: true);
      expect(
        assembler.addResult(sentenceId: 1, text: '下午五点', isFinal: false),
        '下午五点跑步。',
      );
    });

    test('supports packets without sentence IDs as a safe fallback', () {
      final assembler = SttTranscriptAssembler();

      assembler.addResult(sentenceId: null, text: 'first', isFinal: false);
      assembler.addResult(
        sentenceId: null,
        text: 'first sentence',
        isFinal: true,
      );
      expect(
        assembler.addResult(
          sentenceId: null,
          text: 'second sentence',
          isFinal: true,
        ),
        'first sentence second sentence',
      );
    });

    test('preserves intentional repeated words inside a server result', () {
      final assembler = SttTranscriptAssembler();

      expect(
        assembler.addResult(sentenceId: 1, text: '测试测试这个功能。', isFinal: true),
        '测试测试这个功能。',
      );
    });
  });
}
