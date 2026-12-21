import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/build/build_target.dart';
import 'package:mobcode/build/capability.dart';
import 'package:mobcode/build/planner.dart';
import 'package:mobcode/build/transfer_policy.dart';

const flutterPubspec = 'name: app\ndependencies:\n  flutter:\n    sdk: flutter\n';

HostCapabilities caps(String probe) => parseProbe(probe, at: DateTime(2026));

// The phone's Alpine: musl, no Flutter, no Android SDK; node works.
const alpineProbe = '''
H|os|Linux
H|arch|aarch64
H|distro|Alpine Linux v3.24
H|libc|musl
H|disk|2048000
T|flutter||-1|
T|java||-1|
T|node|/usr/bin/node|0|v22.11.0
T|npm|/usr/bin/npm|0|10.9.0
T|cc||-1|
T|cmake||-1|
T|cargo||-1|
T|go||-1|
T|xcodebuild||-1|
''';

// A Linux computer with Flutter, a JDK and the Android SDK.
const linuxProbe = '''
H|os|Linux
H|arch|x86_64
H|libc|glibc
H|disk|50000000
H|android_sdk|/home/u/Android
T|flutter|/home/u/flutter/bin/flutter|0|Flutter 3.38.0 • channel stable
T|java|/usr/bin/java|0|openjdk version "21.0.5"
T|node|/usr/bin/node|0|v22.0.0
T|npm|/usr/bin/npm|0|10.0.0
T|cc|/usr/bin/cc|0|cc (GCC) 15.1
T|cmake|/usr/bin/cmake|0|cmake version 3.31
T|cargo||-1|
T|go||-1|
T|xcodebuild||-1|
''';

BuildTarget target(String id) => detectTargets({'pubspec.yaml', 'lib'}, (_) => flutterPubspec).firstWhere((t) => t.id == id);

