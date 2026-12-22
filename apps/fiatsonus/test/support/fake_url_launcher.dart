import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// Records launches instead of opening a browser.
final class FakeUrlLauncher extends UrlLauncherPlatform {
  /// Installs a new fake as the platform until the test ends.
  factory FakeUrlLauncher.install() {
    final original = UrlLauncherPlatform.instance;
    addTearDown(() => UrlLauncherPlatform.instance = original);
    final fake = FakeUrlLauncher._();
    UrlLauncherPlatform.instance = fake;
    return fake;
  }

  FakeUrlLauncher._();

  final List<({String url, PreferredLaunchMode mode})> launches = [];

  /// What a launch answers when [error] is null.
  bool result = true;

  /// What a launch throws.
  Exception? error;

  /// When set, a launch answers only once this completes.
  Future<void>? gate;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launches.add((url: url, mode: options.mode));
    await gate;
    if (error case final error?) throw error;
    return result;
  }
}
