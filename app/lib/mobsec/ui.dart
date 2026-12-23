import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:xterm/xterm.dart';

import '../l10n.dart';
import '../linuxenv/linux_env.dart';
import '../run/runner.dart';
import '../run/terminal_session.dart';
import '../ui/ai_tutor_settings_screen.dart';
import '../ui/home_screen.dart';
import '../ui/linux_env_screen.dart';
import '../ui/theme/ide_theme.dart';
import '../ui/workbench/bottom_panel.dart' show ideTerminalTheme;
import 'ai_tutor/settings_store.dart';
import 'ai_tutor/models.dart';
import 'case_ui.dart';
import 'coach_presentation.dart';
import 'coach_service.dart';
import 'labs.dart';
import 'lessons.dart';
import 'path_ui.dart';
import 'progress.dart';
import 'receipt.dart';
import 'roadmap_ui.dart';
import 'toolbox.dart';

String get _lang => appLanguage.value == 'fr' ? 'fr' : 'en';

/// MOBSEC's colours: MobCode's dark panels, with a signal green of its own.
class Ms {
  static const green = Color(0xFF3DDC97);
  static const greenSoft = Color(0xFF1F3A30);
  static Color mode(String m) => m == 'guided' ? Ide.success : (m == 'semi-guided' ? Ide.warning : Ide.error);
  static String modeName(String m) => switch (m) {
    'guided' => tr('Guided', 'Guidé'),
    'semi-guided' => tr('Semi-guided', 'Semi-guidé'),
    _ => tr('Unguided', 'Libre'),
  };
}

/// The app shell: no account, no gate. Every tab works offline.
class MobsecShell extends StatefulWidget {
  const MobsecShell({super.key});
  @override
  State<MobsecShell> createState() => _MobsecShellState();
}

class _MobsecShellState extends State<MobsecShell> {
  int tab = 0;

  @override
  void initState() {
    super.initState();
    Future.wait([LabManager.instance.load(), Toolbox.instance.load(), Progress.instance.load()]).then((_) {
      if (mounted) setState(() {});
    });
    CoachService.instance.init();
  }

  void go(int t) => setState(() => tab = t);

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeTab(go: go),
      const LearnTab(),
      const LabsTab(),
      const CoachTab(),
      const HomeScreen(), // MobCode workstation: editor, terminal, files
      const ProfileTab(),
    ];
    return Scaffold(
      backgroundColor: Ide.editor,
      body: SafeArea(
        child: IndexedStack(index: tab, children: pages),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: go,
        backgroundColor: Ide.panel,
        indicatorColor: Ms.greenSoft,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          NavigationDestination(icon: const Icon(Icons.home_outlined), label: tr('Home', 'Accueil')),
          NavigationDestination(icon: const Icon(Icons.route_outlined), label: tr('Learn', 'Apprendre')),
          NavigationDestination(icon: const Icon(Icons.flag_outlined), label: 'Labs'),
          NavigationDestination(icon: const Icon(Icons.psychology_outlined), label: 'Coach'),
          const NavigationDestination(icon: Icon(Icons.terminal), label: 'Linux'),
          NavigationDestination(icon: const Icon(Icons.person_outline), label: tr('Profile', 'Profil')),
        ],
      ),
    );
  }
}

Widget _card({required Widget child, VoidCallback? onTap, Color? border}) => Card(
  color: Ide.panel,
  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(10),
    side: BorderSide(color: border ?? Ide.divider),
  ),
  child: InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: Padding(padding: const EdgeInsets.all(14), child: child),
  ),
);

Widget _chip(String text, Color c) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
  decoration: BoxDecoration(
    color: c.withValues(alpha: 0.15),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: c.withValues(alpha: 0.6)),
  ),
  child: Text(
    text,
    style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w600),
  ),
);

// ---- Home ------------------------------------------------------------------------------------------

