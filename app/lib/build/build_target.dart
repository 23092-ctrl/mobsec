/// What a project can be built into, and what each build needs (Batch 11 adaptive builds).
///
/// Targets are detected from the project's own files; each names the host it needs (any Linux,
/// macOS, Windows), the tools that must run there, the command, and where its artifacts appear.
/// Nothing here decides *where* a build runs: that is [BuildPlanner]'s job, from probe results.
library;

/// Operating system a build host must run.
enum HostOs { any, linux, macos, windows }

/// A tool a target needs, probed by running it (see capability.dart).
class ToolReq {
  final String id; // key in the probe results
  final String label;
  const ToolReq(this.id, this.label);
}

class BuildTarget {
  final String id; // e.g. flutter-apk
  final String label;
  final String project; // project type shown to the user
  final HostOs os;
  final List<ToolReq> tools;
  final String command; // POSIX sh, run in the project directory
  /// Artifact paths relative to the project (shell globs, no `..`).
  final List<String> artifacts;
  /// Expected artifact kind, for structure checks: apk, aab, elf, dir, file.
  final String kind;
  /// Android SDK needed (checked through ANDROID_HOME / ANDROID_SDK_ROOT on the host).
  final bool androidSdk;
  const BuildTarget({
    required this.id,
    required this.label,
    required this.project,
    required this.os,
    required this.tools,
    required this.command,
    required this.artifacts,
    required this.kind,
    this.androidSdk = false,
  });
}

const _flutter = ToolReq('flutter', 'Flutter SDK');
const _java = ToolReq('java', 'JDK');
const _node = ToolReq('node', 'Node.js');
const _npm = ToolReq('npm', 'npm');
const _cc = ToolReq('cc', 'C compiler');
const _cmake = ToolReq('cmake', 'CMake');
const _cargo = ToolReq('cargo', 'Rust (cargo)');
const _go = ToolReq('go', 'Go');
const _xcode = ToolReq('xcodebuild', 'Xcode');

/// Every tool any target may need: the probe script checks exactly these.
const allTools = [_flutter, _java, _node, _npm, _cc, _cmake, _cargo, _go, _xcode];

