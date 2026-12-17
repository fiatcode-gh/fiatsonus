import '../core/soundscape.dart';
import 'city/city_soundscape.dart';
import 'forest/forest_soundscape.dart';
import 'ocean/ocean.dart';
import 'stream/stream_soundscape.dart';
import 'waterfall/waterfall.dart';

/// Ids of every soundscape [createSoundscape] can build.
const List<String> soundscapeIds = [
  'waterfall',
  'ocean',
  'stream',
  'forest',
  'city',
];

/// A new, unprepared soundscape for [id], or null for an unknown id.
Soundscape? createSoundscape(String id) => switch (id) {
  'waterfall' => Waterfall(),
  'ocean' => Ocean(),
  'stream' => StreamSoundscape(),
  'forest' => ForestSoundscape(),
  'city' => CitySoundscape(),
  _ => null,
};