class HomeTab extends StatelessWidget {
  final void Function(int) go;
  const HomeTab({super.key, required this.go});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Progress.instance, LinuxEnv.instance, LabManager.instance]),
      builder: (context, _) {
        final s = Progress.instance.summary();
        final step = Progress.instance.nextStep();
        final next = LabManager.instance.byId(step?.labId ?? (step == null ? s.nextId : ''));
        final nextLesson = step?.lessonId == null ? null : lessons.where((l) => l.id == step!.lessonId).firstOrNull;
        final env = LinuxEnv.instance;
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  const Icon(Icons.shield_moon_outlined, color: Ms.green, size: 30),
                  const SizedBox(width: 10),
                  const Text(
                    'MOBSEC',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 2, color: Ide.text),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                tr(
                  'Learn cybersecurity on your phone. Offline, no account.',
                  'Apprends la cybersécurité sur ton téléphone. Hors ligne, sans compte.',
                ),
                style: const TextStyle(color: Ide.textMuted),
              ),
            ),
            const SizedBox(height: 8),
            if (!env.isReady)
              _card(
                border: Ide.warning,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LinuxEnvScreen())),
                child: Row(
                  children: [
                    const Icon(Icons.download_outlined, color: Ide.warning),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        LinuxEnv.instance.bundled
                            ? tr(
                                'Set up your Linux (Alpine and the lab tools are included: no internet needed). Labs run inside it.',
                                'Installe ton Linux (Alpine et les outils des labs sont inclus : sans internet). Les labs tournent dedans.',
                              )
                            : tr(
                                'Set up your Linux (Alpine, about 4 MB download, once). Labs run inside it.',
                                'Installe ton Linux (Alpine, environ 4 Mo à télécharger, une fois). Les labs tournent dedans.',
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            // A new learner: offer the placement test before the first recommendation.
            if (Progress.instance.placement == null &&
                Progress.instance.solvedAt.isEmpty &&
                Progress.instance.lessons.isEmpty)
              _card(
                border: Ide.info,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PlacementScreen())),
                child: Row(
                  children: [
                    const Icon(Icons.quiz_outlined, color: Ide.info),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        tr(
                          'Already know some security? Take the 5-minute placement test to skip what you know.',
                          'Tu connais déjà un peu la sécurité ? Passe le test de 5 minutes pour sauter ce que tu sais.',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (next != null || nextLesson != null)
              _card(
                border: Ms.green,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => nextLesson != null ? LessonScreen(lesson: nextLesson) : LabScreen(lab: next!),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(switch (step?.kind) {
                      'review' => tr('NEXT FOR YOU · REVIEW', 'POUR TOI ENSUITE · RÉVISION'),
                      'remedial' => tr('NEXT FOR YOU · BACK TO BASICS', 'POUR TOI ENSUITE · RETOUR AUX BASES'),
                      _ => tr('NEXT FOR YOU', 'POUR TOI ENSUITE'),
                    }, style: Ide.label),
                    const SizedBox(height: 6),
                    Text(
                      nextLesson != null ? nextLesson.title[_lang]! : shownTitle(next!, _lang),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      step?.reason[_lang] ??
                          tr(
                            'Chosen from your skills: ${s.weakest} needs the most practice.',
                            'Choisi d\'après tes compétences : ${s.weakest} demande le plus d\'entraînement.',
                          ),
                      style: const TextStyle(color: Ide.textMuted),
                    ),
                  ],
                ),
              ),
            _card(
              onTap: () => go(3),
              child: Row(
                children: [
                  const Icon(Icons.psychology_outlined, color: Ms.green),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tr(
                        'Ask the coach: commands, errors, tools. It runs on your phone.',
                        'Demande au coach : commandes, erreurs, outils. Il tourne sur ton téléphone.',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _card(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _stat('${Progress.instance.solvedAt.length}', tr('labs solved', 'labs résolus')),
                  _stat('${Progress.instance.lessons.length}', tr('lessons', 'leçons')),
                  _stat('${Progress.instance.achievements.length}', tr('achievements', 'succès')),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _stat(String n, String label) => Column(
    children: [
      Text(
        n,
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Ms.green),
      ),
      Text(label, style: const TextStyle(color: Ide.textMuted, fontSize: 12)),
    ],
  );
}

// ---- Learn -----------------------------------------------------------------------------------------

const _levels = [
  ('Absolute beginner', 'Grand débutant'),
  ('Linux and networking', 'Linux et réseau'),
  ('Programming and security basics', 'Programmation et bases de la sécurité'),
  ('Web security', 'Sécurité web'),
  ('Network security', 'Sécurité réseau'),
  ('System security', 'Sécurité système'),
  ('Forensics and SOC', 'Investigation et SOC'),
  ('Advanced', 'Avancé'),
];

class LearnTab extends StatelessWidget {
  const LearnTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Progress.instance,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          _card(
            border: Ms.green,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RoadmapScreen())),
            child: Row(
              children: [
                const Icon(Icons.map_outlined, color: Ms.green),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tr(
                      'Your roadmap: foundations → mixed practice → specializations',
                      'Ta feuille de route : fondamentaux → pratique mixte → spécialisations',
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
          _card(
            border: Ms.green,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PathScreen())),
            child: Row(
              children: [
                const Icon(Icons.route_outlined, color: Ms.green),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tr(
                      'Your path: what you know, what to do next, and why',
                      'Ton parcours : ce que tu sais, la suite, et pourquoi',
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
          for (var lv = 0; lv < _levels.length; lv++) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Text(
                '${tr('LEVEL', 'NIVEAU')} $lv · ${tr(_levels[lv].$1, _levels[lv].$2).toUpperCase()}',
                style: Ide.label,
              ),
            ),
            for (final l in lessons.where((l) => l.level == lv))
              _card(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LessonScreen(lesson: l))),
                child: Row(
                  children: [
                    Icon(
                      Progress.instance.lessons.contains(l.id) ? Icons.check_circle : Icons.menu_book_outlined,
                      color: Progress.instance.lessons.contains(l.id) ? Ms.green : Ide.textMuted,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(l.title[_lang]!, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    _chip(tr('Lesson', 'Leçon'), Ide.info),
                  ],
                ),
              ),
            for (final lab in LabManager.instance.labs.where((x) => x.level == lv))
              _card(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LabScreen(lab: lab))),
                child: Row(
                  children: [
                    Icon(
                      Progress.instance.solvedAt.containsKey(lab.id) ? Icons.flag : Icons.flag_outlined,
                      color: Progress.instance.solvedAt.containsKey(lab.id) ? Ms.green : Ide.textMuted,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(shownTitle(lab, _lang), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    _chip(Ms.modeName(lab.mode), Ms.mode(lab.mode)),
                  ],
                ),
              ),
            if (!lessons.any((l) => l.level == lv) && !LabManager.instance.labs.any((x) => x.level == lv))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(
                  tr('Coming in a lab pack.', 'Arrive dans un pack de labs.'),
                  style: const TextStyle(color: Ide.textFaint),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class LessonScreen extends StatefulWidget {
  final Lesson lesson;
  const LessonScreen({super.key, required this.lesson});
  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  int? picked;

  @override
  Widget build(BuildContext context) {
    final l = widget.lesson;
    final q = l.quiz[_lang]!;
    final lab = practiseLab(l.lab);
    return Scaffold(
      backgroundColor: Ide.editor,
      appBar: AppBar(title: Text(l.title[_lang]!), backgroundColor: Ide.panel),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).padding.bottom + 24),
        children: [
          if (l.builds.isNotEmpty) ...[
            Text(
              tr('Builds on: ', 'S\'appuie sur : ') +
                  [for (final b in l.builds) lessons.where((x) => x.id == b).firstOrNull?.title[_lang] ?? b].join(', '),
              style: const TextStyle(color: Ide.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 8),
          ],
          if ((l.objectives[_lang] ?? const []).isNotEmpty) ...[
            Text(tr('YOU WILL BE ABLE TO', 'TU SAURAS'), style: Ide.label),
            for (final o in l.objectives[_lang]!) Text('• $o', style: const TextStyle(height: 1.4)),
            const SizedBox(height: 12),
          ],
          Text(l.intro[_lang]!, style: const TextStyle(fontSize: 15, height: 1.5)),
          const SizedBox(height: 16),
          Text(tr('COMMANDS', 'COMMANDES'), style: Ide.label),
          for (final (c, what) in l.commands[_lang]!)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                c,
                style: const TextStyle(fontFamily: Ide.codeFont, color: Ms.green),
              ),
              subtitle: Text(what),
              trailing: IconButton(
                icon: const Icon(Icons.copy, size: 18),
                onPressed: () => Clipboard.setData(ClipboardData(text: c)),
              ),
            ),
          if ((l.mistakes[_lang] ?? const []).isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(tr('COMMON MISTAKES', 'ERREURS FRÉQUENTES'), style: Ide.label),
            for (final m in l.mistakes[_lang]!) Text('• $m', style: const TextStyle(height: 1.4, color: Ide.warning)),
          ],
          const SizedBox(height: 12),
          Text(tr('CHECK YOURSELF', 'VÉRIFIE-TOI'), style: Ide.label),
          const SizedBox(height: 6),
          Text(q.q, style: const TextStyle(fontWeight: FontWeight.w600)),
          for (var i = 0; i < q.options.length; i++)
            ListTile(
              leading: Icon(
                picked == i ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                color: picked == i ? Ms.green : Ide.textMuted,
              ),
              title: Text(q.options[i]),
              onTap: () {
                setState(() => picked = i);
                if (i == q.answer) Progress.instance.lessonRead(l.id);
              },
            ),
          if (picked != null)
            Text(
              picked == q.answer ? '✓ ${q.why}' : tr('Not quite. Try again.', 'Pas tout à fait. Réessaie.'),
              style: TextStyle(color: picked == q.answer ? Ms.green : Ide.warning),
            ),
          const SizedBox(height: 16),
          if (lab != null)
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Ms.green, foregroundColor: Colors.black),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LabScreen(lab: lab))),
              icon: const Icon(Icons.flag),
              label: Text(tr('Practise: ${lab.title('en')}', 'S\'entraîner : ${lab.title('fr')}')),
            ),
        ],
      ),
    );
  }
}

// ---- Labs ------------------------------------------------------------------------------------------

class LabsTab extends StatelessWidget {
  const LabsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([LabManager.instance, Progress.instance]),
      builder: (context, _) => ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              tr(
                'Every lab runs on your phone, on 127.0.0.1. No internet needed.',
                'Chaque lab tourne sur ton téléphone, sur 127.0.0.1. Pas besoin d\'internet.',
              ),
              style: const TextStyle(color: Ide.textMuted),
            ),
          ),
          const _InstallAllLabs(),
          for (final lab in LabManager.instance.labs)
            _card(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LabScreen(lab: lab))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          shownTitle(lab, _lang),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (Progress.instance.solvedAt.containsKey(lab.id)) const Icon(Icons.flag, color: Ms.green),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _chip(
                        lab.simulation
                            ? tr('Professional simulation', 'Simulation professionnelle')
                            : Ms.modeName(lab.mode),
                        Ms.mode(lab.mode),
                      ),
                      _chip('${tr('level', 'niveau')} ${lab.level}', Ide.info),
                      if (lab.stages.isNotEmpty)
                        _chip(tr('${lab.stages.length} checkpoints', '${lab.stages.length} étapes'), Ide.info),
                      _chip('~${lab.minutes} min', Ide.textMuted),
                      _chip('${lab.sizeKb} KB', Ide.textMuted),
                      if (LabManager.instance.running == lab.id) _chip(tr('running', 'en marche'), Ms.green),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class LabScreen extends StatefulWidget {
  final Lab lab;
  const LabScreen({super.key, required this.lab});
  @override
  State<LabScreen> createState() => _LabScreenState();
}

class _LabScreenState extends State<LabScreen> {
  final flag = TextEditingController();
  int hintsShown = 0;
  String? message, log;
  bool working = false;

  @override
  void initState() {
    super.initState();
    LabManager.instance.viewing = widget.lab.id;
  }

  Future<void> _do(Future<void> Function() f) async {
    setState(() => working = true);
    try {
      await f();
    } catch (e) {
      message = '$e';
    }
    if (mounted) setState(() => working = false);
  }

  Future<void> _check() async {
    final lab = widget.lab;
    // An empty box is not an attempt: it must not count as a wrong flag.
    if (flag.text.trim().isEmpty) {
      setState(() => message = tr('Paste the flag first.', 'Colle d\'abord le drapeau.'));
      return;
    }
    if (LabManager.instance.checkFlag(lab, flag.text)) {
      final newly = await Progress.instance.solved(lab.id, lab.skills, mode: lab.mode);
      final names = achievementNames();
      message =
          tr('Correct! Lab solved.', 'Correct ! Lab résolu.') +
          (newly.isEmpty ? '' : '  🏅 ${newly.map((a) => names[a] ?? a).join(', ')}');
      // An unguided case: the questions come before the debrief, once.
      if (lab.isCase && !Progress.instance.reflections.containsKey(lab.id) && mounted) {
        setState(() {});
        await Navigator.push(context, MaterialPageRoute(builder: (_) => ReflectionScreen(lab: lab)));
      }
    } else {
      await Progress.instance.wrongFlag(lab.id, lab.skills);
      message = tr(
        'Incorrect flag. Flags look like MOBSEC{...}.',
        'Drapeau incorrect. Les drapeaux ont la forme MOBSEC{...}.',
      );
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final lab = widget.lab;
    final mgr = LabManager.instance;
    final steps = lab.steps(_lang), hints = lab.hints(_lang);
    return Scaffold(
      backgroundColor: Ide.editor,
      appBar: AppBar(title: Text(shownTitle(lab, _lang)), backgroundColor: Ide.panel),
      body: ListenableBuilder(
        listenable: Listenable.merge([mgr, LinuxEnv.instance]),
        builder: (context, _) => ListView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).padding.bottom + 24),
          children: [
            Wrap(
              spacing: 6,
              children: [
                _chip(
                  lab.simulation ? tr('Professional simulation', 'Simulation professionnelle') : Ms.modeName(lab.mode),
                  Ms.mode(lab.mode),
                ),
                // A case shows no skill, domain or tool before it is solved.
                if (!concealed(lab))
                  for (final s in lab.skills) _chip(s, Ide.info),
                if (lab.port > 0) _chip('127.0.0.1:${lab.port}', Ide.textMuted),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              lab.isCase ? lab.brief(_lang) : lab.objective(_lang),
              style: const TextStyle(fontSize: 15, height: 1.5),
            ),
            const SizedBox(height: 6),
            Text(
              tr('Files: ${lab.dir}/files', 'Fichiers : ${lab.dir}/files'),
              style: const TextStyle(fontFamily: Ide.codeFont, color: Ide.textMuted, fontSize: 12),
            ),
            // What kind of execution this is, stated plainly (never a claim of a real-world assessment).
            Text(switch (lab.environment) {
              'service' => tr(
                'Runs for real: a local service on 127.0.0.1, on this phone only.',
                'Exécution réelle : un service local sur 127.0.0.1, sur ce téléphone seulement.',
              ),
              'synthetic' => tr(
                'Synthetic data: generated logs analysed in the app\'s Linux. Not a live system.',
                'Données synthétiques : journaux générés analysés dans le Linux de l\'app. Pas un système réel.',
              ),
              _ => tr(
                'Local files, analysed in the app\'s Linux.',
                'Fichiers locaux, analysés dans le Linux de l\'app.',
              ),
            }, style: const TextStyle(color: Ide.textFaint, fontSize: 11)),
            if (!concealed(lab)) _TrackContext(lab: lab),
            if (lab.tools.isNotEmpty && !concealed(lab)) _LabTools(lab: lab),
            if (lab.isCase && Progress.instance.solvedAt.containsKey(lab.id))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FilledButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Progress.instance.reflections.containsKey(lab.id)
                          ? DebriefScreen(lab: lab)
                          : ReflectionScreen(lab: lab),
                    ),
                  ),
                  icon: const Icon(Icons.fact_check_outlined),
                  label: Text(
                    Progress.instance.reflections.containsKey(lab.id)
                        ? tr('Debrief', 'Bilan')
                        : tr(
                            'Answer 5 questions to unlock the debrief',
                            'Réponds à 5 questions pour débloquer le bilan',
                          ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            if (!LinuxEnv.instance.isReady)
              Text(
                tr('Set up Linux from Home first.', 'Installe d\'abord Linux depuis l\'accueil.'),
                style: const TextStyle(color: Ide.warning),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  // One button: Start when the lab is stopped, Stop while it runs (its service is killed).
                  if (mgr.running == lab.id)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Ide.warning, foregroundColor: Colors.black),
                      onPressed: working
                          ? null
                          : () => _do(() async {
                              await mgr.stop(lab);
                              message = tr('Lab stopped.', 'Lab arrêté.');
                            }),
                      icon: const Icon(Icons.stop),
                      label: Text(tr('Stop', 'Arrêter')),
                    )
                  else
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Ms.green, foregroundColor: Colors.black),
                      onPressed: working ? null : () => _do(() async => log = await mgr.start(lab)),
                      icon: const Icon(Icons.play_arrow),
                      label: Text(
                        mgr.installed(lab) ? tr('Start', 'Démarrer') : tr('Install & start', 'Installer et démarrer'),
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: working || !mgr.installed(lab)
                        ? null
                        : () => Navigator.push(context, MaterialPageRoute(builder: (_) => LabTerminal(lab: lab))),
                    icon: const Icon(Icons.terminal),
                    label: Text(tr('Terminal', 'Terminal')),
                  ),
                  OutlinedButton.icon(
                    onPressed: working || !mgr.installed(lab)
                        ? null
                        : () => _do(() async {
                            await mgr.reset(lab);
                            message = tr('Lab reset to its starting state.', 'Lab remis à son état de départ.');
                          }),
                    icon: const Icon(Icons.restart_alt),
                    label: Text(tr('Reset', 'Réinitialiser')),
                  ),
                ],
              ),
            if (working)
              const Padding(
                padding: EdgeInsets.all(8),
                child: LinearProgressIndicator(color: Ms.green),
              ),
            if (steps.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(tr('STEPS', 'ÉTAPES'), style: Ide.label),
              for (var i = 0; i < steps.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text('${i + 1}. ${steps[i]}', style: const TextStyle(height: 1.4)),
                ),
            ],
            if (hints.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(tr('HINTS', 'INDICES'), style: Ide.label),
              for (var i = 0; i < hintsShown && i < hints.length; i++) Text('💡 ${hints[i]}'),
              if (hintsShown < hints.length)
                TextButton(
                  onPressed: () {
                    setState(() => hintsShown++);
                    Progress.instance.hintUsed(lab.id);
                  },
                  child: Text(tr('Show a hint', 'Voir un indice')),
                ),
            ],
            if (lab.stages.isNotEmpty) CheckpointsCard(lab: lab),
            if (lab.mode == 'unguided')
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  hints.isEmpty
                      ? tr(
                          'Unguided case: no category, no steps, no hints. Working out what the problem is, is the exercise.',
                          'Cas libre : ni catégorie, ni étapes, ni indices. Comprendre quel est le problème fait partie de l\'exercice.',
                        )
                      : tr(
                          'Unguided case: no category, no steps. Hints only if you ask; the first ones stay general.',
                          'Cas libre : ni catégorie, ni étapes. Des indices seulement si tu les demandes ; les premiers restent généraux.',
                        ),
                  style: const TextStyle(color: Ide.textMuted),
                ),
              ),
            const SizedBox(height: 20),
            Text(tr('SUBMIT THE FLAG', 'SOUMETS LE DRAPEAU'), style: Ide.label),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: flag,
                    style: const TextStyle(fontFamily: Ide.codeFont),
                    decoration: const InputDecoration(
                      hintText: 'MOBSEC{...}',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _check(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _check, child: Text(tr('Check', 'Vérifier'))),
              ],
            ),
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(message!, style: TextStyle(color: message!.startsWith('Correct') ? Ms.green : Ide.warning)),
              ),
            Text(
              tr('Checked on your phone, offline.', 'Vérifié sur ton téléphone, hors ligne.'),
              style: const TextStyle(color: Ide.textFaint, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

/// One button that unpacks every lab into the built-in Linux (they ship inside the app: no download).
class _InstallAllLabs extends StatefulWidget {
  const _InstallAllLabs();
  @override
  State<_InstallAllLabs> createState() => _InstallAllLabsState();
}

class _InstallAllLabsState extends State<_InstallAllLabs> {
  int? done;

  // Labs load after the first build, and Linux may be installed while this tab is open:
  // rebuild on both (this widget is const, so its parent's rebuilds don't reach it).
  @override
  void initState() {
    super.initState();
    LabManager.instance.addListener(_changed);
    LinuxEnv.instance.addListener(_changed);
  }

  @override
  void dispose() {
    LabManager.instance.removeListener(_changed);
    LinuxEnv.instance.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final m = LabManager.instance;
    if (m.labs.isEmpty) return const SizedBox.shrink();
    final ready = LinuxEnv.instance.isReady;
    final missing = ready ? m.labs.where((l) => !m.installed(l)).toList() : m.labs;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: !ready
          ? Text(
              tr(
                'Install Linux from the Linux tab first; then all labs install in one tap.',
                'Installe d\'abord Linux depuis l\'onglet Linux ; ensuite tous les labs s\'installent en un geste.',
              ),
              style: const TextStyle(color: Ide.warning),
            )
          : missing.isEmpty
          ? Text(
              tr('All ${m.labs.length} labs are installed.', 'Les ${m.labs.length} labs sont installés.'),
              style: const TextStyle(color: Ms.green),
            )
          : FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Ms.green, foregroundColor: Colors.black),
              onPressed: done != null
                  ? null
                  : () async {
                      setState(() => done = 0);
                      for (final l in missing) {
                        try {
                          await m.install(l);
                        } catch (_) {}
                        if (mounted) setState(() => done = done! + 1);
                      }
                      if (mounted) setState(() => done = null);
                    },
              icon: done != null
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.download),
              label: Text(
                done != null
                    ? tr('Installing… $done/${missing.length}', 'Installation… $done/${missing.length}')
                    : tr('Install all labs (${missing.length})', 'Installer tous les labs (${missing.length})'),
              ),
            ),
    );
  }
}

