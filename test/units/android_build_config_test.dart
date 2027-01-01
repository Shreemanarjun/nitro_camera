import 'dart:io';

import 'package:test/test.dart';

/// Android packaging invariants that a Dart VM unit test can check directly.
/// The end-to-end build (clean + upgrade without `flutter clean`) lives in
/// `tool/android_consumer_test.sh`.
void main() {
  final gradle = File('android/build.gradle').readAsStringSync();

  group('android/build.gradle', () {
    test('does not declare KGP where Flutter detects and warns', () {
      // Flutter's migration detector scans the plugin build file for these
      // forms and warns that the plugin applies the Kotlin Gradle Plugin.
      expect(
        RegExp(
          r'''^\s*plugins\s*\{[^{}]*?\bid\s+["']org\.jetbrains\.kotlin\.android["']''',
          multiLine: true,
        ).hasMatch(gradle),
        isFalse,
        reason: 'declare KGP via pluginManager.apply so Flutter can own it',
      );
      expect(
        RegExp(
          r'''^\s*apply\s+plugin\s*:\s*["'](?:kotlin-android|org\.jetbrains\.kotlin\.android)["']''',
          multiLine: true,
        ).hasMatch(gradle),
        isFalse,
      );
    });

    test('still supports standalone Gradle builds without Flutter', () {
      expect(gradle, contains('pluginManager.apply("org.jetbrains.kotlin.android")'));
      expect(gradle, contains("classpath 'org.jetbrains.kotlin:kotlin-gradle-plugin:"));
    });

    test('disables Kotlin incremental compilation after evaluation', () {
      // A dependency version change moves the pub-cache source path; Kotlin's
      // incremental cache can then drop PhotoOutput from CameraSession.kt.
      expect(gradle, contains('gradle.projectsEvaluated'));
      expect(gradle, contains("it.name.startsWith('compile')"));
      expect(gradle, contains('it.incremental = false'));
    });
  });
}
