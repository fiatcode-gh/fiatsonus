import 'package:fiatsonus/src/settings/settings.dart';
import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:flutter_test/flutter_test.dart';

final Map<String, List<ParamSpec>> _waterfallOnly = {
  'waterfall': createSoundscape('waterfall')!.params,
};

final Map<String, List<ParamSpec>> _catalog = {
  'waterfall': createSoundscape('waterfall')!.params,
  'ocean': const [ParamSpec('depth', 'Depth', 0.3)],
};

final Map<String, List<ParamSpec>> _real = {
  for (final id in soundscapeIds) id: createSoundscape(id)!.params,
};

const String _defaultWaterfallJson =
    '{"v":1,"soundscape":"waterfall","timerMinutes":0,'
    '"params":{"waterfall":{"height":0.5,"spray":0.4,"width":0.7,"distance":0.4}}}';

/// Builds stored JSON for [_catalog] from the given parts.
String _stored({
  String soundscape = '"ocean"',
  String timerMinutes = '0',
  String params = '{}',
}) =>
    '{"v":1,"soundscape":$soundscape,"timerMinutes":$timerMinutes,'
    '"params":$params}';

void main() {
  test('defaultSettings holds the first id, every default and Off', () {
    final settings = defaultSettings(_catalog);

    expect(settings.soundscapeId, 'waterfall');
    expect(settings.timer, Duration.zero);
    expect(settings.params, {
      'waterfall': {'height': 0.5, 'spray': 0.4, 'width': 0.7, 'distance': 0.4},
      'ocean': {'depth': 0.3},
    });
  });

  test('encoding the default waterfall settings is byte-stable', () {
    expect(
      encodeSettings(defaultSettings(_waterfallOnly), _waterfallOnly),
      _defaultWaterfallJson,
    );
  });

  test('the default settings of the real catalog encode every soundscape '
      'in catalog order', () {
    expect(
      encodeSettings(defaultSettings(_real), _real),
      '{"v":1,"soundscape":"waterfall","timerMinutes":0,"params":{'
      '"waterfall":{"height":0.5,"spray":0.4,"width":0.7,"distance":0.4},'
      '"ocean":{"size":0.5,"rhythm":0.5,"distance":0.3,"beach":0.0,'
      '"wind":0.2},'
      '"stream":{"flow":0.5,"size":0.4,"rockiness":0.4,"distance":0.3},'
      '"forest":{"insects":0.5,"warmth":0.5,"wind":0.3},'
      '"city":{"traffic":0.4,"distance":0.6,"time":0.5}}}',
    );
  });

  test('stored settings from before Forest load with Forest at its '
      'defaults', () {
    final decoded = decodeSettings(
      '{"v":1,"soundscape":"stream","timerMinutes":0,"params":{'
      '"waterfall":{"height":0.8,"spray":0.4,"width":0.7,"distance":0.4},'
      '"ocean":{"size":0.6,"rhythm":0.5,"distance":0.3,"beach":0.1,'
      '"wind":0.2},'
      '"stream":{"flow":0.9,"size":0.4,"rockiness":0.4,"distance":0.3}}}',
      _real,
    );

    expect(decoded.soundscapeId, 'stream');
    expect(decoded.params['forest'], {
      'insects': 0.5,
      'warmth': 0.5,
      'wind': 0.3,
    });
    expect(decoded.params['waterfall']!['height'], 0.8);
    expect(decoded.params['ocean']!['beach'], 0.1);
    expect(decoded.params['stream']!['flow'], 0.9);
  });

  test('a stored Forest selection and values survive encode and decode', () {
    final defaults = defaultSettings(_real);
    final settings = Settings(
      soundscapeId: 'forest',
      params: {
        ...defaults.params,
        'forest': {'insects': 1, 'warmth': 0, 'wind': 0.75},
      },
      timer: Duration.zero,
    );

    final decoded = decodeSettings(encodeSettings(settings, _real), _real);

    expect(decoded.soundscapeId, 'forest');
    expect(decoded.params['forest'], {
      'insects': 1.0,
      'warmth': 0.0,
      'wind': 0.75,
    });
  });

  test('stored settings from before City load with City at its defaults', () {
    final decoded = decodeSettings(
      '{"v":1,"soundscape":"forest","timerMinutes":0,"params":{'
      '"waterfall":{"height":0.8,"spray":0.4,"width":0.7,"distance":0.4},'
      '"ocean":{"size":0.6,"rhythm":0.5,"distance":0.3,"beach":0.1,'
      '"wind":0.2},'
      '"stream":{"flow":0.9,"size":0.4,"rockiness":0.4,"distance":0.3},'
      '"forest":{"insects":0.9,"warmth":0.1,"wind":0.6}}}',
      _real,
    );

    expect(decoded.soundscapeId, 'forest');
    expect(decoded.params['forest'], {
      'insects': 0.9,
      'warmth': 0.1,
      'wind': 0.6,
    });
    expect(decoded.params['city'], {
      'traffic': 0.4,
      'distance': 0.6,
      'time': 0.5,
    });
    expect(decoded.params['waterfall']!['height'], 0.8);
    expect(decoded.params['ocean']!['beach'], 0.1);
    expect(decoded.params['stream']!['flow'], 0.9);
  });

  test('a stored City selection and values survive encode and decode', () {
    final defaults = defaultSettings(_real);
    final settings = Settings(
      soundscapeId: 'city',
      params: {
        ...defaults.params,
        'city': {'traffic': 1, 'distance': 0, 'time': 0.75},
      },
      timer: Duration.zero,
    );

    final decoded = decodeSettings(encodeSettings(settings, _real), _real);

    expect(decoded.soundscapeId, 'city');
    expect(decoded.params['city'], {
      'traffic': 1.0,
      'distance': 0.0,
      'time': 0.75,
    });
  });

  test('encode then decode keeps every value', () {
    const settings = Settings(
      soundscapeId: 'ocean',
      params: {
        'waterfall': {'height': 0.1, 'spray': 0.2, 'width': 0.3, 'distance': 1},
        'ocean': {'depth': 0},
      },
      timer: Duration(minutes: 90),
    );

    final decoded = decodeSettings(
      encodeSettings(settings, _catalog),
      _catalog,
    );

    expect(decoded.soundscapeId, 'ocean');
    expect(decoded.timer, const Duration(minutes: 90));
    expect(decoded.params, settings.params);
  });

  test('null decodes to defaults', () {
    expect(_encode(decodeSettings(null, _catalog)), _defaults());
  });

  test('text that is not JSON decodes to defaults', () {
    expect(_encode(decodeSettings('not json', _catalog)), _defaults());
  });

  test('JSON that is not a map decodes to defaults', () {
    expect(_encode(decodeSettings('[]', _catalog)), _defaults());
  });

  test('another version decodes to defaults', () {
    final raw = _stored(timerMinutes: '30').replaceFirst('"v":1', '"v":2');

    expect(_encode(decodeSettings(raw, _catalog)), _defaults());
  });

  test('an unknown soundscape decodes to the first catalog id', () {
    final decoded = decodeSettings(
      _stored(soundscape: '"forest"', timerMinutes: '30'),
      _catalog,
    );

    expect(decoded.soundscapeId, 'waterfall');
    expect(decoded.timer, const Duration(minutes: 30));
  });

  test('unknown soundscape and param keys are ignored, others kept', () {
    final decoded = decodeSettings(
      _stored(
        params:
            '{"forest":{"wind":0.9},'
            '"ocean":{"depth":0.8,"swell":0.1}}',
      ),
      _catalog,
    );

    expect(decoded.params, {
      'waterfall': {'height': 0.5, 'spray': 0.4, 'width': 0.7, 'distance': 0.4},
      'ocean': {'depth': 0.8},
    });
  });

  test('a negative value is clamped to 0', () {
    expect(_depth('-0.5'), 0);
  });

  test('a value above 1 is clamped to 1', () {
    expect(_depth('1.7'), 1);
  });

  test('a string value falls back to the default', () {
    expect(_depth('"0.3"'), 0.3);
    expect(_depth('"0.9"'), 0.3);
  });

  test('a boolean value falls back to the default', () {
    expect(_depth('true'), 0.3);
  });

  test('an integer value is read as a double', () {
    expect(_depth('1'), 1.0);
  });

  test('timerMinutes 30 decodes to 30 minutes', () {
    expect(
      decodeSettings(_stored(timerMinutes: '30'), _catalog).timer,
      const Duration(minutes: 30),
    );
  });

  test('timerMinutes that is not a choice decodes to Off', () {
    expect(
      decodeSettings(_stored(timerMinutes: '20'), _catalog).timer,
      Duration.zero,
    );
  });

  test('timerMinutes as a string decodes to Off', () {
    expect(
      decodeSettings(_stored(timerMinutes: '"30"'), _catalog).timer,
      Duration.zero,
    );
  });

  test('params as a list decodes to defaults, soundscape and timer kept', () {
    final decoded = decodeSettings(
      _stored(timerMinutes: '45', params: '[0.1,0.2]'),
      _catalog,
    );

    expect(decoded.soundscapeId, 'ocean');
    expect(decoded.timer, const Duration(minutes: 45));
    expect(decoded.params, defaultSettings(_catalog).params);
  });

  test('a soundscape entry that is not a map decodes to its defaults', () {
    final decoded = decodeSettings(
      _stored(params: '{"waterfall":0.2,"ocean":{"depth":0.6}}'),
      _catalog,
    );

    expect(decoded.params, {
      'waterfall': {'height': 0.5, 'spray': 0.4, 'width': 0.7, 'distance': 0.4},
      'ocean': {'depth': 0.6},
    });
  });
}

String _encode(Settings settings) => encodeSettings(settings, _catalog);

String _defaults() => _encode(defaultSettings(_catalog));

/// The decoded ocean `depth` for the stored JSON value [value].
double? _depth(String value) => decodeSettings(
  _stored(params: '{"ocean":{"depth":$value}}'),
  _catalog,
).params['ocean']!['depth'];