/// The tools a lab needs, which are missing, and one button to install them (with confirmation).
class _LabTools extends StatefulWidget {
  final Lab lab;
  const _LabTools({required this.lab});
  @override
  State<_LabTools> createState() => _LabToolsState();
}

class _LabToolsState extends State<_LabTools> {
  Set<String> installed = {};
  bool busy = false;
  String? out;

  @override
  void initState() {
    super.initState();
    Toolbox.instance.installed().then((s) => mounted ? setState(() => installed = s) : null);
  }

  @override
  Widget build(BuildContext context) {
    final missing = widget.lab.tools.where((t) => !installed.contains(t)).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [for (final t in widget.lab.tools) _chip(t, installed.contains(t) ? Ms.green : Ide.warning)],
          ),
          if (missing.isNotEmpty && LinuxEnv.instance.isReady)
            TextButton.icon(
              onPressed: busy
                  ? null
                  : () async {
                      setState(() => busy = true);
                      final (ok, o) = await Toolbox.instance.installMany(missing);
                      installed = await Toolbox.instance.installed();
                      out = ok ? tr('Tools installed and verified.', 'Outils installés et vérifiés.') : o;
                      if (mounted) setState(() => busy = false);
                    },
              icon: busy
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.download, size: 18),
              label: Text(
                tr(
                  'Install the missing tools (${missing.join(', ')})',
                  'Installer les outils manquants (${missing.join(', ')})',
                ),
              ),
            ),
          if (out != null) Text(out!, style: const TextStyle(fontSize: 12, color: Ide.textMuted)),
        ],
      ),
    );
  }
}