void main() {
  group('targets', () {
    test('a Flutter project offers Android, web, desktop and iOS targets', () {
      final ids = detectTargets({'pubspec.yaml'}, (_) => flutterPubspec).map((t) => t.id).toList();
      expect(ids, containsAll(['flutter-apk', 'flutter-aab', 'flutter-web', 'flutter-linux', 'flutter-ios', 'flutter-windows']));
      expect(detectTargets({'pubspec.yaml'}, (_) => 'name: cli\n').where((t) => t.id.startsWith('flutter')), isEmpty, reason: 'plain Dart');
      expect(detectTargets({'package.json'}, (_) => '{"scripts":{"build":"vite build"}}').single.id, 'web-npm');
      expect(detectTargets({'settings.gradle', 'app'}, (_) => '').single.id, 'android-apk');
    });
  });

  group('capability', () {
    test('a tool counts only if running it worked; failures say why', () {
      expect(classify('', -1, '').state, ToolState.missing);
      expect(classify('/x/aapt2', 126, 'sh: /x/aapt2: cannot execute binary file: Exec format error').state, ToolState.wrongArch);
      expect(classify('/x/aapt2', 127, 'Error loading shared library ld-linux-x86-64.so.2: No such file or directory').state, ToolState.missingLibrary);
      expect(classify('/x/tool', 126, 'permission denied').state, ToolState.notExecutable);
      expect(classify('/x/flutter', 124, '').state, ToolState.timeout);
      expect(classify('/x/java', 1, 'Error: could not find libjava.so').state, ToolState.failing);
      expect(classify('/usr/bin/node', 0, 'v22').ok, isTrue);
    });

    test('host facts are parsed', () {
      final h = caps(linuxProbe);
      expect([h.hostOs, h.arch, h.libc, h.androidSdk, h.diskFreeMb], [HostOs.linux, 'x86_64', 'glibc', '/home/u/Android', 48828]);
      expect(h.tool('flutter').detail, startsWith('Flutter 3.38'));
      expect(caps('H|os|Darwin\n').hostOs, HostOs.macos);
      expect(caps('H|os|MINGW64_NT-10.0\n').hostOs, HostOs.windows);
    });

    test('a Flutter web build does not need the Android SDK', () {
      final h = caps(linuxProbe.replaceAll('H|android_sdk|/home/u/Android\n', ''));
      expect(missingFor(target('flutter-web'), h), isEmpty);
      expect(missingFor(target('flutter-apk'), h).single, startsWith('Android SDK'));
    });
  });

  group('planner', () {
    final phone = caps(alpineProbe);
    final pc = caps(linuxProbe);

    test('local when verified; the phone cannot build a Flutter APK, a capable trusted host can', () {
      expect(plan(detectTargets({'package.json'}, (_) => '"build":').single, local: phone).kind, PlanKind.local);
      final p = plan(target('flutter-apk'), local: phone, hosts: [HostCandidate(id: 'pc', label: 'me@pc', reach: Reach.ok, caps: pc, trust: Trust.trusted)]);
      expect([p.kind, p.hostId, p.needsConsent], [PlanKind.ssh, 'pc', false]);
      expect(p.reasons.single, contains('Flutter SDK: not installed'));
    });

    test('a first-time host or disabled automatic fallback needs consent', () {
      expect(plan(target('flutter-apk'), local: phone, hosts: [HostCandidate(id: 'pc', label: 'me@pc', reach: Reach.ok, caps: pc)]).needsConsent, isTrue);
      expect(plan(target('flutter-apk'), local: phone, hosts: [HostCandidate(id: 'pc', label: 'me@pc', reach: Reach.ok, caps: pc, trust: Trust.trusted)],
          prefs: const BuildPrefs(autoRemoteFallback: false)).needsConsent, isTrue);
    });

    test('SSH login alone does not make a host eligible', () {
      final p = plan(target('flutter-ios'), local: phone, hosts: [HostCandidate(id: 'pc', label: 'me@pc', reach: Reach.ok, caps: pc, trust: Trust.trusted)]);
      expect(p.kind, PlanKind.none);
      expect(p.reasons.last, contains('needs macOS'));
      expect(p.guidance.first, contains('Mac with Xcode'));
    });

    test('unreachable hosts and missing internet give recovery guidance, never a cloud claim', () {
      final p = plan(target('flutter-apk'), local: phone, hosts: const [HostCandidate(id: 'pc', label: 'me@pc', reach: Reach.noNetwork)]);
      expect(p.kind, PlanKind.none);
      expect(p.guidance.first, contains('Connect to Wi-Fi'));
      expect(p.guidance.last, contains('No cloud build provider is configured'));
    });

    test('a configured cloud provider is used only when signed in, supporting the target and within quota; always with consent', () {
      const cloud = CloudCandidate(id: 'c', label: 'CI', configured: true, authenticated: true, targets: {'flutter-apk'});
      final p = plan(target('flutter-apk'), local: phone, clouds: const [cloud]);
      expect([p.kind, p.needsConsent, p.metered], [PlanKind.cloud, true, true]);
      expect(plan(target('flutter-apk'), local: phone, clouds: const [CloudCandidate(id: 'c', label: 'CI', configured: true, authenticated: true, targets: {'flutter-apk'}, withinQuota: false)]).kind, PlanKind.none);
      expect(plan(target('flutter-web'), local: phone, clouds: const [cloud]).kind, PlanKind.none);
    });

    test('preferring a remote computer overrides a working local build', () {
      final t = detectTargets({'package.json'}, (_) => '"build":').single;
      expect(plan(t, local: phone, hosts: [HostCandidate(id: 'pc', label: 'me@pc', reach: Reach.ok, caps: pc, trust: Trust.trusted)], prefs: const BuildPrefs(preferRemote: true)).kind, PlanKind.ssh);
    });
  });

  group('transfer policy', () {
    test('credentials, caches and outputs are never uploaded', () {
      for (final p in ['android/key.properties', 'android/app/upload.jks', 'build/app/x', '.git/config', 'node_modules/a/b.js', '.env',
          '.env.production', 'ios/certs/dist.p12', '.mobcode/env', 'android/local.properties', 'id_ed25519', 'certs/server.pem', 'app-release.apk']) {
        expect(excludedByName(p), isNotNull, reason: p);
      }
      for (final p in ['lib/main.dart', 'pubspec.yaml', 'android/app/build.gradle', 'web/index.html', 'README.md']) {
        expect(excludedByName(p), isNull, reason: p);
      }
    });

    test('secret-looking content is withheld (heuristic)', () {
      expect(secretIn('-----BEGIN OPENSSH PRIVATE KEY-----\nabc'), 'private key');
      expect(secretIn('const k = "${'AKIA'}ABCDEFGHIJKLMNOP";'), 'cloud access key');
      expect(secretIn('storePassword=hunter2hunter2'), 'password or secret value');
      expect(secretIn('final password = TextEditingController();'), isNull);
      expect(secretIn('const apiKey = "sk_live_abcdef123456";'), 'password or secret value');
      expect(secretIn('if (password == null) return;'), isNull);
      expect(secretIn('password: \${{ secrets.PW }}'), isNull, reason: 'a reference, not a value');
    });

    test('paths cannot escape the project; shell words are quoted', () {
      for (final bad in ['../x', 'a/../../x', '/etc/passwd', '~/x', 'a\\..\\b', 'a//b', 'a\nb', '']) {
        expect(safeRelative(bad), isFalse, reason: bad);
      }
      expect(safeRelative('build/app/outputs/flutter-apk/app-debug.apk'), isTrue);
      expect(shq("it's; rm -rf ~"), "'it'\\''s; rm -rf ~'");
    });

    test('artifacts are checked for structure, not extension', () {
      final zipHead = [0x50, 0x4b, 3, 4];
      expect(artifactProblem('apk', 10, zipHead, names: ['AndroidManifest.xml', 'classes.dex']), isNull);
      expect(artifactProblem('apk', 10, [0x7f, 0x45, 0x4c, 0x46]), contains('not a zip'));
      expect(artifactProblem('apk', 10, zipHead, names: ['readme.txt']), contains('AndroidManifest'));
      expect(artifactProblem('aab', 10, zipHead, names: ['base/manifest/AndroidManifest.xml']), isNull);
      expect(artifactProblem('apk', 0, zipHead), 'empty file');
      expect(artifactProblem('elf', 10, [0x7f, 0x45, 0x4c, 0x46]), isNull);
    });
  });
}
