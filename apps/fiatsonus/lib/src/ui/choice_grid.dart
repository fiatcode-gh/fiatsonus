import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// Equal-width cells in rows, as many columns as fit [minCellWidth] scaled
/// by the text scale of [fontSize]; never fewer than 1 or more than children.
final class ChoiceGrid extends StatelessWidget {
  const ChoiceGrid({
    super.key,
    required this.minCellWidth,
    required this.fontSize,
    required this.children,
  });

  final double minCellWidth;
  final double fontSize;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(fontSize) / fontSize;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            ((constraints.maxWidth + AppSpace.s) /
                    (minCellWidth * scale + AppSpace.s))
                .floor()
                .clamp(1, children.length);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.s,
          children: [
            for (var start = 0; start < children.length; start += columns)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpace.s,
                  children: [
                    for (var i = start; i < start + columns; i++)
                      Expanded(
                        child: i < children.length
                            ? children[i]
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// One choice of a group: a seed dot and border mark the selected one.
final class ChoiceTile extends StatelessWidget {
  const ChoiceTile({
    super.key,
    required this.identifier,
    required this.label,
    this.semanticsLabel,
    required this.selected,
    required this.onTap,
    this.prominent = false,
  });

  /// The Semantics identifier (Android's resource-id).
  final String identifier;

  /// The visible text.
  final String label;

  /// The spoken text when it differs from [label].
  final String? semanticsLabel;

  final bool selected;
  final VoidCallback onTap;

  /// A soundscape tile (true) or a timer choice (false).
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSize.tileRadius),
      side: selected
          ? BorderSide(color: scheme.primary, width: AppSize.selectedBorder)
          : BorderSide.none,
    );
    final base = prominent
        ? theme.textTheme.titleSmall
        : theme.textTheme.labelLarge;
    return Semantics(
      container: true,
      identifier: identifier,
      button: true,
      selected: selected,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: selected
              ? scheme.surfaceContainerHigh
              : scheme.surfaceContainer,
          shape: shape,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: prominent ? AppSize.tileHeight : AppSize.chipHeight,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: prominent ? AppSpace.sm : AppSpace.s,
                  vertical: AppSpace.s,
                ),
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: AppSize.seedDot,
                      child: selected
                          ? DecoratedBox(
                              decoration: BoxDecoration(
                                color: scheme.primary,
                                shape: BoxShape.circle,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: AppSpace.s),
                    Expanded(
                      child: Text(
                        label,
                        semanticsLabel: semanticsLabel,
                        style: base?.copyWith(
                          color: selected
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                          fontWeight: selected ? FontWeight.w600 : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