/// A shell in the lab's folder, in the built-in Linux (MobCode's terminal).
class LabTerminal extends StatefulWidget {
  final Lab lab;
  const LabTerminal({super.key, required this.lab});
  @override
  State<LabTerminal> createState() => _LabTerminalState();
}

class _LabTerminalState extends State<LabTerminal> {
  late final TerminalSession session;

  @override
  void initState() {
    super.initState();
    session = TerminalSession(widget.lab.code);
    final dir = p.join(LinuxEnv.instance.rootfs, widget.lab.dir.substring(1), 'files');
    try {
      session.attach(LocalProcess.start(cwd: dir));
    } catch (e) {
      session.fail(e);
    }
  }

  @override
  void dispose() {
    session.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: session.copyText()));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            session.controller.selection != null
                ? tr('Selection copied', 'Sélection copiée')
                : tr('Whole output copied', 'Toute la sortie copiée'),
          ),
          duration: const Duration(seconds: 1),
        ),
      );
    }
  }

  Future<void> _paste() async {
    final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (t != null && t.isNotEmpty) session.terminal.paste(t);
  }

  /// Keys a phone keyboard lacks or hides.
  Widget _keys() {
    Widget k(String label, String seq) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 36),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          foregroundColor: Ide.text,
        ),
        onPressed: () => session.terminal.textInput(seq),
        child: Text(label, style: const TextStyle(fontFamily: Ide.codeFont)),
      ),
    );
    return Container(
      color: Ide.panel,
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(4),
        children: [
          k('Tab', '\t'),
          k('^C', '\x03'),
          k('↑', '\x1b[A'),
          k('↓', '\x1b[B'),
          k('←', '\x1b[D'),
          k('→', '\x1b[C'),
          k('|', '|'),
          k('-', '-'),
          k('/', '/'),
          k('~', '~'),
          k('>', '>'),
          k('*', '*'),
          k('Esc', '\x1b'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Ide.editor,
    appBar: AppBar(
      title: Text('${widget.lab.id} · terminal'),
      backgroundColor: Ide.panel,
      actions: [
        IconButton(
          tooltip: tr('Copy (selection or output)', 'Copier (sélection ou sortie)'),
          icon: const Icon(Icons.copy),
          onPressed: _copy,
        ),
        IconButton(tooltip: tr('Paste', 'Coller'), icon: const Icon(Icons.paste), onPressed: _paste),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: TerminalView(
              session.terminal,
              controller: session.controller,
              theme: ideTerminalTheme,
              textStyle: const TerminalStyle(fontSize: 13, fontFamily: Ide.codeFont),
            ),
          ),
          _keys(),
        ],
      ),
    ),
  );
}

