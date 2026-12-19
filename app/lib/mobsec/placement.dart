import 'learning_path.dart';

/// An initial-level placement test: short, adaptive, offline.
///
/// Six core domains (the foundations every other unit builds on). In each domain the learner gets
/// a basic question; a right answer leads to an intermediate one, then an advanced one; the first
/// miss, or "I don't know", ends the domain. A domain's level is the number of questions answered
/// right in a row (0–3), so a lucky guess on one question cannot jump two tiers.
///
/// What a placement does: it marks units of that domain up to the matching stage as **assessed**,
/// which satisfies prerequisites and moves recommendations past them. What it never does: count
/// as mastery, change a skill estimate, or touch solved labs. Retaking it replaces only the
/// placement.
class PlacementQuestion {
  final String domain;
  final int tier; // 1 basic, 2 intermediate, 3 advanced
  final Map<String, String> q;
  final Map<String, List<String>> options;
  final int answer;
  final Map<String, String> why;
  const PlacementQuestion(this.domain, this.tier, this.q, this.options, this.answer, this.why);
}

const placementDomains = ['linux', 'networking', 'crypto', 'web', 'logs', 'forensics'];

const placementQuestions = <PlacementQuestion>[
  // linux
  PlacementQuestion('linux', 1, {'en': 'Which command lists hidden files too?', 'fr': 'Quelle commande liste aussi les fichiers cachés ?'},
      {'en': ['ls', 'ls -a', 'cd -h', 'cat -a'], 'fr': ['ls', 'ls -a', 'cd -h', 'cat -a']}, 1,
      {'en': 'ls -a also lists names starting with a dot.', 'fr': 'ls -a liste aussi les noms qui commencent par un point.'}),
  PlacementQuestion('linux', 2, {'en': 'A file shows -rw-r-----. Who can read it?', 'fr': 'Un fichier affiche -rw-r-----. Qui peut le lire ?'},
      {'en': ['Everyone', 'Only its owner', 'Its owner and its group', 'Nobody'], 'fr': ['Tout le monde', 'Seulement son propriétaire', 'Son propriétaire et son groupe', 'Personne']}, 2,
      {'en': 'rw- for the owner, r-- for the group, --- for others.', 'fr': 'rw- pour le propriétaire, r-- pour le groupe, --- pour les autres.'}),
  PlacementQuestion('linux', 3, {'en': 'A root cron job runs a script that every user can write. What is the risk?', 'fr': 'Une tâche cron de root lance un script que tout le monde peut modifier. Quel est le risque ?'},
      {'en': ['None, cron is safe', 'Any user can run commands as root', 'The disk fills up', 'The script runs slower'],
       'fr': ['Aucun, cron est sûr', 'N\'importe qui peut exécuter des commandes en root', 'Le disque se remplit', 'Le script ralentit']}, 1,
      {'en': 'Whoever edits the script gets its next run as root: a privilege escalation.', 'fr': 'Qui modifie le script obtient sa prochaine exécution en root : une élévation de privilèges.'}),
  // networking
  PlacementQuestion('networking', 1, {'en': 'What does 127.0.0.1 always mean?', 'fr': 'Que désigne toujours 127.0.0.1 ?'},
      {'en': ['Your router', 'This machine', 'A public DNS server', 'Any address'], 'fr': ['Ta box', 'Cette machine', 'Un serveur DNS public', 'N\'importe quelle adresse']}, 1,
      {'en': '127.0.0.1 is the loopback: the machine itself.', 'fr': '127.0.0.1 est la boucle locale : la machine elle-même.'}),
  PlacementQuestion('networking', 2, {'en': 'A service listens on a TCP port. Which tool shows the listening ports of this machine?', 'fr': 'Un service écoute sur un port TCP. Quel outil montre les ports en écoute de cette machine ?'},
      {'en': ['ping', 'ss -tln', 'dig', 'chmod'], 'fr': ['ping', 'ss -tln', 'dig', 'chmod']}, 1,
      {'en': 'ss -tln lists TCP sockets in the listening state.', 'fr': 'ss -tln liste les sockets TCP en écoute.'}),
  PlacementQuestion('networking', 3, {'en': 'In a capture of plain HTTP traffic, can you read a password sent in a form?', 'fr': 'Dans une capture de trafic HTTP en clair, peut-on lire un mot de passe envoyé par un formulaire ?'},
      {'en': ['No, HTTP hides form data', 'Yes, it is in the request body in clear text', 'Only with the server\'s private key', 'Only if it is a GET request'],
       'fr': ['Non, HTTP cache les formulaires', 'Oui, il est en clair dans le corps de la requête', 'Seulement avec la clé privée du serveur', 'Seulement pour une requête GET']}, 1,
      {'en': 'Without TLS, the body travels in clear: tcpdump -A shows it.', 'fr': 'Sans TLS, le corps circule en clair : tcpdump -A le montre.'}),
  // crypto
  PlacementQuestion('crypto', 1, {'en': 'Does base64 protect a secret?', 'fr': 'Le base64 protège-t-il un secret ?'},
      {'en': ['Yes, it is encryption', 'No, anyone can decode it', 'Only with a long key', 'Only in French'], 'fr': ['Oui, c\'est du chiffrement', 'Non, tout le monde peut le décoder', 'Seulement avec une longue clé', 'Seulement en anglais']}, 1,
      {'en': 'base64 is an encoding: no key, fully reversible.', 'fr': 'Le base64 est un encodage : sans clé, entièrement réversible.'}),
  PlacementQuestion('crypto', 2, {'en': 'Why add a salt before hashing passwords?', 'fr': 'Pourquoi ajouter un sel avant de hacher des mots de passe ?'},
      {'en': ['To make hashes shorter', 'So equal passwords get different hashes and precomputed tables fail', 'To be able to decrypt them', 'It is required by base64'],
       'fr': ['Pour raccourcir les empreintes', 'Pour que des mots de passe identiques aient des empreintes différentes et contrer les tables précalculées', 'Pour pouvoir les déchiffrer', 'Le base64 l\'exige']}, 1,
      {'en': 'A per-password random salt defeats rainbow tables and reveals nothing shared.', 'fr': 'Un sel aléatoire par mot de passe déjoue les tables arc-en-ciel.'}),
  PlacementQuestion('crypto', 3, {'en': 'A message is XORed with one secret byte, and you know it starts with "M". How many keys must you try?', 'fr': 'Un message est XORé avec un octet secret, et tu sais qu\'il commence par « M ». Combien de clés dois-tu essayer ?'},
      {'en': ['256', '1: the first byte XOR "M" gives the key', '2^128', 'It cannot be broken'], 'fr': ['256', '1 : le premier octet XOR « M » donne la clé', '2^128', 'Impossible à casser']}, 1,
      {'en': 'XOR is its own inverse: ciphertext ⊕ known plaintext = key.', 'fr': 'Le XOR est son propre inverse : chiffré ⊕ clair connu = clé.'}),
  // web
  PlacementQuestion('web', 1, {'en': 'What does HTTP status 404 mean?', 'fr': 'Que signifie le code HTTP 404 ?'},
      {'en': ['OK', 'Not found', 'Forbidden', 'Server error'], 'fr': ['OK', 'Introuvable', 'Interdit', 'Erreur du serveur']}, 1,
      {'en': '404: the requested resource does not exist.', 'fr': '404 : la ressource demandée n\'existe pas.'}),
  PlacementQuestion('web', 2, {'en': 'A site trusts a cookie role=user to decide who is admin. What can a visitor do?', 'fr': 'Un site se fie à un cookie role=user pour savoir qui est admin. Que peut faire un visiteur ?'},
      {'en': ['Nothing, cookies are signed by the browser', 'Change it to role=admin', 'Only read it', 'Delete the server'], 'fr': ['Rien, le navigateur signe les cookies', 'Le changer en role=admin', 'Seulement le lire', 'Supprimer le serveur']}, 1,
      {'en': 'Cookies are client-side data: the server must not trust them unsigned.', 'fr': 'Les cookies sont côté client : le serveur ne doit pas s\'y fier sans signature.'}),
  PlacementQuestion('web', 3, {'en': 'Which input on a login form is a classic SQL injection?', 'fr': 'Quelle saisie dans un formulaire de connexion est une injection SQL classique ?'},
      {'en': ["admin' --", 'admin123', '<b>admin</b>', '../admin'], 'fr': ["admin' --", 'admin123', '<b>admin</b>', '../admin']}, 0,
      {'en': "The quote closes the string, -- comments out the password check.", 'fr': 'La quote ferme la chaîne, -- met en commentaire la vérification du mot de passe.'}),
  // logs
  PlacementQuestion('logs', 1, {'en': 'Which command counts the lines containing ERROR in app.log?', 'fr': 'Quelle commande compte les lignes contenant ERROR dans app.log ?'},
      {'en': ['grep ERROR app.log | wc -l', 'cat app.log', 'ls ERROR', 'echo ERROR'], 'fr': ['grep ERROR app.log | wc -l', 'cat app.log', 'ls ERROR', 'echo ERROR']}, 0,
      {'en': 'grep keeps the matching lines, wc -l counts them.', 'fr': 'grep garde les lignes, wc -l les compte.'}),
  PlacementQuestion('logs', 2, {'en': 'In auth.log, which lines show a successful SSH login?', 'fr': 'Dans auth.log, quelles lignes montrent une connexion SSH réussie ?'},
      {'en': ['Failed password', 'Accepted password', 'Connection closed', 'Invalid user'], 'fr': ['Failed password', 'Accepted password', 'Connection closed', 'Invalid user']}, 1,
      {'en': 'sshd writes "Accepted …" for successful logins.', 'fr': 'sshd écrit « Accepted … » pour les connexions réussies.'}),
  PlacementQuestion('logs', 3, {'en': '200 failed logins from one IP, then one success from the same IP. What happened most likely?', 'fr': '200 échecs de connexion depuis une IP, puis une réussite depuis la même IP. Que s\'est-il passé le plus probablement ?'},
      {'en': ['A user forgot a password', 'A brute force that found a password', 'A network outage', 'A software update'], 'fr': ['Un utilisateur a oublié son mot de passe', 'Une force brute qui a trouvé un mot de passe', 'Une panne réseau', 'Une mise à jour']}, 1,
      {'en': 'Many failures then a success from one source is the brute-force pattern.', 'fr': 'Beaucoup d\'échecs puis une réussite depuis une source : c\'est le schéma de la force brute.'}),
  // forensics
  PlacementQuestion('forensics', 1, {'en': 'How do you find the real type of a file named photo.jpg?', 'fr': 'Comment trouver le vrai type d\'un fichier nommé photo.jpg ?'},
      {'en': ['Trust the extension', 'Run the command file photo.jpg', 'Rename it', 'Open it in a text editor only'], 'fr': ['Faire confiance à l\'extension', 'Lancer la commande file photo.jpg', 'Le renommer', 'L\'ouvrir seulement dans un éditeur de texte']}, 1,
      {'en': 'file reads the content (magic bytes), not the name.', 'fr': 'file lit le contenu (signature), pas le nom.'}),
  PlacementQuestion('forensics', 2, {'en': 'A file starts with the bytes "PK". It is probably…', 'fr': 'Un fichier commence par les octets « PK ». C\'est probablement…'},
      {'en': ['a PDF', 'a zip archive (also .docx, .apk)', 'a PNG image', 'a text file'], 'fr': ['un PDF', 'une archive zip (aussi .docx, .apk)', 'une image PNG', 'un fichier texte']}, 1,
      {'en': 'PK is the zip signature; docx and apk are zips.', 'fr': 'PK est la signature zip ; docx et apk sont des zip.'}),
  PlacementQuestion('forensics', 3, {'en': 'Why hash evidence before analysing it?', 'fr': 'Pourquoi calculer l\'empreinte d\'une preuve avant de l\'analyser ?'},
      {'en': ['To compress it', 'To prove later it was not changed', 'To encrypt it', 'To find its owner'], 'fr': ['Pour la compresser', 'Pour prouver plus tard qu\'elle n\'a pas changé', 'Pour la chiffrer', 'Pour trouver son propriétaire']}, 1,
      {'en': 'The same hash later shows integrity (chain of custody).', 'fr': 'La même empreinte plus tard prouve l\'intégrité (chaîne de traçabilité).'}),
];

