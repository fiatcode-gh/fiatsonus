import 'dart:io';
import 'dart:typed_data';

import 'package:fiatsonus_engine/fiatsonus_engine.dart' show Master;
import 'package:fiatsonus_engine/offline.dart';
import 'package:fiatsonus_engine/src/soundscapes/city/city_recipe.dart';
import 'package:fiatsonus_engine/src/soundscapes/city/city_soundscape.dart';
import 'package:test/test.dart';

const List<String> _waterfallFiles = [
  '01-defaults.wav',
  '02-height-0.wav',
  '03-height-1.wav',
  '04-spray-0.wav',
  '05-spray-1.wav',
  '06-width-0.wav',
  '07-width-1.wav',
  '08-distance-0.wav',
  '09-distance-1.wav',
  '10-sweep-height.wav',
  '11-sweep-spray.wav',
  '12-sweep-width.wav',
  '13-sweep-distance.wav',
  '14-defaults-long.wav',
];

const List<String> _oceanFiles = [
  '01-defaults.wav',
  '02-size-0.wav',
  '03-size-1.wav',
  '04-rhythm-0.wav',
  '05-rhythm-1.wav',
  '06-distance-0.wav',
  '07-distance-1.wav',
  '08-beach-0.wav',
  '09-beach-1.wav',
  '10-wind-0.wav',
  '11-wind-1.wav',
  '12-sweep-size.wav',
  '13-sweep-rhythm.wav',
  '14-sweep-distance.wav',
  '15-sweep-beach.wav',
  '16-sweep-wind.wav',
  '17-defaults-long.wav',
];

const List<String> _streamFiles = [
  '01-defaults.wav',
  '02-flow-0.wav',
  '03-flow-1.wav',
  '04-size-0.wav',
  '05-size-1.wav',
  '06-rockiness-0.wav',
  '07-rockiness-1.wav',
  '08-distance-0.wav',
  '09-distance-1.wav',
  '10-flow-0p1.wav',
  '11-sweep-flow.wav',
  '12-sweep-size.wav',
  '13-sweep-rockiness.wav',
  '14-sweep-distance.wav',
  '15-defaults-long.wav',
];

const List<String> _forestFiles = [
  '01-defaults.wav',
  '02-insects-0.wav',
  '03-insects-1.wav',
  '04-warmth-0.wav',
  '05-warmth-1.wav',
  '06-wind-0.wav',
  '07-wind-1.wav',
  '08-sweep-insects.wav',
  '09-sweep-warmth.wav',
  '10-sweep-wind.wav',
  '11-defaults-long.wav',
];

const List<String> _cityFiles = [
  '01-defaults.wav',
  '02-traffic-0.wav',
  '03-traffic-1.wav',
  '04-distance-0.wav',
  '05-distance-1.wav',
  '06-time-0.wav',
  '07-time-1.wav',
  '08-sweep-traffic.wav',
  '09-sweep-distance.wav',
  '10-sweep-time.wav',
  '11-defaults-long.wav',
];

const RenderSummary _summary = RenderSummary(
  frames: 1,
  peak: 11500,
  lufs: -19.93,
  faultBlocks: 0,
  endedSilent: true,
  elapsed: Duration(seconds: 1),
  sampleRate: 48000,
);

/// The Acceptance list of the doc's [scape] section, each line without its
/// `- [ ] ` or `- [x] ` prefix.
List<String> _docAcceptance(String scape) {
  final doc = File('../../docs/procedural-ambient-sound-engine-design.md')
      .readAsStringSync();
  final start = doc.indexOf('## Soundscape: $scape');
  final next = doc.indexOf('\n## ', start + 1);
  final section = doc.substring(start, next < 0 ? doc.length : next);
  final acceptance = section.substring(section.indexOf('**Acceptance**'));
  final prefix = RegExp(r'^- \[[ x]\] ');
  return [
    for (final line in acceptance.split('\n'))
      if (prefix.hasMatch(line)) line.replaceFirst(prefix, '').trim(),
  ];
}