// ---- Coach -----------------------------------------------------------------------------------------

class CoachTab extends StatefulWidget {
  const CoachTab({super.key});
  @override
  State<CoachTab> createState() => _CoachTabState();
}

class _CoachTabState extends State<CoachTab> {
  final input = TextEditingController();
  final scroll = ScrollController();
  final _messageKeys = <int, GlobalKey>{};

  GlobalKey _messageKey(int index) => _messageKeys.putIfAbsent(index, () => GlobalKey(debugLabel: 'coach-$index'));

  void _scrollToMessage(int index) {
    final ctx = _messageKey(index).currentContext;
    if (ctx != null && mounted) {
      Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 250), curve: Curves.easeOut, alignment: 0.2);
    }
  }

  Future<void> _send([String? text]) async {
    final t = (text ?? input.text).trim();
    if (t.isEmpty) return;
    input.clear();
    await _consentToOnlineCoach();
    if (!mounted) return;
    final lab = LabManager.instance.running ?? 'none';
    CoachService.instance.ask(t, screen: lab == 'none' ? 'home' : 'lab', lab: lab).then((_) {
      if (scroll.hasClients)
        scroll.animateTo(
          scroll.position.maxScrollExtent + 200,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
    });
  }

  /// Online AI configured but not yet consented: ask once, before the first question goes out. Declining keeps
  /// the local coach for this question; the request is asked again next time.
  Future<void> _consentToOnlineCoach() async {
    final store = AiTutorSettingsStore.instance;
    final settings = store.value;
    if (!store.needsConsent) return;
    final hosted = settings.activeProvider == AiTutorProviderKind.hosted;
    if (!hosted && !((await CoachService.instance.credentials.read())?.trim().isNotEmpty ?? false)) return;
    if (!mounted) return;
    final destination = hosted
        ? tr('the configured MOBSEC hosted AI gateway', 'la passerelle IA MOBSEC hébergée configurée')
        : settings.endpoint;
    final credential = hosted
        ? tr('No personal API key is sent.', 'Aucune clé API personnelle n\'est envoyée.')
        : tr('Your own API key is sent only in the Authorization header.',
            'Ta propre clé API est envoyée seulement dans l\'en-tête Authorization.');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Use online AI as your coach?', 'Utiliser l\'IA en ligne comme coach ?')),
        content: Text(tr(
          'Online AI is set up, so it will answer your questions first and the local coach takes over if it fails. Each question is sent with matching MOBSEC lesson excerpts to $destination. $credential No lab details, flags, files, logs or credentials are sent, and while a lab is unsolved the local coach answers alone. You can revoke this in AI tutor settings.',
          'L\'IA en ligne est configurée : elle répondra en premier et le coach local prend le relais en cas d\'échec. Chaque question est envoyée avec les extraits de leçons MOBSEC correspondants à $destination. $credential Aucun détail de lab, drapeau, fichier, journal ou identifiant n\'est envoyé, et tant qu\'un lab n\'est pas résolu le coach local répond seul. Tu peux révoquer cela dans les paramètres du tuteur IA.',
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Not now', 'Pas maintenant'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Allow', 'Autoriser'))),
        ],
      ),
    );
    if (ok == true) await store.grantConsent();
  }

  Future<void> _askOnline(CoachMessage m, {bool explanation = false}) async {
    final store = AiTutorSettingsStore.instance;
    final settings = store.value;
    final hosted = settings.activeProvider == AiTutorProviderKind.hosted;
    final destination = hosted
        ? tr('the configured MOBSEC hosted AI gateway', 'la passerelle IA MOBSEC hébergée configurée')
        : settings.endpoint;
    final credential = hosted
        ? tr('No personal API key is sent.', 'Aucune clé API personnelle n\'est envoyée.')
        : tr(
            'Your own API key is sent only in the Authorization header.',
            'Ta propre clé API est envoyée seulement dans l\'en-tête Authorization.',
          );
    if (store.needsConsent) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('Allow an online request?', 'Autoriser une requête en ligne ?')),
          content: Text(
            explanation
                ? tr(
                    'You asked to re-explain the selected local lesson. If you allow it, MOBSEC will send only your question and that exact lesson excerpt to $destination. $credential No lab details, flags, files, logs or credentials are included.',
                    'Tu as demandé de réexpliquer la leçon locale sélectionnée. Si tu autorises, MOBSEC enverra uniquement ta question et cet extrait exact de leçon à $destination. $credential Aucun détail de lab, drapeau, fichier, journal ou identifiant n\'est envoyé.',
                  )
                : tr(
                    'The local coach could not verify this answer. If you allow it, MOBSEC will send your question and a few lesson excerpts to $destination. $credential No lab details, flags, files, logs or credentials are included.',
                    'Le coach local ne peut pas vérifier cette réponse. Si tu autorises, MOBSEC enverra ta question et quelques extraits de leçons à $destination. $credential Aucun détail de lab, drapeau, fichier, journal ou identifiant n\'est envoyé.',
                  ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('No', 'Non'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Allow', 'Autoriser'))),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      await store.grantConsent();
    }
    if (explanation) {
      await CoachService.instance.askOnlineExplanation(m);
    } else {
      await CoachService.instance.askOnline(m);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = CoachService.instance;
    final suggestions = [
      tr('How do I install nmap?', 'Comment installer nmap ?'),
      tr('sh: dig: not found', 'sh: dig: not found'),
      tr('What is DNS?', 'C\'est quoi le DNS ?'),
      tr('What should I learn next?', 'Que dois-je apprendre ensuite ?'),
    ];
    return Scaffold(
      backgroundColor: Ide.editor,
      appBar: AppBar(
        backgroundColor: Ide.panel,
        title: Text(tr('Coach', 'Coach')),
        actions: [
          IconButton(
            tooltip: tr('AI tutor settings', 'Paramètres du tuteur IA'),
            icon: const Icon(Icons.tune_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AiTutorSettingsScreen())),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([c, AiTutorSettingsStore.instance]),
        builder: (context, _) {
          // Read inside the builder: the status line must follow settings changes and the first load.
          final ai = AiTutorSettingsStore.instance.value;
          return Column(
          children: [
            Container(
              width: double.infinity,
              color: Ide.panel,
              padding: const EdgeInsets.all(10),
              child: Text(
                c.error != null
                    ? tr('Coach unavailable: ${c.error}', 'Coach indisponible : ${c.error}')
                    : !c.ready
                    ? tr('Loading the coach…', 'Chargement du coach…')
                    : ai.enabled && ai.mode != AiTutorMode.offline && ai.activeProvider != AiTutorProviderKind.none
                    ? (ai.activeProvider == AiTutorProviderKind.hosted
                          ? tr(
                              'Main coach: hosted AI · local MOBSEC-SLM as fallback',
                              'Coach principal : IA hébergée · MOBSEC-SLM local en secours',
                            )
                          : tr(
                              'Main coach: online AI (your key) · local MOBSEC-SLM as fallback',
                              'Coach principal : IA en ligne (ta clé) · MOBSEC-SLM local en secours',
                            ))
                    : tr(
                        'MOBSEC-SLM · runs on this phone · no internet',
                        'MOBSEC-SLM · tourne sur ce téléphone · sans internet',
                      ),
                style: const TextStyle(color: Ide.textMuted, fontSize: 12),
              ),
            ),
            Expanded(
              child: c.messages.isEmpty
                  ? ListView(
                      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).padding.bottom + 24),
                      children: [
                        Text(
                          tr(
                            'Ask about a command, an error, a tool or a concept.',
                            'Pose une question sur une commande, une erreur, un outil ou une notion.',
                          ),
                          style: const TextStyle(color: Ide.textMuted),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final s in suggestions)
                              ActionChip(label: Text(s), onPressed: c.ready ? () => _send(s) : null),
                          ],
                        ),
                      ],
                    )
                  : ListView.builder(
                      controller: scroll,
                      padding: const EdgeInsets.all(12),
                      itemCount: c.messages.length + (c.busy ? 1 : 0),
                      itemBuilder: (context, i) {
                        if (i == c.messages.length) {
                          return const Padding(
                            padding: EdgeInsets.all(8),
                            child: LinearProgressIndicator(color: Ms.green),
                          );
                        }
                        return _bubble(c.messages[i], i);
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      minLines: 1,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: tr('Ask the coach…', 'Demande au coach…'),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(onPressed: c.ready && !c.busy ? _send : null, icon: const Icon(Icons.send)),
                ],
              ),
            ),
          ],
        );
        },
      ),
    );
  }

  Widget _bubble(CoachMessage m, int index) {
    final c = CoachService.instance;
    final v = present(source: m.source, text: m.text, docId: m.docId, lang: m.lang, notice: m.notice, refs: m.refs);
    final (label, color) = (
      v.label,
      switch (v.kind) {
        'model' => Ms.green,
        'documented' => Ide.info,
        'tutor' => Ide.accent,
        'path' => Ms.green,
        'guard' => Ide.warning,
        'none' => Ide.textMuted,
        'lesson' || 'reference' => Ide.info,
        'progress' || 'memory' => Ms.green,
        'reasoning' => Ide.accent,
        'online' => Ide.warning,
        'uncertain' => Ide.textMuted,
        _ => Ide.warning,
      },
    );
    // One accessibility node per answer, named by its source: a screen reader announces
    // "MOBSEC-SLM" or "From the documentation" before the text, as the chip shows it.
    // explicitChildNodes: otherwise the selectable answer text absorbs the label.
    return Semantics(
      key: _messageKey(index),
      container: true,
      explicitChildNodes: true,
      label: m.user ? null : [label, if (v.notice != null) v.notice!].join('. '),
      child: Align(
        alignment: m.user ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(10),
          constraints: const BoxConstraints(maxWidth: 520),
          decoration: BoxDecoration(
            color: m.user ? Ide.accentSoft : Ide.panel,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: m.user ? Ide.accentSoft : color.withValues(alpha: 0.5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!m.user) Padding(padding: const EdgeInsets.only(bottom: 4), child: _chip(label, color)),
              // A rejected answer's function call was not about the question: showing it would only confuse.
              if (m.call != null && v.kind != 'documented')
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '⚙ ${m.call}',
                    style: const TextStyle(fontFamily: Ide.codeFont, fontSize: 11, color: Ide.textFaint),
                  ),
                ),
              if (m.user) SelectableText(m.text, style: const TextStyle(height: 1.4)),
              if (!m.user && v.notice != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    v.notice!,
                    style: const TextStyle(fontStyle: FontStyle.italic, color: Ide.textMuted),
                  ),
                ),
              if (!m.user && v.text.isNotEmpty)
                Container(
                  padding: ['documented', 'lesson', 'reference'].contains(v.kind)
                      ? const EdgeInsets.only(left: 8)
                      : EdgeInsets.zero,
                  decoration: ['documented', 'lesson', 'reference'].contains(v.kind)
                      ? const BoxDecoration(
                          border: Border(left: BorderSide(color: Ide.info, width: 2)),
                        )
                      : null,
                  child: SelectableText(v.text, style: const TextStyle(height: 1.4)),
                ),
              // A model rewording of the excerpt: shown apart from it and labelled as such.
              if (!m.user && m.explanation != null) ...[
                const SizedBox(height: 8),
                _chip(
                  m.lang == 'fr'
                      ? 'Reformulation IA · vérifiée contre l\'extrait'
                      : 'AI rewording · checked against the excerpt',
                  Ide.textMuted,
                ),
                const SizedBox(height: 4),
                SelectableText(m.explanation!, style: const TextStyle(height: 1.4, color: Ide.textMuted)),
              ],
              if (!m.user && m.onlineEligible)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton.icon(
                    onPressed: c.busy ? null : () => _askOnline(m),
                    icon: const Icon(Icons.cloud_outlined, size: 18),
                    label: Text(c.settings.value.activeProvider == AiTutorProviderKind.hosted
                        ? tr('Answer with hosted AI', 'Répondre avec l\'IA hébergée')
                        : tr('Answer with online AI (my key)', 'Répondre avec l\'IA en ligne (ma clé)')),
                  ),
                ),
              if (!m.user && m.explainEligible)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton.icon(
                    onPressed: c.busy ? null : () => _askOnline(m, explanation: true),
                    icon: const Icon(Icons.auto_stories_outlined, size: 18),
                    label: Text(tr('Explain with Online AI', 'Expliquer avec l’IA en ligne')),
                  ),
                ),
              if (!m.user && m.replyTo != null)
                TextButton.icon(
                  onPressed: () => _scrollToMessage(m.replyTo!),
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: Text(tr('Back to local answer', 'Revenir à la réponse locale')),
                ),
              if (!m.user && v.lesson != null)
                TextButton.icon(
                  onPressed: () =>
                      Navigator.push(context, MaterialPageRoute(builder: (_) => LessonScreen(lesson: v.lesson!))),
                  icon: const Icon(Icons.menu_book_outlined, size: 18),
                  // In the answer's language, like the notice above it.
                  label: Text(
                    m.lang == 'fr'
                        ? 'Ouvrir la leçon : ${v.lesson!.title['fr']}'
                        : 'Open the lesson: ${v.lesson!.title['en']}',
                  ),
                ),
              // The concept, then practice: the lab that lesson leads to.
              if (!m.user && v.lesson != null && practiseLab(v.lesson!.lab) != null)
                TextButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => LabScreen(lab: practiseLab(v.lesson!.lab)!)),
                  ),
                  icon: const Icon(Icons.flag_outlined, size: 18),
                  label: Text(
                    m.lang == 'fr'
                        ? 'S\'entraîner : ${practiseLab(v.lesson!.lab)!.title('fr')}'
                        : 'Practise: ${practiseLab(v.lesson!.lab)!.title('en')}',
                  ),
                ),
              if (m.propose != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: Ms.green, foregroundColor: Colors.black),
                      onPressed: c.busy ? null : () => c.confirm(m),
                      child: Text(tr('Yes, ${m.propose}', 'Oui, ${m.propose}')),
                    ),
                    const SizedBox(width: 8),
                    TextButton(onPressed: () => c.decline(m), child: Text(tr('No', 'Non'))),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ---- Profile and toolbox ---------------------------------------------------------------------------

