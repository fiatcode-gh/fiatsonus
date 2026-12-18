/// The name each catalog soundscape shows to the user.
///
/// Every id in `soundscapeIds` needs an entry here: units 4–7 add theirs
/// with the soundscape, and `soundscape_names_test.dart` fails otherwise.
const Map<String, String> _names = {
  'waterfall': 'Waterfall',
  'ocean': 'Ocean',
  'stream': 'Stream',
  'forest': 'Forest',
  'city': 'City',
};

/// The user-facing name of [id]; an id without an entry names itself.
String soundscapeName(String id) => _names[id] ?? id;

/// The one-line description each catalog soundscape shows under its name.
///
/// Every id in `soundscapeIds` needs an entry here, like in `_names`;
/// `soundscape_names_test.dart` fails otherwise.
const Map<String, String> _descriptions = {
  'waterfall': 'Falling water and a plunge pool',
  'ocean': 'Waves breaking on a pebble beach',
  'stream': 'A brook running over stones',
  'forest': 'Crickets and leaves in a night forest',
  'city': 'A distant city at night',
};

/// The user-facing description of [id]; empty for an id without an entry.
String soundscapeDescription(String id) => _descriptions[id] ?? '';