/// A Flutter project without the target's platform folder (the IDE's template has only lib/ and
/// pubspec.yaml) gets it generated in the build host's copy by `flutter create --platforms`, so
/// the build works without changing the project on the phone.
///
/// Targets for a project, from its root file names and a reader for small marker files.
List<BuildTarget> detectTargets(Set<String> rootNames, String Function(String name) read) {
  final out = <BuildTarget>[];
  String safeRead(String n) {
    try {
      return read(n);
    } catch (_) {
      return '';
    }
  }

  if (rootNames.contains('pubspec.yaml') && safeRead('pubspec.yaml').contains('sdk: flutter')) {
    out.addAll(const [
      BuildTarget(id: 'flutter-apk', label: 'Android APK (debug)', project: 'Flutter', os: HostOs.any, tools: [_flutter, _java],
          command: '{ [ -d android ] || flutter create --platforms=android . ; } && flutter build apk --debug', artifacts: ['build/app/outputs/flutter-apk/app-debug.apk'], kind: 'apk', androidSdk: true),
      BuildTarget(id: 'flutter-apk-release', label: 'Android APK (release)', project: 'Flutter', os: HostOs.any, tools: [_flutter, _java],
          command: '{ [ -d android ] || flutter create --platforms=android . ; } && flutter build apk --release', artifacts: ['build/app/outputs/flutter-apk/app-release.apk'], kind: 'apk', androidSdk: true),
      BuildTarget(id: 'flutter-aab', label: 'Android App Bundle (Play)', project: 'Flutter', os: HostOs.any, tools: [_flutter, _java],
          command: '{ [ -d android ] || flutter create --platforms=android . ; } && flutter build appbundle --release', artifacts: ['build/app/outputs/bundle/release/app-release.aab'], kind: 'aab', androidSdk: true),
      BuildTarget(id: 'flutter-web', label: 'Web', project: 'Flutter', os: HostOs.any, tools: [_flutter],
          command: '{ [ -d web ] || flutter create --platforms=web . ; } && flutter build web --release', artifacts: ['build/web'], kind: 'dir'),
      BuildTarget(id: 'flutter-linux', label: 'Linux desktop', project: 'Flutter', os: HostOs.linux, tools: [_flutter, _cc, _cmake],
          command: '{ [ -d linux ] || flutter create --platforms=linux . ; } && flutter build linux --release', artifacts: ['build/linux/*/release/bundle'], kind: 'dir'),
      BuildTarget(id: 'flutter-ios', label: 'iOS (no codesign)', project: 'Flutter', os: HostOs.macos, tools: [_flutter, _xcode],
          command: '{ [ -d ios ] || flutter create --platforms=ios . ; } && flutter build ios --release --no-codesign', artifacts: ['build/ios/iphoneos/Runner.app'], kind: 'dir'),
      BuildTarget(id: 'flutter-macos', label: 'macOS desktop', project: 'Flutter', os: HostOs.macos, tools: [_flutter, _xcode],
          command: '{ [ -d macos ] || flutter create --platforms=macos . ; } && flutter build macos --release', artifacts: ['build/macos/Build/Products/Release'], kind: 'dir'),
      BuildTarget(id: 'flutter-windows', label: 'Windows desktop', project: 'Flutter', os: HostOs.windows, tools: [_flutter],
          command: '{ [ -d windows ] || flutter create --platforms=windows . ; } && flutter build windows --release', artifacts: ['build/windows/x64/runner/Release'], kind: 'dir'),
    ]);
  } else if (rootNames.contains('settings.gradle') || rootNames.contains('settings.gradle.kts') ||
      ((rootNames.contains('build.gradle') || rootNames.contains('build.gradle.kts')) && rootNames.contains('app'))) {
    out.add(const BuildTarget(id: 'android-apk', label: 'Android APK (debug)', project: 'Android (Gradle)', os: HostOs.any, tools: [_java],
        command: 'if [ -x ./gradlew ]; then ./gradlew assembleDebug; else gradle assembleDebug; fi',
        artifacts: ['app/build/outputs/apk/debug/*.apk'], kind: 'apk', androidSdk: true));
  }
  if (rootNames.contains('package.json') && RegExp(r'"build"\s*:').hasMatch(safeRead('package.json'))) {
    out.add(const BuildTarget(id: 'web-npm', label: 'Web (npm run build)', project: 'Web (Node)', os: HostOs.any, tools: [_node, _npm],
        command: 'npm install --no-audit --no-fund && npm run build', artifacts: ['dist', 'build'], kind: 'dir'));
  }
  if (rootNames.contains('CMakeLists.txt')) {
    out.add(const BuildTarget(id: 'cmake', label: 'Native (CMake)', project: 'C/C++', os: HostOs.any, tools: [_cc, _cmake],
        command: 'cmake -S . -B build -DCMAKE_BUILD_TYPE=Release && cmake --build build -j2', artifacts: ['build'], kind: 'dir'));
  }
  if (rootNames.contains('Cargo.toml')) {
    out.add(const BuildTarget(id: 'cargo', label: 'Rust (release)', project: 'Rust', os: HostOs.any, tools: [_cargo],
        command: 'cargo build --release', artifacts: ['target/release'], kind: 'dir'));
  }
  if (rootNames.contains('go.mod')) {
    out.add(const BuildTarget(id: 'go', label: 'Go binary', project: 'Go', os: HostOs.any, tools: [_go],
        command: 'mkdir -p bin && go build -o bin/ ./...', artifacts: ['bin'], kind: 'dir'));
  }
  return out;
}

/// The build target an IDE task runs, if the task is one (same command, or the same build verb).
BuildTarget? matchBuildTarget(String command, List<BuildTarget> targets) {
  final c = command.trim();
  for (final t in targets) {
    if (t.command == c || t.command.endsWith('&& $c')) return t;
  }
  const verbs = {
    'assembleDebug': 'android-apk',
    'npm run build': 'web-npm',
    'cmake --build': 'cmake',
    'cargo build --release': 'cargo',
    'go build': 'go',
  };
  for (final e in verbs.entries) {
    if (c.contains(e.key)) {
      for (final t in targets) {
        if (t.id == e.value) return t;
      }
    }
  }
  return null;
}