/// Achievement ids as the learner reads them.
Map<String, String> achievementNames() => {
  'first_lesson': tr('First lesson', 'Première leçon'),
  'first_lab': tr('First lab solved', 'Premier lab résolu'),
  'first_unguided': tr('First unguided challenge', 'Premier défi libre'),
  'five_labs': tr('Five labs', 'Cinq labs'),
  'clean_solve': tr('Solved with no hint and no wrong flag', 'Résolu sans indice ni erreur'),
};

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context) {
    final names = achievementNames();
    return ListenableBuilder(
      listenable: Progress.instance,
      builder: (context, _) => ListView(
        padding: EdgeInsets.only(top: 12, bottom: 12 + MediaQuery.of(context).padding.bottom + 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              tr(
                'Stored on this phone only. No account needed.',
                'Enregistré sur ce téléphone uniquement. Aucun compte nécessaire.',
              ),
              style: const TextStyle(color: Ide.textMuted),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(tr('SKILLS', 'COMPÉTENCES'), style: Ide.label),
          ),
          for (final s in Progress.skills)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  SizedBox(width: 100, child: Text(s)),
                  Expanded(
                    child: LinearProgressIndicator(
                      value: Progress.instance.skill[s]!.pKnown,
                      color: Ms.green,
                      backgroundColor: Ide.panelHigh,
                      minHeight: 8,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 92,
                    child: Text(
                      Progress.instance.skill[s]!.uncertain
                          ? tr('few data', 'peu de données')
                          : '${(Progress.instance.skill[s]!.pKnown * 100).round()}%',
                      style: const TextStyle(color: Ide.textMuted, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              tr(
                'Estimated with Bayesian Knowledge Tracing from your labs: solved labs raise it, wrong flags lower it.',
                'Estimé par Bayesian Knowledge Tracing à partir de tes labs : les labs résolus l\'augmentent, les mauvais drapeaux le baissent.',
              ),
              style: const TextStyle(color: Ide.textFaint, fontSize: 11),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(tr('ACHIEVEMENTS', 'SUCCÈS'), style: Ide.label),
          ),
          if (Progress.instance.achievements.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(tr('None yet.', 'Aucun pour l\'instant.'), style: const TextStyle(color: Ide.textFaint)),
            ),
          for (final a in Progress.instance.achievements)
            ListTile(
              leading: const Text('🏅', style: TextStyle(fontSize: 20)),
              title: Text(names[a] ?? a),
            ),
          _card(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VerifyScreen())),
            child: Row(
              children: [
                const Icon(Icons.verified_outlined, color: Ms.green),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(tr('Verify: export a learning receipt', 'Vérifier : exporter un reçu d\'apprentissage')),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
          _card(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ToolboxScreen())),
            child: Row(
              children: [
                const Icon(Icons.handyman_outlined, color: Ms.green),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tr(
                      'Toolbox: security tools for your phone',
                      'Boîte à outils : outils de sécurité pour ton téléphone',
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The learning receipt: what was solved, with a SHA-256 over the canonical payload, verifiable
/// offline by tools/verify_receipt.py. An integrity check, not proof of identity (see receipt.dart).
class VerifyScreen extends StatefulWidget {
  const VerifyScreen({super.key});
  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  /// qr_flutter's largest code (version 40, low correction) holds 2953 bytes.
  static const qrMaxBytes = 2953;
  String? status;

  Receipt _receipt() {
    final pr = Progress.instance;
    return Receipt.build(
      device: pr.installId,
      solvedAt: pr.solvedAt,
      skills: {for (final e in pr.skill.entries) e.key: (e.value.pKnown, e.value.observations)},
      hints: pr.hints,
      wrong: pr.wrong,
    );
  }

  String get _fileName => 'mobsec-receipt-${DateTime.now().toUtc().toIso8601String().substring(0, 10)}.json';

  Future<void> _save(Receipt r) async {
    try {
      final uri = await FilePicker.saveFile(
        fileName: _fileName,
        bytes: Uint8List.fromList(utf8.encode(r.fileJson)),
        mimeType: 'application/json',
      );
      setState(() => status = uri == null ? tr('Not saved.', 'Non enregistré.') : tr('Saved.', 'Enregistré.'));
    } catch (e) {
      setState(() => status = '$e');
    }
  }

  Future<void> _share(Receipt r) async {
    final f = File(p.join((await getTemporaryDirectory()).path, _fileName));
    await f.writeAsString(r.fileJson);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(f.path, mimeType: 'application/json')],
        subject: 'MOBSEC receipt',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _receipt();
    final bytes = utf8.encode(r.fileJson).length;
    return Scaffold(
      backgroundColor: Ide.editor,
      appBar: AppBar(title: Text(tr('Learning receipt', 'Reçu d\'apprentissage')), backgroundColor: Ide.panel),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).padding.bottom + 24),
        children: [
          Text(
            tr(
              '${r.solvedCount} ${r.solvedCount == 1 ? 'lab' : 'labs'} solved, exported with a SHA-256 of the canonical record. Anyone can check it offline with tools/verify_receipt.py.',
              '${r.solvedCount} ${r.solvedCount == 1 ? 'lab résolu, exporté' : 'labs résolus, exportés'} avec un SHA-256 de l\'enregistrement canonique. N\'importe qui peut le vérifier hors ligne avec tools/verify_receipt.py.',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            tr(
              'It detects any change made after export. It does not prove who made it: without a secret key, someone who edits the receipt can also recompute the hash.',
              'Il détecte toute modification faite après l\'export. Il ne prouve pas qui l\'a fait : sans clé secrète, qui modifie le reçu peut aussi recalculer l\'empreinte.',
            ),
            style: const TextStyle(color: Ide.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Text(tr('SOLVED', 'RÉSOLUS'), style: Ide.label),
          for (final s in (r.payload['solved'] as List).cast<Map<String, Object>>())
            Text(
              '${s['id']}  ·  ${DateTime.fromMillisecondsSinceEpoch(s['ts'] as int, isUtc: true).toIso8601String().substring(0, 16)} UTC',
              style: const TextStyle(fontFamily: Ide.codeFont, fontSize: 12),
            ),
          if (r.solvedCount == 0)
            Text(
              tr('Nothing solved yet.', 'Rien de résolu pour l\'instant.'),
              style: const TextStyle(color: Ide.textFaint),
            ),
          const SizedBox(height: 12),
          Text('SHA-256', style: Ide.label),
          SelectableText(r.sha256Hex, style: const TextStyle(fontFamily: Ide.codeFont, fontSize: 12)),
          const SizedBox(height: 16),
          if (bytes <= qrMaxBytes)
            Center(
              child: QrImageView(
                data: r.fileJson,
                size: 260,
                backgroundColor: Colors.white,
                errorCorrectionLevel: QrErrorCorrectLevel.L,
              ),
            )
          else
            Text(
              tr(
                'The receipt ($bytes bytes) is too large for one QR code: save or share the file instead.',
                'Le reçu ($bytes octets) est trop grand pour un QR code : enregistre ou partage le fichier.',
              ),
              style: const TextStyle(color: Ide.warning),
            ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Ms.green, foregroundColor: Colors.black),
                onPressed: () => _save(r),
                icon: const Icon(Icons.save_alt),
                label: Text(tr('Save the receipt', 'Enregistrer le reçu')),
              ),
              OutlinedButton.icon(
                onPressed: () => _share(r),
                icon: const Icon(Icons.share),
                label: Text(tr('Share', 'Partager')),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: r.fileJson));
                  setState(() => status = tr('Copied.', 'Copié.'));
                },
                icon: const Icon(Icons.copy),
                label: Text(tr('Copy', 'Copier')),
              ),
            ],
          ),
          if (status != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(status!, style: const TextStyle(color: Ide.textMuted)),
            ),
        ],
      ),
    );
  }
}

class ToolboxScreen extends StatefulWidget {
  const ToolboxScreen({super.key});
  @override
  State<ToolboxScreen> createState() => _ToolboxScreenState();
}

class _ToolboxScreenState extends State<ToolboxScreen> {
  Set<String> installed = {};
  String? busy, message;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    installed = await Toolbox.instance.installed();
    if (mounted) setState(() {});
  }

  Future<void> _install(Tool t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(tr('Install ${t.id}?', 'Installer ${t.id} ?')),
        content: Text(
          tr(
            'Package ${t.package} ${t.version}, ${t.sizeMb} MB, from Alpine 3.24 (aarch64).',
            'Paquet ${t.package} ${t.version}, ${t.sizeMb} Mo, depuis Alpine 3.24 (aarch64).',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Cancel', 'Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Install', 'Installer'))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => busy = t.id);
    final (done, out) = await Toolbox.instance.install(t);
    message = done ? tr('${t.id} installed and verified.', '${t.id} installé et vérifié.') : out;
    busy = null;
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final tools = Toolbox.instance.tools;
    return Scaffold(
      backgroundColor: Ide.editor,
      appBar: AppBar(title: Text(tr('Toolbox', 'Boîte à outils')), backgroundColor: Ide.panel),
      body: ListView(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 24),
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Ms.green, foregroundColor: Colors.black),
              onPressed: busy != null || !LinuxEnv.instance.isReady
                  ? null
                  : () async {
                      final kit = Toolbox.starterKit.where((t) => !installed.contains(t)).toList();
                      if (kit.isEmpty) return;
                      setState(() => busy = 'kit');
                      final (ok, out) = await Toolbox.instance.installMany(kit);
                      message = ok
                          ? tr('Starter kit installed and verified.', 'Kit de départ installé et vérifié.')
                          : out;
                      busy = null;
                      await _refresh();
                    },
              icon: busy == 'kit'
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.inventory_2_outlined),
              label: Text(
                tr(
                  'Install the starter kit (every tool the labs use)',
                  'Installer le kit de départ (tous les outils des labs)',
                ),
              ),
            ),
          ),
          if (message != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(message!, style: const TextStyle(color: Ms.green)),
            ),
          for (final t in tools)
            ListTile(
              title: Text(
                t.id,
                style: const TextStyle(fontFamily: Ide.codeFont, fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                t.available
                    ? '${t.category} · ${t.package} ${t.version} · ${t.sizeMb} MB'
                    : tr(
                        '${t.category} · not available for this phone',
                        '${t.category} · non disponible pour ce téléphone',
                      ),
                style: const TextStyle(fontSize: 12),
              ),
              trailing: installed.contains(t.id)
                  ? const Icon(Icons.check_circle, color: Ms.green)
                  : !t.available
                  ? const Icon(Icons.block, color: Ide.textFaint)
                  : busy == t.id
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : TextButton(
                      onPressed: busy == null && LinuxEnv.instance.isReady ? () => _install(t) : null,
                      child: Text(tr('Install', 'Installer')),
                    ),
            ),
        ],
      ),
    );
  }
}

