import 'learning_path.dart';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;

import '../linuxenv/linux_env.dart';
import 'progress.dart';

/// One lab of the catalogue (assets/mobsec/labs.json, written by labs/build_labs.py).
class Lab {
  final Map<String, dynamic> j;
  Lab(this.j);
  String get id => j['id'] as String;
  String title(String lang) => (j['title'] as Map)[lang] as String? ?? (j['title'] as Map)['en'] as String;
  String objective(String lang) => (j['objective'] as Map)[lang] as String? ?? '';
  List<String> steps(String lang) => ((j['steps'] as Map?)?[lang] as List? ?? const []).cast<String>();
  List<String> hints(String lang) => ((j['hints'] as Map?)?[lang] as List? ?? const []).cast<String>();
  /// The complete explanation (labs added from the evolution work have one), or ''.
  String solution(String lang) => (j['solution'] as Map?)?[lang] as String? ?? '';
  String get mode => j['mode'] as String;
  int get level => j['level'] as int;
  int get port => (j['port'] as int?) ?? 0;
  int get minutes => j['minutes'] as int;
  List<String> get skills => (j['skills'] as List).cast<String>();
  List<String> get tools => (j['tools'] as List).cast<String>();
  double get sizeKb => (j['size_kb'] as num).toDouble();
  bool get hasService => port > 0 || j['service'] == true;

  // ---- Unguided cases (labs/cases.py) ----
  // A case hides its classification until solved: a neutral code and scenario title, a brief,
  // and its own folder, /root/cases/<code>. Skills and domains stay internal (tracking, path).
  Map<String, dynamic>? get _case => j['case'] as Map<String, dynamic>?;
  bool get isCase => _case != null;
  bool get mixed => j['mixed'] == true;
  /// A professional simulation: an unknown event, several sources, deliverables.
  bool get simulation => j['simulation'] == true;
  /// How the lab runs: a real local service, synthetic data analysed in Linux, or local files.
  String get environment => hasService ? 'service' : (j['env'] as String? ?? 'files');
  String get code => _case?['code'] as String? ?? id;
  String caseTitle(String lang) => (_case?['title'] as Map?)?[lang] as String? ?? title(lang);
  String brief(String lang) => (_case?['brief'] as Map?)?[lang] as String? ?? objective(lang);
  List<String> get domains => ((_case?['domains'] as List?) ?? skills).cast<String>();
  /// Where the lab lives inside Linux.
  String get dir => isCase ? '/root/cases/$code' : '/root/labs/$id';
  Map<String, dynamic> get debrief => (j['debrief'] as Map<String, dynamic>?) ?? const {};
  List<Map<String, dynamic>> get assess => ((j['assess'] as List?) ?? const []).cast<Map<String, dynamic>>();
  /// Checkpoints of a mixed investigation: {id, q: {en, fr}, answers_sha256: [...]}.
  List<Map<String, dynamic>> get stages => ((j['stages'] as List?) ?? const []).cast<Map<String, dynamic>>();
  bool checkStage(Map<String, dynamic> s, String answer) =>
      (s['answers_sha256'] as List).contains(sha256.convert(utf8.encode(answer.trim().toLowerCase())).toString());
}

/// Display order: by level, then by id, or by neutral code for a case (so cases of one family
/// are not listed side by side).
List<Lab> sortedForDisplay(List<Lab> labs) => [...labs]
  ..sort((a, b) => a.level != b.level ? a.level - b.level : (a.isCase ? a.code : a.id).compareTo(b.isCase ? b.code : b.id));

/// What a learner may see of a lab: a case stays neutral until it is solved.
bool concealed(Lab l) => l.isCase && !Progress.instance.solvedAt.containsKey(l.id);
String shownTitle(Lab l, String lang) => concealed(l) ? '${l.code} · ${l.caseTitle(lang)}' : l.title(lang);
String shownId(Lab l) => concealed(l) ? l.code : l.id;

/// Installs labs into the built-in Linux (`/root/labs/<id>`, cases in `/root/cases/<code>`), starts their local services, resets
/// them, and checks flags. Everything is offline: archives are app assets, checked by SHA-256.
class LabManager extends ChangeNotifier {
  LabManager._();
  static final instance = LabManager._();

  List<Lab> labs = [];
  String? running; // lab id whose service is running
  /// The lab whose page the learner opened last: the coach knows it even before Start.
  String? viewing;

  Future<void> load() async {
    if (labs.isNotEmpty) return;
    final j = jsonDecode(await rootBundle.loadString('assets/mobsec/labs.json')) as Map<String, dynamic>;
    labs = sortedForDisplay([for (final l in j['labs'] as List) Lab(l as Map<String, dynamic>)]);
    Progress.instance.catalogue = [for (final l in labs) (l.id, l.title('en'), l.skills, l.level)];
    Progress.instance.cases = {for (final l in labs) if (l.isCase) l.id: l.mixed};
    Progress.instance.stageCount = {for (final l in labs) if (l.stages.isNotEmpty) l.id: l.stages.length};
    Progress.instance.titleOf = (id) => byId(id) == null ? id : shownTitle(byId(id)!, 'en');
    Progress.instance.path = LearningPath.fromJson(await rootBundle.loadString('assets/mobsec/curriculum.json'));
    _forgetOldCaseFolders();
    // The Labs tab may already be on screen, empty: it rebuilds only when told.
    notifyListeners();
    Progress.instance.notifyListeners();
  }

  Lab? byId(String id) => labs.where((l) => l.id == id).firstOrNull;

