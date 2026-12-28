import 'package:flutter_test/flutter_test.dart';
import 'package:openobs_mobile/studio_logic.dart';

void main() {
  group('streamTarget', () {
    test('keeps a trimmed URL with a host', () {
      expect(
        streamTarget('  rtmp://live.twitch.tv/app/key  '),
        'rtmp://live.twitch.tv/app/key',
      );
    });

    test('rejects a URL without a host', () {
      expect(streamTarget('rtmp://'), '');
    });

    test('rejects text that is not a URL', () {
      expect(streamTarget('bukan url'), '');
    });
  });

  group('streamUrlError', () {
    test('accepts an empty URL (record only)', () {
      expect(streamUrlError(''), isNull);
    });

    test('accepts supported schemes case-insensitively', () {
      expect(streamUrlError('rtmp://host/app'), isNull);
      expect(streamUrlError('RTMPS://host/app'), isNull);
      expect(streamUrlError('srt://host:9000'), isNull);
    });

    test('rejects an unsupported scheme', () {
      expect(
        streamUrlError('http://host/app'),
        'Skema tidak didukung. Pakai RTMP, RTMPS, SRT, RTSP, atau UDP.',
      );
    });
  });

  group('recordingBaseName', () {
    final time = DateTime(2026, 12, 21, 15, 4, 6);

    test('expands OBS date tokens with zero padding', () {
      expect(
        recordingBaseName('openobs_%CCYY-%MM-%DD_%HH-%mm-%ss', time),
        'openobs_2026-12-21_15-04-06',
      );
    });

    test('drops a typed recording extension', () {
      expect(recordingBaseName('clip.mp4', time), 'clip');
      expect(recordingBaseName('clip.MP4', time), 'clip');
    });

    test('replaces forbidden path characters', () {
      expect(recordingBaseName(r'a/b:c*?"<>|', time), 'a_b_c______');
    });

    test('falls back to openobs when nothing is left', () {
      expect(recordingBaseName('', time), 'openobs');
      expect(recordingBaseName('...', time), 'openobs');
    });
  });

  group('trimRangeError', () {
    test('accepts a valid range inside the duration', () {
      expect(trimRangeError(5, 30, 60000), isNull);
      expect(trimRangeError(0, 60, 60000), isNull);
    });

    test('rejects reversed or empty ranges', () {
      expect(trimRangeError(30, 30, 60000), isNotNull);
      expect(trimRangeError(40, 10, 60000), isNotNull);
    });

    test('rejects ranges outside the recording', () {
      expect(trimRangeError(-1, 10, 60000), isNotNull);
      expect(trimRangeError(0, 61, 60000), isNotNull);
    });

    test('rejects cuts shorter than one second', () {
      expect(trimRangeError(10, 10.5, 60000), isNotNull);
    });

    test('rejects an unreadable duration', () {
      expect(trimRangeError(0, 10, 0), isNotNull);
    });
  });

  group('updateShaError', () {
    test('accepts matching digests regardless of case', () {
      expect(updateShaError('ABC123', 'abc123', release: true), isNull);
    });

    test('rejects a mismatched digest', () {
      expect(updateShaError('abc123', 'def456', release: true), isNotNull);
    });

    test('rejects a manifest without digest in release builds', () {
      expect(updateShaError(null, 'abc123', release: true), isNotNull);
      expect(updateShaError('   ', 'abc123', release: true), isNotNull);
    });

    test('allows a manifest without digest outside release builds', () {
      expect(updateShaError(null, 'abc123', release: false), isNull);
      expect(updateShaError('', null, release: false), isNull);
    });

    test('rejects an unreadable file even when the digest is present', () {
      expect(updateShaError('abc123', null, release: false), isNotNull);
      expect(updateShaError('abc123', '', release: true), isNotNull);
    });
  });
}
