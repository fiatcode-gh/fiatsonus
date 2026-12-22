import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// Opens the app's modal bottom sheet: as tall as its content, under the
/// status bar at most, with a drag handle. Material's sheet transition, none
/// under reduced motion.
Future<void> showAppSheet(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : null,
  builder: builder,
);

/// A sheet's content: a title row (with an optional [action]) over
/// [children], padded, scrolling when taller than the sheet.
final class AppSheetBody extends StatelessWidget {
  const AppSheetBody({
    super.key,
    required this.title,
    this.titleStyle,
    this.action,
    required this.children,
  });

  final String title;

  /// The title's style; `textTheme.titleLarge` when null.
  final TextStyle? titleStyle;

  final Widget? action;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(AppSpace.l, 0, AppSpace.l, AppSpace.xl),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSize.sheetTitleHeight,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: titleStyle ?? Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              ?action,
            ],
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        ...children,
      ],
    ),
  );
}
