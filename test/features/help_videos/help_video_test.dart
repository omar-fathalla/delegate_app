import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/help_videos/domain/help_target.dart';
import 'package:delegate_app/features/help_videos/domain/help_video.dart';
import 'package:delegate_app/features/help_videos/presentation/widgets/help_video_html.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_test/flutter_test.dart';

const _file =
    'https://firebasestorage.googleapis.com/v0/b/b/o/help_videos%2Fa.mp4?alt=media&token=t';

Map<String, dynamic> _entry(
  String id, [
  Map<String, dynamic> over = const {},
]) => {
  'id': id,
  'title': 'فيديو $id',
  'topic': 'المهام',
  'audience': 'delegate',
  'status': 'published',
  'videoUrl': _file,
  ...over,
};

List<HelpVideo> _list(List<Object?> entries) =>
    HelpVideo.listFrom({'videos': entries});

void main() {
  group('listFrom', () {
    test('drafts and malformed entries are skipped, order is kept', () {
      final list = _list([
        _entry('b', {'order': 2}),
        _entry('draft', {'status': 'draft'}),
        _entry('a', {'order': 1}),
        _entry('a', {'order': 0}), // a repeated id
        _entry('nobody', {'audience': 'hr'}),
        _entry('no-source', {'videoUrl': null}),
        _entry('foreign', {'videoUrl': 'https://example.com/a.mp4'}),
        _entry('', {}),
        'x',
        null,
      ]);
      expect(list.map((v) => v.id), ['a', 'b']);
    });

    test('no document, no list: empty', () {
      expect(HelpVideo.listFrom(null), isEmpty);
      expect(HelpVideo.listFrom({'videos': 'x'}), isEmpty);
    });

    test('odd values fall back instead of breaking the page', () {
      final v = _list([
        _entry('a', {
          'ratio': 90,
          'durationSec': 'long',
          'steps': ['  ', 'خطوة', 4],
          'targetScreen': ' ',
        }),
      ]).single;
      expect(v.aspectRatio, 9 / 16);
      expect(v.duration, isNull);
      expect(v.steps, ['خطوة']);
      expect(v.targetScreen, isNull);
    });
  });

  test('youtubeIdFrom takes an id or a YouTube link, nothing else', () {
    const id = 'dQw4w9WgXcQ';
    for (final ok in [
      id,
      'https://www.youtube.com/watch?v=$id&t=3',
      'https://youtu.be/$id?si=x',
      'https://youtube.com/shorts/$id',
      'https://m.youtube.com/watch?v=$id',
      'https://www.youtube-nocookie.com/embed/$id',
    ]) {
      expect(youtubeIdFrom(ok), id, reason: ok);
    }
    for (final bad in [
      '',
      'short',
      '$id"><script>',
      'https://evil.com/watch?v=$id',
      'https://youtube.com.evil.com/watch?v=$id',
      'http://youtu.be/$id',
      'https://www.youtube.com/watch?v=<script>',
      'https://www.youtube.com/@channel',
    ]) {
      expect(youtubeIdFrom(bad), isNull, reason: bad);
    }
  });

  group('isNew', () {
    final published = DateTime(2026, 12, 1);
    HelpVideo at([DateTime? until]) => _list([
      _entry('a', {
        'publishedAt': Timestamp.fromDate(published),
        if (until != null) 'newUntil': Timestamp.fromDate(until),
      }),
    ]).single;

    test('14 days from publishing, unless newUntil says otherwise', () {
      expect(at().isNew(DateTime(2026, 12, 14), {}), isTrue);
      expect(at().isNew(DateTime(2026, 12, 15), {}), isFalse);
      expect(at(DateTime(2026, 12, 3)).isNew(DateTime(2026, 12, 4), {}), false);
    });
    test('not after it was watched, not without dates', () {
      expect(at().isNew(DateTime(2026, 12, 2), {'a'}), isFalse);
      expect(_list([_entry('a')]).single.isNew(published, {}), isFalse);
    });
  });

  group('helpTargetFor', () {
    HelpVideo video(String? target, [String audience = 'delegate']) => _list([
      _entry('a', {'targetScreen': target, 'audience': audience}),
    ]).single;

    test('known screens of the viewer\'s own role', () {
      expect(helpTargetFor(video('attendance'), HelpAudience.delegate)?.tab, 1);
      expect(
        helpTargetFor(
          video('attendance', 'supervisor'),
          HelpAudience.supervisor,
        )?.tab,
        2,
      );
      expect(
        helpTargetFor(video('tasks'), HelpAudience.delegate)?.menu,
        'tasks',
      );
      expect(
        helpTargetFor(video('salary'), HelpAudience.delegate)?.menu,
        'salary',
      );
      expect(
        helpTargetFor(
          video('payroll', 'supervisor'),
          HelpAudience.supervisor,
        )?.menu,
        'monthly_payroll',
      );
    });
    test('«مرتبي» is a delegate screen only (TAS-1115)', () {
      expect(
        helpTargetFor(video('salary', 'supervisor'), HelpAudience.supervisor),
        isNull,
      );
    });
    test('hidden: unknown, missing, or a video of the other role', () {
      expect(helpTargetFor(video('new'), HelpAudience.delegate), isNull);
      expect(helpTargetFor(video(null), HelpAudience.delegate), isNull);
      expect(helpTargetFor(video('tasks'), HelpAudience.supervisor), isNull);
      expect(helpTargetFor(video('tasks'), null), isNull);
    });
  });

  test('only delegates and company supervisors have the page', () {
    for (final role in UserRole.values) {
      expect(HelpAudience.of(role), switch (role) {
        UserRole.delegate => HelpAudience.delegate,
        UserRole.admin => HelpAudience.supervisor,
        _ => null,
      });
    }
  });

  group('player page', () {
    test('YouTube gets the app identity as origin', () {
      final v = _list([
        _entry('a', {'videoUrl': null, 'youtubeId': 'dQw4w9WgXcQ'}),
      ]).single;
      final origin = helpPlayerOrigin('com.tashil.delegate.dev');
      expect(origin, 'https://com.tashil.delegate.dev');
      final html = helpPlayerHtml(v, origin);
      expect(html, contains('https://www.youtube.com/embed/dQw4w9WgXcQ?'));
      expect(html, contains('origin=https%3A%2F%2Fcom.tashil.delegate.dev'));
      expect(html, contains('strict-origin-when-cross-origin'));
      expect(html, isNot(contains('<video')));
    });
    test('a stored file plays inline, with its link escaped', () {
      final html = helpPlayerHtml(_list([_entry('a')]).single, 'https://x');
      expect(html, contains('<video src="https://firebasestorage'));
      expect(html, contains('alt=media&amp;token=t'));
      expect(html, contains('playsinline'));
    });
  });
}