/// Context for a lab inside a professional track whose entry requirements are not met yet: what
/// to show first, and that the lab stays open to someone who already knows it.
class _TrackContext extends StatelessWidget {
  final Lab lab;
  const _TrackContext({required this.lab});

  @override
  Widget build(BuildContext context) {
    final p = Progress.instance, path = p.path;
    final unit = path?.unitOfLab(lab.id);
    if (path == null || unit == null || p.solvedAt.containsKey(lab.id)) return const SizedBox.shrink();
    final now = DateTime.now(), e = p.evidence;
    for (final t in path.tracksOf(unit.id)) {
      final st = path.trackStatus(t, e, now);
      if (st.open && path.ready(unit, e, now)) continue;
      final first = [
        ...st.missing,
        ...unit.prerequisites.where((x) => !st.missing.contains(x) && !path.ready(unit, e, now)),
      ].map((id) => path.byId[id]?.title[_lang] ?? id).toSet().join(', ');
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          border: Border.all(color: Ide.info),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          tr(
            'Part of the ${t.title['en']} professional track. Recommended first: $first. You can still start it if you already know this.',
            'Fait partie du parcours professionnel ${t.title['fr']}. À voir d\'abord : $first. Tu peux quand même commencer si tu connais déjà.',
          ),
          style: const TextStyle(fontSize: 12),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
