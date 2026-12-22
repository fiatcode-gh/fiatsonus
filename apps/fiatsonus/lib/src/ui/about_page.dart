import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_theme.dart';

final Uri _coffeeUrl = Uri.https('buymeacoffee.com', '/fiatcode');
final Uri _sourceUrl = Uri.https('github.com', '/fiatcode-gh/fiatsonus');
final Uri _privacyUrl = Uri.https(
  'github.com',
  '/fiatcode-gh/fiatsonus/blob/main/PRIVACY.md',
);

/// What fiatsonus is, the installed version, a way to buy the developer a
/// coffee, and links to the source, the privacy policy and the licences.
/// Web pages open in the external browser: the app has no internet
/// permission.
final class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

final class _AboutPageState extends State<AboutPage> {
  /// The installed version as name and code; empty until it is read.
  String _version = '';

  @override
  void initState() {
    super.initState();
    _readVersion();
  }

  Future<void> _readVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() => _version = 'Version ${info.version} (${info.buildNumber})');
  }

  /// Opens [url] in the external browser, or says which address did not open.
  Future<void> _open(Uri url) async {
    bool opened;
    try {
      opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    } on Exception {
      opened = false;
    }
    if (opened || !mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text('Could not open ${url.host}${url.path}.')),
        snackBarAnimationStyle: MediaQuery.disableAnimationsOf(context)
            ? AnimationStyle.noAnimation
            : null,
      );
  }

  void _openLicences() =>
      showLicensePage(context: context, applicationVersion: _version);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.l),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Image.asset(
                      'assets/brand/lockup_on_dark.png',
                      width: AppSize.lockupWidth,
                      height: AppSize.lockupHeight,
                      semanticLabel: 'fiatsonus',
                    ),
                    const SizedBox(height: AppSpace.m),
                    Text(
                      'Ambient sound, made with code while it plays. '
                      'It works offline.',
                      style: text.bodyLarge,
                    ),
                    const SizedBox(height: AppSpace.s),
                    Text(
                      _version,
                      style: text.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpace.xl),
                    Text(
                      'I make fiatsonus with love and coffee. If you find it '
                      'useful, please consider buying me a coffee. It unlocks '
                      'nothing: the whole app is already yours. Thank you!',
                      style: text.bodyLarge,
                    ),
                    const SizedBox(height: AppSpace.m),
                    _CoffeeButton(onPressed: () => _open(_coffeeUrl)),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.l),
              _LinkRow(
                id: 'openSource',
                label: 'Source code',
                icon: Icons.open_in_new,
                onTap: () => _open(_sourceUrl),
              ),
              _LinkRow(
                id: 'openPrivacy',
                label: 'Privacy policy',
                icon: Icons.open_in_new,
                onTap: () => _open(_privacyUrl),
              ),
              _LinkRow(
                id: 'openLicences',
                label: 'Credits and licences',
                icon: Icons.chevron_right,
                onTap: _openLicences,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The page's main action, in the look of the main screen's Play: a dark
/// stadium with an amber ring.
final class _CoffeeButton extends StatelessWidget {
  const _CoffeeButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      identifier: 'buyCoffee',
      child: FilledButton.icon(
        key: const Key('buyCoffee'),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(AppSize.coffeeButton),
          backgroundColor: scheme.surfaceContainer,
          foregroundColor: scheme.primary,
          side: BorderSide(
            color: scheme.primary.withValues(alpha: AppPlay.ringIdleAlpha),
            width: AppSize.playRing,
          ),
        ),
        onPressed: onPressed,
        icon: const Icon(Icons.coffee_outlined),
        label: const Text('Buy me a coffee'),
      ),
    );
  }
}

/// A full-width row that opens something: a label and a quiet [icon] that
/// tells a web page from a page in the app.
final class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.id,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  /// The semantics identifier and the key.
  final String id;
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      identifier: id,
      child: ListTile(
        key: Key(id),
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.l),
        title: Text(label, style: theme.textTheme.titleSmall),
        trailing: Icon(
          icon,
          size: AppSize.controlIcon,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        onTap: onTap,
      ),
    );
  }
}
