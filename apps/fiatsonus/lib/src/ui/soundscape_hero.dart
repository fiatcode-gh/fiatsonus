import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../playback/soundscape_names.dart';
import '../settings/settings_controller.dart';
import 'app_theme.dart';

/// The selected soundscape as the hero: an eyebrow with its place in the
/// catalog, its name and description on pages the user swipes between, and
/// one page dot per soundscape that selects it on a tap.
///
/// A swipe selects only when it comes to rest on another page; any
/// selection, a swipe's included, moves the eyebrow, dots and page to it.
final class SoundscapeHero extends StatefulWidget {
  const SoundscapeHero({super.key, required this.settings});

  final SettingsController settings;

  @override
  State<SoundscapeHero> createState() => _SoundscapeHeroState();
}

final class _SoundscapeHeroState extends State<SoundscapeHero> {
  SettingsController get _settings => widget.settings;

  late final List<String> _ids;
  late final PageController _pages;

  /// The page shown or being animated to.
  late int _page;

  /// The soundscape the eyebrow and dots last showed.
  late String _shownId;

  @override
  void initState() {
    super.initState();
    _ids = _settings.catalog.keys.toList();
    _shownId = _settings.soundscapeId;
    _page = _ids.indexOf(_shownId);
    _pages = PageController(initialPage: _page);
    _settings.addListener(_onSettings);
  }

  @override
  void dispose() {
    _settings.removeListener(_onSettings);
    _pages.dispose();
    super.dispose();
  }

  /// Follows a selection; param changes (same id) rebuild nothing.
  void _onSettings() {
    final id = _settings.soundscapeId;
    if (id == _shownId) return;
    _shownId = id;
    setState(() {});
    final target = _ids.indexOf(id);
    if (target == _page) return;
    _page = target;
    if (!_pages.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pages.hasClients && _pages.page?.round() != _page) {
          _pages.jumpToPage(_page);
        }
      });
    } else if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(target);
    } else {
      unawaited(
        _pages.animateToPage(
          target,
          duration: AppMotion.page,
          curve: AppMotion.emphasized,
        ),
      );
    }
  }

  /// Selects the page a swipe came to rest on.
  bool _onScrollEnd(ScrollEndNotification notification) {
    if (notification.depth != 0) return false;
    _page = _pages.page!.round();
    final id = _ids[_page];
    if (id != _settings.soundscapeId) _settings.selectSoundscape(id);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = _ids.indexOf(_settings.soundscapeId) + 1;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.l),
          child: Text(
            'SOUNDSCAPE $n / ${_ids.length}',
            semanticsLabel: 'Soundscape $n of ${_ids.length}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: AppSize.heroTopGap),
        Semantics(
          container: true,
          identifier: 'soundscapeHero',
          child: Stack(
            children: [
              // Hidden copies of every page size the hero to the tallest, so
              // a swipe never moves what sits below it; the PageView itself
              // is positioned and never asked for its intrinsic size.
              for (final id in _ids)
                Visibility(
                  visible: false,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: _HeroPage(id),
                ),
              Positioned.fill(
                child: NotificationListener<ScrollEndNotification>(
                  onNotification: _onScrollEnd,
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: _ids.length,
                    itemBuilder: (_, i) => _HeroPage(_ids[i]),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSize.heroDotsGap),
        _SoundscapeDots(
          ids: _ids,
          selectedId: _settings.soundscapeId,
          onSelect: _settings.selectSoundscape,
        ),
      ],
    );
  }
}

/// One soundscape's name, one line in the display serif, over its
/// description.
final class _HeroPage extends StatelessWidget {
  const _HeroPage(this.id);

  final String id;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.l),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                soundscapeName(id),
                maxLines: 1,
                softWrap: false,
                style: theme.textTheme.displayLarge?.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: AppSize.heroNameGap),
            Text(
              soundscapeDescription(id),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One 48 dp target per soundscape: an outline dot, or an amber stadium for
/// the selected one; each one TalkBack button with its name and state.
final class _SoundscapeDots extends StatelessWidget {
  const _SoundscapeDots({
    required this.ids,
    required this.selectedId,
    required this.onSelect,
  });

  final List<String> ids;
  final String selectedId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final id in ids)
          Semantics(
            container: true,
            identifier: 'soundscape-$id',
            button: true,
            selected: id == selectedId,
            label: soundscapeName(id),
            child: SizedBox.square(
              dimension: AppSize.dotTarget,
              child: Material(
                type: MaterialType.transparency,
                child: InkResponse(
                  key: Key('soundscape-$id'),
                  radius: AppSize.dotTarget / 2,
                  onTap: () => onSelect(id),
                  child: Center(
                    child: SizedBox(
                      width: id == selectedId
                          ? AppSize.dotSelectedWidth
                          : AppSize.dot,
                      height: AppSize.dot,
                      child: DecoratedBox(
                        decoration: id == selectedId
                            ? ShapeDecoration(
                                color: scheme.primary,
                                shape: const StadiumBorder(),
                              )
                            : BoxDecoration(
                                color: scheme.outline,
                                shape: BoxShape.circle,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
