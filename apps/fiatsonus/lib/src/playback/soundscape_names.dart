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