void main() {
  group('listeningSet', () {
    test('waterfall gives 14 items in order with their jobs', () {
      final items = listeningSet('waterfall');
      expect([for (final i in items) i.fileName], _waterfallFiles);
      expect(
        [for (final i in items) i.job.seconds],
        [
          60,
          for (var i = 0; i < 8; i++) 30,
          for (var i = 0; i < 4; i++) 68,
          600,
        ],
      );
      for (final i in items) {
        expect(i.job.scapeId, 'waterfall');
        expect(i.job.sampleRate, 48000);
        expect(i.job.seed, 1);
      }
      ListeningItem named(String f) =>
          items.singleWhere((i) => i.fileName == f);
      expect(named('02-height-0.wav').job.params, {'height': 0.0});
      expect(named('02-height-0.wav').job.sweepParam, isNull);
      expect(named('09-distance-1.wav').job.params, {'distance': 1.0});
      expect(named('10-sweep-height.wav').job.sweepParam, 'height');
      expect(named('10-sweep-height.wav').job.params, isEmpty);
      for (final f in ['01-defaults.wav', '14-defaults-long.wav']) {
        expect(named(f).job.params, isEmpty);
        expect(named(f).job.sweepParam, isNull);
      }
    });

    test('longSeconds 0 leaves the long file out', () {
      final items = listeningSet('waterfall', longSeconds: 0);
      expect(items, hasLength(13));
      expect(items.last.fileName, '13-sweep-distance.wav');
    });

    test('bad arguments throw ArgumentError', () {
      expect(
        () => listeningSet('waterfall', longSeconds: 3),
        throwsArgumentError,
      );
      expect(
        () => listeningSet('waterfall', longSeconds: double.nan),
        throwsArgumentError,
      );
      expect(() => listeningSet('nope'), throwsArgumentError);
    });

    test('rate and seed reach every job', () {
      for (final i in listeningSet('waterfall', sampleRate: 44100, seed: 9)) {
        expect(i.job.sampleRate, 44100);
        expect(i.job.seed, 9);
      }
    });
  });

  group('listeningReadme', () {
    final items = listeningSet('waterfall');
    final readme = listeningReadme('waterfall', items, [
      for (final _ in items) _summary,
    ]);
    final lines = readme.split('\n');

    test('header, file lines and listening notes', () {
      expect(lines[0], 'fiatsonus listening set: waterfall');
      expect(lines[1], startsWith('Seed 1, 48000 Hz, 16-bit stereo.'));
      expect(
        lines.singleWhere((l) => l.startsWith('Files')),
        contains('height 0.5, spray 0.4, width 0.7, distance 0.4'),
      );
      for (final i in items) {
        final matching = lines.where(
          (l) =>
              l.contains(i.fileName) &&
              l.contains('-19.9 LUFS') &&
              l.contains('-9.1 dBFS'),
        );
        expect(matching, hasLength(1), reason: i.fileName);
      }
      expect(
        lines.singleWhere((l) => l.contains('600 s')),
        contains('14-defaults-long.wav'),
      );
      for (final note in [
        '  - With headphones, then on a phone speaker.',
        '  - At low volume: bad textures stand out more there.',
        '  - Play the long file without watching the screen. '
            'Note anything that repeats or sticks out.',
        '  [ ] No click or jump in any sweep file.',
        '  [ ] No audible repeat in the long file.',
      ]) {
        expect(lines, contains(note));
      }
    });

    test('file lines align', () {
      final fileLines = [
        for (final l in lines)
          if (RegExp(r'^  \d\d-').hasMatch(l)) l,
      ];
      expect(fileLines, hasLength(14));
      for (final col in ['LUFS', 'peak']) {
        expect(
          {for (final l in fileLines) l.indexOf(col)},
          hasLength(1),
          reason: col,
        );
      }
    });

    test('sign-off questions are the doc Acceptance list word for word', () {
      final questions = _docAcceptance('waterfall');
      expect(questions, hasLength(6));
      for (final q in questions) {
        expect(readme, contains(q));
      }
      final start = lines.indexWhere((l) => l.startsWith('Sign-off:'));
      final end = lines.indexWhere((l) => l.startsWith('Also note'));
      expect(start, greaterThan(0));
      expect(
        lines.sublist(start + 1, end).where((l) => l.startsWith('  [ ] ')),
        hasLength(questions.length),
      );
    });

    test('every file name it mentions is an item', () {
      final names = {for (final i in items) i.fileName};
      final mentioned = RegExp(r'\d\d-[a-z0-9-]+\.wav')
          .allMatches(readme)
          .map((m) => m.group(0)!);
      expect(mentioned, isNotEmpty);
      for (final n in mentioned) {
        expect(names, contains(n));
      }
    });

    test('mismatched or empty lists throw ArgumentError', () {
      expect(
        () => listeningReadme('waterfall', items, [
          for (var i = 0; i < 13; i++) _summary,
        ]),
        throwsArgumentError,
      );
      expect(() => listeningReadme('waterfall', [], []), throwsArgumentError);
    });
  });

  group('ocean', () {
    final items = listeningSet('ocean');
    final readme = listeningReadme('ocean', items, [
      for (final _ in items) _summary,
    ]);
    final lines = readme.split('\n');

    test('gives 17 items in order', () {
      expect([for (final i in items) i.fileName], _oceanFiles);
      expect(items.last.job.seconds, 600);
    });

    test('sign-off questions are the doc Acceptance list word for word', () {
      final start = lines.indexWhere((l) => l.startsWith('Sign-off:'));
      final end = lines.indexWhere((l) => l.startsWith('Also note'));
      final signOff = lines
          .sublist(start + 1, end)
          .where((l) => l.startsWith('  [ ] '))
          .toList();
      final questions = _docAcceptance('ocean');
      expect(questions, hasLength(7));
      expect(signOff, hasLength(questions.length));
      for (var i = 0; i < signOff.length; i++) {
        expect(signOff[i], startsWith('  [ ] ${questions[i]}  '));
      }
    });

    test('every file name it mentions is an item', () {
      final names = {for (final i in items) i.fileName};
      final mentioned = RegExp(r'\d\d-[a-z0-9-]+\.wav')
          .allMatches(readme.substring(readme.indexOf('Sign-off:')))
          .map((m) => m.group(0)!);
      expect(mentioned, isNotEmpty);
      for (final n in mentioned) {
        expect(names, contains(n));
      }
    });
  });

  group('stream', () {
    final items = listeningSet('stream');
    final readme = listeningReadme('stream', items, [
      for (final _ in items) _summary,
    ]);
    final lines = readme.split('\n');

    test('gives 15 items in order, flow 0.1 after the param files', () {
      expect([for (final i in items) i.fileName], _streamFiles);
      final extra = items.singleWhere((i) => i.fileName == '10-flow-0p1.wav');
      expect(extra.job.params, {'flow': 0.1});
      expect(extra.job.seconds, 30);
      expect(extra.job.sweepParam, isNull);
      expect(items.last.job.seconds, 600);
    });

    test('longSeconds 0 keeps the extra and leaves the long file out', () {
      final short = listeningSet('stream', longSeconds: 0);
      expect([for (final i in short) i.fileName], _streamFiles.sublist(0, 14));
    });

    test('sign-off questions are the doc Acceptance list word for word', () {
      final start = lines.indexWhere((l) => l.startsWith('Sign-off:'));
      final end = lines.indexWhere((l) => l.startsWith('Also note'));
      final signOff = lines
          .sublist(start + 1, end)
          .where((l) => l.startsWith('  [ ] '))
          .toList();
      final questions = _docAcceptance('stream');
      expect(questions, hasLength(7));
      expect(signOff, hasLength(questions.length));
      for (var i = 0; i < signOff.length; i++) {
        expect(signOff[i], startsWith('  [ ] ${questions[i]}  '));
      }
    });

    test('every file name it mentions is an item', () {
      final names = {for (final i in items) i.fileName};
      final mentioned = RegExp(r'\d\d-[a-z0-9-]+\.wav')
          .allMatches(readme.substring(readme.indexOf('Sign-off:')))
          .map((m) => m.group(0)!);
      expect(mentioned, isNotEmpty);
      for (final n in mentioned) {
        expect(names, contains(n));
      }
    });
  });

  group('forest', () {
    final items = listeningSet('forest');
    final readme = listeningReadme('forest', items, [
      for (final _ in items) _summary,
    ]);
    final lines = readme.split('\n');

    test('gives 11 items in order', () {
      expect([for (final i in items) i.fileName], _forestFiles);
      expect(items.last.job.seconds, 600);
    });

    test('sign-off questions are the doc Acceptance list word for word', () {
      final start = lines.indexWhere((l) => l.startsWith('Sign-off:'));
      final end = lines.indexWhere((l) => l.startsWith('Also note'));
      final signOff = lines
          .sublist(start + 1, end)
          .where((l) => l.startsWith('  [ ] '))
          .toList();
      final questions = _docAcceptance('night insects / forest');
      expect(questions, hasLength(3));
      expect(signOff, hasLength(questions.length));
      for (var i = 0; i < signOff.length; i++) {
        expect(signOff[i], startsWith('  [ ] ${questions[i]}  '));
      }
    });

    test('every file name it mentions is an item', () {
      final names = {for (final i in items) i.fileName};
      final mentioned = RegExp(r'\d\d-[a-z0-9-]+\.wav')
          .allMatches(readme.substring(readme.indexOf('Sign-off:')))
          .map((m) => m.group(0)!);
      expect(mentioned, isNotEmpty);
      for (final n in mentioned) {
        expect(names, contains(n));
      }
    });
  });

  group('city', () {
    final items = listeningSet('city');
    final readme = listeningReadme('city', items, [
      for (final _ in items) _summary,
    ]);
    final lines = readme.split('\n');

    test('gives 11 items in order', () {
      expect([for (final i in items) i.fileName], _cityFiles);
      expect(items.last.job.seconds, 600);
    });

    test('sign-off questions are the doc Acceptance list word for word', () {
      final start = lines.indexWhere((l) => l.startsWith('Sign-off:'));
      final end = lines.indexWhere((l) => l.startsWith('Also note'));
      final signOff = lines
          .sublist(start + 1, end)
          .where((l) => l.startsWith('  [ ] '))
          .toList();
      final questions = _docAcceptance('distant city / traffic');
      expect(questions, hasLength(3));
      expect(signOff, hasLength(questions.length));
      for (var i = 0; i < signOff.length; i++) {
        expect(signOff[i], startsWith('  [ ] ${questions[i]}  '));
      }
    });

    test('every file name it mentions is an item', () {
      final names = {for (final i in items) i.fileName};
      final mentioned = RegExp(r'\d\d-[a-z0-9-]+\.wav')
          .allMatches(readme.substring(readme.indexOf('Sign-off:')))
          .map((m) => m.group(0)!);
      expect(mentioned, isNotEmpty);
      for (final n in mentioned) {
        expect(names, contains(n));
      }
    });

    test('every file cited for the single-car line starts a car that can '
        'finish', () {
      final line = lines.singleWhere(
        (l) => l.startsWith('  [ ] A single car pass-by'),
      );
      final cited = RegExp(r'\d\d-[a-z0-9-]+\.wav')
          .allMatches(line)
          .map((m) => m.group(0)!)
          .toList();
      expect(cited, isNotEmpty);
      final buffer = Int16List(2048);
      for (final name in cited) {
        final job = items.singleWhere((i) => i.fileName == name).job;
        expect(job.sweepParam, isNull, reason: name);
        final city = CitySoundscape();
        final master = Master(sampleRate: job.sampleRate, seed: job.seed)
          ..add(city);
        job.params.forEach(
          (key, value) => master.setParam(city.id, key, value),
        );
        master.start(city.id);
        final frames =
            ((job.seconds -
                        3 -
                        CityRecipe.passMaxSeconds[CityVehicleType.car.index]) *
                    job.sampleRate)
                .toInt();
        for (var done = 0; done < frames; done += 1024) {
          master.render(buffer, 1024);
        }
        expect(
          city.vehiclesStartedOf(CityVehicleType.car),
          greaterThan(0),
          reason: name,
        );
      }
    });
  });
}
