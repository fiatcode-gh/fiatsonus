import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/primitives/event_scheduler.dart';
import 'package:fiatsonus_engine/src/primitives/rng.dart';
import 'package:test/test.dart';

const _rates = [44100, 48000];

/// One frame at [rate], with room for the floor of the frame offset.
double _frame(int rate) => 1.0001 / rate;

/// Renders whole blocks of [frames] and reports each event's absolute frame.
/// Between two [next] calls the owner may change the scheduler, exactly as
/// a soundscape does between two `nextStart` calls of one block.
final class _Driver {
  final EventScheduler scheduler;
  final int frames;
  int _block = 0;

  _Driver(this.scheduler, {this.frames = kBlockFrames});

  int next() {
    for (var guard = 0; guard < 100000000; guard++) {
      final at = scheduler.nextStart(frames);
      if (at != -1) {
        expect(at, inInclusiveRange(0, frames - 1));
        return _block * frames + at;
      }
      _block++;
    }
    fail('no event');
  }

  /// Renders whole blocks covering about [seconds] at [rate] without any
  /// event; returns the seconds rendered.
  double wait(int rate, double seconds) {
    final blocks = (seconds * rate / frames).round();
    for (var b = 0; b < blocks; b++) {
      expect(scheduler.nextStart(frames), -1);
      _block++;
    }
    return _block * frames / rate;
  }
}

/// Absolute frames of the first [count] events, rendering whole blocks.
List<int> _events(EventScheduler scheduler, int count) {
  final driver = _Driver(scheduler);
  return [for (var i = 0; i < count; i++) driver.next()];
}

EventScheduler _fixed(double seconds, int rate) =>
    EventScheduler(Rng(1), minSeconds: seconds, maxSeconds: seconds)
      ..prepare(rate);

/// Seconds of the first event of a fresh [scheduler].
double _firstSeconds(EventScheduler scheduler, int rate) =>
    _Driver(scheduler).next() / rate;

void main() {
  for (final rate in _rates) {
    group('at $rate Hz', () {
      test('gaps lie in [min, max] x scale with the mean in the middle', () {
        const min = 0.4, max = 0.6, scale = 1.5;
        final scheduler = EventScheduler(
          Rng(7),
          minSeconds: min,
          maxSeconds: max,
        )..prepare(rate);
        scheduler.scale = scale;
        final starts = _events(scheduler, 201);
        var sum = 0.0;
        for (var i = 1; i < starts.length; i++) {
          final gap = (starts[i] - starts[i - 1]) / rate;
          expect(
            gap,
            inInclusiveRange(
              min * scale - _frame(rate),
              max * scale + _frame(rate),
            ),
          );
          sum += gap;
        }
        const middle = (min + max) / 2 * scale;
        expect(sum / (starts.length - 1), closeTo(middle, 0.03 * middle));
      });

      test('a scale change mid-wait rescales the remainder', () {
        final driver = _Driver(_fixed(10, rate));
        final elapsed = driver.wait(rate, 4);
        driver.scheduler.scale = 2;
        expect(
          driver.next() / rate,
          closeTo(elapsed + (10 - elapsed) * 2, _frame(rate)),
        );
      });

      test('setGap after an event shapes only the next gap', () {
        final driver = _Driver(_fixed(5, rate));
        expect(driver.next() / rate, closeTo(5, _frame(rate)));
        driver.scheduler.setGap(2, 2);
        expect(driver.next() / rate, closeTo(7, _frame(rate)));
        expect(driver.next() / rate, closeTo(9, 2 * _frame(rate)));
      });

      test('setGap during a wait leaves the drawn gap alone', () {
        final driver = _Driver(_fixed(5, rate));
        driver.wait(rate, 1);
        driver.scheduler.setGap(2, 2);
        expect(driver.next() / rate, closeTo(5, _frame(rate)));
        expect(driver.next() / rate, closeTo(7, _frame(rate)));
      });

      test('setGap(0, 0) acts as 0.05 s', () {
        final scheduler = _fixed(5, rate)..setGap(0, 0);
        expect(_firstSeconds(scheduler, rate), closeTo(0.05, _frame(rate)));
      });

      test('gaps clamp to at most 600 s', () {
        final scheduler = _fixed(5, rate)..setGap(1e9, 1e9);
        expect(_firstSeconds(scheduler, rate), closeTo(600, _frame(rate)));
      });

      test('reversed bounds swap', () {
        final scheduler = EventScheduler(
          Rng(3),
          minSeconds: 0.6,
          maxSeconds: 0.2,
        )..prepare(rate);
        final starts = _events(scheduler, 50);
        for (var i = 1; i < starts.length; i++) {
          expect(
            (starts[i] - starts[i - 1]) / rate,
            inInclusiveRange(0.2 - _frame(rate), 0.6 + _frame(rate)),
          );
        }
      });

      test('NaN bounds are ignored', () {
        final scheduler = _fixed(3, rate)..setGap(double.nan, double.nan);
        expect(_firstSeconds(scheduler, rate), closeTo(3, _frame(rate)));
      });

      test('a NaN bound keeps only that bound', () {
        final scheduler = _fixed(3, rate)..setGap(double.nan, 1);
        expect(_firstSeconds(scheduler, rate), inInclusiveRange(1, 3));
      });

      test('NaN scale is ignored', () {
        final scheduler = _fixed(3, rate)..scale = 2;
        scheduler.scale = double.nan;
        expect(scheduler.scale, 2);
        expect(_firstSeconds(scheduler, rate), closeTo(6, _frame(rate)));
      });

      test('a block shorter than 256 frames keeps offsets and gaps', () {
        const min = 0.05, max = 0.1;
        final driver = _Driver(
          EventScheduler(Rng(11), minSeconds: min, maxSeconds: max)
            ..prepare(rate),
          frames: 37,
        );
        var last = driver.next();
        for (var i = 0; i < 100; i++) {
          final at = driver.next();
          expect(
            (at - last) / rate,
            inInclusiveRange(min - _frame(rate), max + _frame(rate)),
          );
          last = at;
        }
      });
    });
  }

  test('event times in seconds do not depend on the sample rate', () {
    List<int> starts(int rate) => _events(
      EventScheduler(Rng(9), minSeconds: 0.3, maxSeconds: 2.0)..prepare(rate),
      50,
    );
    final low = starts(44100);
    final high = starts(48000);
    for (var i = 0; i < low.length; i++) {
      expect(low[i] / 44100, closeTo(high[i] / 48000, _frame(44100)));
    }
  });

  test('equal seeds give equal offsets', () {
    List<int> starts() => _events(
      EventScheduler(Rng(4), minSeconds: 0.1, maxSeconds: 0.9)..prepare(48000),
      100,
    );
    expect(starts(), starts());
  });

  test('scale defaults to 1 and clamps to 0.1..10', () {
    final scheduler = _fixed(1, 48000);
    expect(scheduler.scale, 1.0);
    scheduler.scale = 0.001;
    expect(scheduler.scale, 0.1);
    scheduler.scale = 1000;
    expect(scheduler.scale, 10.0);
  });

  test('prepare forgets the drawn gap and the cursor', () {
    final scheduler = _fixed(5, 48000);
    _Driver(scheduler).wait(48000, 3);
    scheduler.prepare(48000);
    expect(_firstSeconds(scheduler, 48000), closeTo(5, _frame(48000)));
  });
}