/// One answer: the option chosen, or null for "I don't know".
typedef PlacementAnswer = ({PlacementQuestion question, int? choice});

class PlacementResult {
  final Map<String, int> levels; // domain → 0..3
  final int at; // epoch ms
  const PlacementResult(this.levels, this.at);

  Map<String, dynamic> toJson() => {'levels': levels, 'at': at};
  static PlacementResult? fromJson(Object? j) {
    if (j is! Map) return null;
    return PlacementResult((j['levels'] as Map).cast<String, int>(), j['at'] as int);
  }
}

/// The adaptive session: which question comes next, and the result.
class PlacementSession {
  final answers = <PlacementAnswer>[];
  final _done = <String>{};

  PlacementQuestion? next() {
    for (final d in placementDomains) {
      if (_done.contains(d)) continue;
      final asked = answers.where((a) => a.question.domain == d).length;
      final q = placementQuestions.where((x) => x.domain == d && x.tier == asked + 1).firstOrNull;
      if (q == null) {
        _done.add(d);
        continue;
      }
      return q;
    }
    return null;
  }

  void answer(PlacementQuestion q, int? choice) {
    answers.add((question: q, choice: choice));
    if (choice != q.answer) _done.add(q.domain); // first miss or "I don't know" ends the domain
  }

  /// Level per domain: questions answered right in a row from the basic one.
  PlacementResult result(DateTime now) {
    final levels = <String, int>{};
    for (final d in placementDomains) {
      var n = 0;
      for (final a in answers.where((a) => a.question.domain == d)) {
        if (a.choice != a.question.answer) break;
        n++;
      }
      levels[d] = n;
    }
    return PlacementResult(levels, now.millisecondsSinceEpoch);
  }
}

