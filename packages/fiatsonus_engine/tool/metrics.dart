// Renders a soundscape in memory and prints one FMETRIC line of texture
// metrics over the window [from, secs - 4). Run from packages/fiatsonus_engine:
//   dart run tool/metrics.dart --scape waterfall --seed 1
import 'dart:io';
import 'dart:typed_data';

import 'package:args/args.dart';
import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:fiatsonus_engine/offline.dart';

const int _usageExit = 64;

final ArgParser _parser = ArgParser()
  ..addOption('scape', defaultsTo: 'waterfall', help: 'Soundscape id.')
  ..addOption('seed', defaultsTo: '1', help: 'Integer seed.')
  ..addOption('rate', defaultsTo: '48000', help: 'Sample rate in Hz.')
  ..addOption(
    'secs',
    defaultsTo: '74',
    help: 'Total render length in seconds, fades included.',
  )
  ..addOption(
    'from',
    defaultsTo: '10',
    help: 'Start of the measured window in seconds; it ends at secs - 4.',
  )
  ..addMultiOption(
    'param',
    valueHelp: 'id=value',
    splitCommas: false,
    help: 'Fixed param value (repeatable).',
  )
  ..addFlag('help', abbr: 'h', negatable: false, help: 'Show this usage.');

Never _usageError(String message) {
  stderr
    ..writeln('error: $message')
    ..writeln(_usage);
  exit(_usageExit);
}

String get _usage =>
    'Usage: dart run tool/metrics.dart [options]\n${_parser.usage}';

int _int(ArgResults r, String name) =>
    int.tryParse(r.option(name)!) ??
    _usageError('--$name must be an integer, got "${r.option(name)}"');

double _double(String name, String text) =>
    double.tryParse(text) ?? _usageError('$name must be a number, got "$text"');

/// Keeps a copy of every write: the render's pump reuses its buffer.
final class _MemorySink implements AudioSink {
  Int16List _buffer = Int16List(1 << 16);
  int _length = 0;

  Int16List get samples => Int16List.sublistView(_buffer, 0, _length);

  @override
  Future<void> start({required int sampleRate, required int channels}) async {}

  @override
  Future<void> write(Int16List interleaved) async {
    final end = _length + interleaved.length;
    if (end > _buffer.length) {
      var size = _buffer.length * 2;
      while (size < end) {
        size *= 2;
      }
      _buffer = Int16List(size)..setRange(0, _length, _buffer);
    }
    _buffer.setRange(_length, end, interleaved);
    _length = end;
  }

  @override
  Future<void> stop() async {}
}

Future<void> main(List<String> args) async {
  final ArgResults r;
  try {
    r = _parser.parse(args);
  } on FormatException catch (e) {
    _usageError(e.message);
  }
  if (r.flag('help')) {
    stdout.writeln(_usage);
    return;
  }
  if (r.rest.isNotEmpty) _usageError('unexpected argument "${r.rest.first}"');

  final scape = r.option('scape')!;
  final seed = _int(r, 'seed');
  final rate = _int(r, 'rate');
  final secs = _double('--secs', r.option('secs')!);
  final from = _double('--from', r.option('from')!);
  final params = <String, double>{};
  for (final p in r.multiOption('param')) {
    final eq = p.indexOf('=');
    if (eq <= 0) _usageError('--param must be id=value, got "$p"');
    params[p.substring(0, eq)] = _double(
      '--param ${p.substring(0, eq)}',
      p.substring(eq + 1),
    );
  }
  // Negated comparisons so NaN is rejected too.
  if (!(from >= 0)) _usageError('--from must be at least 0, got $from');
  if (!(secs - 4 - from >= 2)) {
    _usageError('the measured span [from, secs - 4) must be at least 2 s');
  }

  final sink = _MemorySink();
  final RenderSummary s;
  try {
    s = await renderOffline(
      RenderJob(
        scapeId: scape,
        sampleRate: rate,
        seed: seed,
        seconds: secs,
        params: params,
      ),
      sink,
    );
  } on ArgumentError catch (e) {
    _usageError(
      '${e.message}${e.invalidValue == null ? '' : ': ${e.invalidValue}'}',
    );
  }

  final m = measureTexture(
    sink.samples,
    rate,
    (from * rate).round(),
    ((secs - 4) * rate).round(),
  );
  stdout.writeln(
    'FMETRIC v=1 scape=$scape seed=$seed rate=$rate '
    'lufs=${m.lufs.toStringAsFixed(2)} '
    'phone_lufs=${m.phoneLufs.toStringAsFixed(2)} '
    'below500=${m.belowShare.toStringAsFixed(3)} '
    'above2k=${m.aboveShare.toStringAsFixed(3)} '
    'gap=${m.gapShare.toStringAsFixed(3)} '
    'crack_s=${m.cracksPerSecond.toStringAsFixed(2)} '
    'pop_s=${m.popsPerSecond.toStringAsFixed(2)} '
    'crest99=${m.crest99Db.toStringAsFixed(1)}',
  );
  if (s.faultBlocks != 0) exitCode = 1;
}