  /// Before 1.1, unguided labs were installed as `/root/labs/<id>`, a name that gives their
  /// category away. Remove those folders; the case installs again under its code when used.
  void _forgetOldCaseFolders() {
    if (!LinuxEnv.instance.isReady) return;
    for (final l in labs.where((l) => l.isCase)) {
      final old = Directory(p.join(LinuxEnv.instance.rootfs, 'root', 'labs', l.id));
      try {
        if (old.existsSync()) old.deleteSync(recursive: true);
      } catch (_) {}
    }
  }

  bool installed(Lab l) => Directory(p.join(LinuxEnv.instance.rootfs, l.dir.substring(1))).existsSync() && !stale(l);

  /// An installed copy from an older archive: its marker names another archive, or (installs made
  /// before markers existed) the lab says its old copies must be replaced, e.g. after a flag change.
  bool stale(Lab l) {
    final dir = p.join(LinuxEnv.instance.rootfs, l.dir.substring(1));
    if (!Directory(dir).existsSync()) return false;
    final marker = File(p.join(dir, '.archive_sha256'));
    if (marker.existsSync()) return marker.readAsStringSync().trim() != l.j['archive_sha256'];
    return l.j['reinstall_if_unmarked'] == true;
  }

  /// Copies the archive into Linux, checks its SHA-256, extracts it, applies the lab's
  /// permissions. Also used to reset a lab: the folder is replaced by the original.
  Future<void> install(Lab l) async {
    final env = LinuxEnv.instance;
    if (!env.isReady) throw StateError('Linux is not installed yet');
    _forgetOldCaseFolders(); // Linux may not have been ready when the catalogue loaded
    await stop(l);
    final data = (await rootBundle.load('assets/mobsec/${l.j['archive']}')).buffer.asUint8List();
    final digest = sha256.convert(data).toString();
    if (digest != l.j['archive_sha256']) throw StateError('lab archive ${l.id} is damaged');
    final tmp = File(p.join(env.rootfs, 'tmp', '${l.code}.tar.gz'));
    await tmp.parent.create(recursive: true);
    await tmp.writeAsBytes(data);
    String cmd;
    if (l.isCase) {
      // The archive's top folder is the lab id: unpack aside, move it to the neutral name, and
      // point its start script there. An older install under /root/labs/<id> is removed.
      final x = '/tmp/x-${l.code}';
      cmd = 'mkdir -p /root/cases && rm -rf /root/cases/${l.code} /root/labs/${l.id} $x && mkdir -p $x'
          ' && tar xzf /tmp/${l.code}.tar.gz -C $x && mv $x/${l.id} ${l.dir} && rm -rf $x /tmp/${l.code}.tar.gz'
          ' && { [ ! -f ${l.dir}/start.sh ] || sed -i "s#/root/labs/${l.id}#${l.dir}#g" ${l.dir}/start.sh; }';
    } else {
      cmd = 'mkdir -p /root/labs && rm -rf /root/labs/${l.id} && tar xzf /tmp/${l.code}.tar.gz -C /root/labs && rm /tmp/${l.code}.tar.gz';
    }
    for (final perm in (l.j['perms'] as List? ?? [])) {
      cmd += ' && chmod ${perm[1]} ${l.dir}/files/${perm[0]}';
    }
    cmd += ' && echo ${l.j['archive_sha256']} > ${l.dir}/.archive_sha256';
    final r = await env.run(cmd);
    if (r.exitCode != 0) throw StateError('install ${l.id}: ${r.stderr}');
    notifyListeners();
  }

  /// Starts the lab's services on 127.0.0.1 (installing the lab first if needed).
  Future<String> start(Lab l) async {
    if (!installed(l)) await install(l);
    Progress.instance.currentLab = CurrentLab(l.id, shownTitle(l, 'en'), 'running', l.port, l.mode);
    if (!l.hasService) {
      running = l.id;
      notifyListeners();
      return '';
    }
    // A service outlives the app's call (see below): stop the previous one first, or a second
    // Start would overwrite server.pid and leave the first server running, unreachable by stop.
    await LinuxEnv.instance.run('[ -f ${l.dir}/server.pid ] && kill \$(cat ${l.dir}/server.pid) 2>/dev/null; rm -f ${l.dir}/server.pid; true');
    // spawn, not run: run's proot kills the background server as soon as start.sh returns.
    await LinuxEnv.instance.spawn('sh ${l.dir}/start.sh');
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    final r = await LinuxEnv.instance.run('cat ${l.dir}/server.log');
    running = l.id;
    notifyListeners();
    return '${r.stdout}${r.stderr}';
  }

  Future<void> stop(Lab l) async {
    if (LinuxEnv.instance.isReady && l.hasService) {
      await LinuxEnv.instance.run('[ -f ${l.dir}/server.pid ] && kill \$(cat ${l.dir}/server.pid) 2>/dev/null; true');
    }
    if (running == l.id) running = null;
    if (Progress.instance.currentLab?.id == l.id) {
      Progress.instance.currentLab = CurrentLab(l.id, shownTitle(l, 'en'), 'stopped', l.port, l.mode);
    }
    notifyListeners();
  }

  Future<void> reset(Lab l) async {
    await install(l);
    if (l.hasService) await start(l);
  }

  /// Checks a flag offline against the stored SHA-256 (exact match after trimming spaces).
  bool checkFlag(Lab l, String flag) => sha256.convert(utf8.encode(flag.trim())).toString() == l.j['flag_sha256'];
}