/// How a placement level maps to curriculum stages: 1 → foundations, 2 → intermediate,
/// 3 → advanced. Expert units are never placed.
const _stageForLevel = {1: 'foundational', 2: 'intermediate', 3: 'advanced'};

/// Units the placement lets the learner skip (prerequisites satisfied), never mastered.
Set<String> assessedUnits(LearningPath path, PlacementResult? r) {
  if (r == null) return const {};
  final out = <String>{};
  for (final u in path.units) {
    final level = r.levels[u.domain] ?? 0;
    final cap = _stageForLevel[level];
    if (cap == null) continue;
    if (path.stages.indexOf(u.stage) <= path.stages.indexOf(cap)) out.add(u.id);
  }
  return out;
}

/// The entry stage and the reason, from the placement levels.
({String stage, Map<String, String> reason, List<String> gaps}) placementSummary(PlacementResult r) {
  final strong = placementDomains.where((d) => (r.levels[d] ?? 0) >= 2).toList();
  final gaps = placementDomains.where((d) => (r.levels[d] ?? 0) == 0).toList();
  final linux = r.levels['linux'] ?? 0;
  final total = r.levels.values.fold(0, (a, b) => a + b);
  final stage = linux == 0 ? 'beginner' : (total >= 14 ? 'advanced' : (total >= 9 ? 'intermediate' : 'foundational'));
  String names(List<String> ds) => ds.isEmpty ? '—' : ds.join(', ');
  return (
    stage: stage,
    gaps: gaps,
    reason: {
      'en': '${linux == 0 ? 'The Linux basics question was missed, and every lab runs in a terminal: start with the beginner units.' : 'Score $total/18 across six domains.'} '
          'Strong: ${names(strong)}. To learn first: ${names(gaps)}. This placement unlocks units; it is not mastery: solve their labs to show it.',
      'fr': '${linux == 0 ? 'La question de base sur Linux est manquée, et tous les labs se font dans un terminal : commence par les unités débutant.' : 'Score $total/18 sur six domaines.'} '
          'Points forts : ${names(strong)}. À apprendre d\'abord : ${names(gaps)}. Ce placement débloque des unités ; ce n\'est pas une maîtrise : résous leurs labs pour la montrer.',
    },
  );
}
