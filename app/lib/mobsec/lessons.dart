/// MOBSEC's tutorials (Learn tab). Level 0 is open to everyone: no test, no account.
class Quiz {
  final String q;
  final List<String> options;
  final int answer;
  final String why;
  const Quiz(this.q, this.options, this.answer, this.why);
}

class Lesson {
  final String id, lab, skill;
  final int level;
  final Map<String, String> title, intro;
  final Map<String, List<(String, String)>> commands; // (command, what it does)
  final Map<String, Quiz> quiz;
  const Lesson({required this.id, required this.level, required this.skill, required this.lab, required this.title,
      required this.intro, required this.commands, required this.quiz});
}

const lessons = [
  Lesson(
    id: 'l0-terminal', level: 0, skill: 'linux', lab: 'linux-01',
    title: {'en': 'Your first commands', 'fr': 'Tes premières commandes'},
    intro: {
      'en': 'A terminal lets you talk to the computer by typing commands. MOBSEC gives you a real Linux (Alpine) on your phone. Files live in folders; you move between folders and look at what they contain. Names that start with a dot are hidden from a plain listing.',
      'fr': 'Un terminal permet de parler à l\'ordinateur en tapant des commandes. MOBSEC te donne un vrai Linux (Alpine) sur ton téléphone. Les fichiers sont rangés dans des dossiers ; tu passes d\'un dossier à l\'autre et regardes ce qu\'ils contiennent. Les noms qui commencent par un point sont cachés d\'un simple listage.',
    },
    commands: {
      'en': [('pwd', 'where am I?'), ('ls -la', 'list everything here, hidden files included'), ('cd folder', 'go into a folder'), ('cat file', 'show a file'), ('find . -name "*.txt"', 'search files by name')],
      'fr': [('pwd', 'où suis-je ?'), ('ls -la', 'tout lister ici, fichiers cachés compris'), ('cd dossier', 'entrer dans un dossier'), ('cat fichier', 'afficher un fichier'), ('find . -name "*.txt"', 'chercher des fichiers par nom')],
    },
    quiz: {
      'en': Quiz('Which command also shows hidden files?', ['ls', 'ls -la', 'cd -a'], 1, 'The -a option lists names starting with a dot; -l adds details.'),
      'fr': Quiz('Quelle commande montre aussi les fichiers cachés ?', ['ls', 'ls -la', 'cd -a'], 1, 'L\'option -a liste les noms qui commencent par un point ; -l ajoute les détails.'),
    },
  ),
  Lesson(
    id: 'l0-permissions', level: 0, skill: 'permissions', lab: 'linux-02',
    title: {'en': 'Who may read this file?', 'fr': 'Qui peut lire ce fichier ?'},
    intro: {
      'en': 'Every file has permissions: read (r), write (w) and execute (x), for its owner, its group and everyone else. ls -l shows them, like -rw-r--r--. The owner of a file can always change them with chmod.',
      'fr': 'Chaque fichier a des permissions : lecture (r), écriture (w) et exécution (x), pour son propriétaire, son groupe et les autres. ls -l les affiche, comme -rw-r--r--. Le propriétaire peut toujours les changer avec chmod.',
    },
    commands: {
      'en': [('ls -l file', 'show permissions and owner'), ('chmod u+r file', 'let the owner read it'), ('chmod 600 file', 'owner reads and writes, nobody else'), ('id', 'who am I?')],
      'fr': [('ls -l fichier', 'voir permissions et propriétaire'), ('chmod u+r fichier', 'permettre au propriétaire de le lire'), ('chmod 600 fichier', 'le propriétaire lit et écrit, personne d\'autre'), ('id', 'qui suis-je ?')],
    },
    quiz: {
      'en': Quiz('What does chmod 600 key.pem do?', ['Everyone can read it', 'Only the owner can read and write it', 'It deletes the file'], 1, '6 = read 4 + write 2 for the owner; 0 for group and others.'),
      'fr': Quiz('Que fait chmod 600 key.pem ?', ['Tout le monde peut le lire', 'Seul le propriétaire peut le lire et l\'écrire', 'Il supprime le fichier'], 1, '6 = lecture 4 + écriture 2 pour le propriétaire ; 0 pour le groupe et les autres.'),
    },
  ),
  Lesson(
    id: 'l1-encoding', level: 1, skill: 'crypto', lab: 'crypto-01',
    title: {'en': 'Encoding is not encryption', 'fr': 'Encoder n\'est pas chiffrer'},
    intro: {
      'en': 'Encoding (base64, hexadecimal, ROT13) only changes how data is written: anyone can reverse it, so it protects nothing. Encryption needs a key. Hashing cannot be reversed at all: it gives a fingerprint.',
      'fr': 'L\'encodage (base64, hexadécimal, ROT13) change seulement la façon d\'écrire les données : n\'importe qui peut l\'inverser, il ne protège rien. Le chiffrement demande une clé. Le hachage ne peut pas être inversé du tout : il donne une empreinte.',
    },
    commands: {
      'en': [('echo aGk= | base64 -d', 'decode base64'), ('xxd -r -p', 'turn hexadecimal back into bytes'), ("tr 'A-Za-z' 'N-ZA-Mn-za-m'", 'apply ROT13'), ('sha256sum file', 'fingerprint a file')],
      'fr': [('echo aGk= | base64 -d', 'décoder du base64'), ('xxd -r -p', 'retransformer l\'hexadécimal en octets'), ("tr 'A-Za-z' 'N-ZA-Mn-za-m'", 'appliquer ROT13'), ('sha256sum fichier', 'calculer l\'empreinte d\'un fichier')],
    },
    quiz: {
      'en': Quiz('A password stored in base64 is…', ['safe, it is encrypted', 'readable by anyone who decodes it', 'impossible to recover'], 1, 'base64 is an encoding: decoding needs no key.'),
      'fr': Quiz('Un mot de passe stocké en base64 est…', ['sûr, il est chiffré', 'lisible par quiconque le décode', 'impossible à retrouver'], 1, 'base64 est un encodage : le décoder ne demande aucune clé.'),
    },
  ),
  Lesson(
    id: 'l2-logs', level: 2, skill: 'logs', lab: 'logs-01',
    title: {'en': 'Reading logs like an investigator', 'fr': 'Lire les journaux comme un enquêteur'},
    intro: {
      'en': 'Servers record events in log files: each line has a date, a program and a message. In auth.log, "Failed password" lines followed by an "Accepted password" from the same address often mean a password was guessed. grep, sort and uniq turn thousands of lines into a clear story.',
      'fr': 'Les serveurs notent les événements dans des fichiers journaux : chaque ligne a une date, un programme et un message. Dans auth.log, des lignes « Failed password » suivies d\'un « Accepted password » depuis la même adresse signifient souvent qu\'un mot de passe a été deviné. grep, sort et uniq transforment des milliers de lignes en une histoire claire.',
    },
    commands: {
      'en': [('grep Failed auth.log', 'keep failed logins'), (r"awk '{print $11}' | sort | uniq -c", 'count by a column'), ('grep 203.0.113.77 auth.log', 'everything one address did')],
      'fr': [('grep Failed auth.log', 'garder les connexions ratées'), (r"awk '{print $11}' | sort | uniq -c", 'compter par colonne'), ('grep 203.0.113.77 auth.log', 'tout ce qu\'une adresse a fait')],
    },
    quiz: {
      'en': Quiz('20 failed logins then one success from the same IP suggests…', ['a normal user', 'a guessed password', 'a network outage'], 1, 'Many failures then a success is the signature of brute force.'),
      'fr': Quiz('20 échecs de connexion puis un succès depuis la même IP suggèrent…', ['un utilisateur normal', 'un mot de passe deviné', 'une panne réseau'], 1, 'Beaucoup d\'échecs puis un succès : c\'est la signature de la force brute.'),
    },
  ),
  Lesson(
    id: 'l3-http', level: 3, skill: 'web', lab: 'web-01',
    title: {'en': 'How a website answers', 'fr': 'Comment un site répond'},
    intro: {
      'en': 'A browser sends HTTP requests; the server answers with a status code (200 OK, 404 not found, 403 forbidden) and content. curl shows exactly what is sent and received. robots.txt tells search engines what not to index, so it often lists the pages a site would rather hide.',
      'fr': 'Un navigateur envoie des requêtes HTTP ; le serveur répond avec un code d\'état (200 OK, 404 introuvable, 403 interdit) et un contenu. curl montre exactement ce qui est envoyé et reçu. robots.txt dit aux moteurs de recherche quoi ne pas indexer, et liste donc souvent les pages qu\'un site préfère cacher.',
    },
    commands: {
      'en': [('curl -i http://127.0.0.1:8080/', 'a page and its headers'), ('curl http://127.0.0.1:8080/robots.txt', 'what the site hides from search engines'), ('ss -tlnp', 'which ports are listening')],
      'fr': [('curl -i http://127.0.0.1:8080/', 'une page et ses en-têtes'), ('curl http://127.0.0.1:8080/robots.txt', 'ce que le site cache aux moteurs de recherche'), ('ss -tlnp', 'quels ports sont en écoute')],
    },
    quiz: {
      'en': Quiz('Status 403 means…', ['the page does not exist', 'you are not allowed', 'the server crashed'], 1, '404 is not found; 403 is forbidden; 5xx are server errors.'),
      'fr': Quiz('Le code 403 signifie…', ['la page n\'existe pas', 'tu n\'es pas autorisé', 'le serveur a planté'], 1, '404 : introuvable ; 403 : interdit ; 5xx : erreurs du serveur.'),
    },
  ),
];
