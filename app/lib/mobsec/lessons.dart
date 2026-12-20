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
  /// Optional (newer lessons): what the learner will be able to do, frequent mistakes, and the
  /// lessons this one builds on (ids).
  final Map<String, List<String>> objectives, mistakes;
  final List<String> builds;
  const Lesson({required this.id, required this.level, required this.skill, required this.lab, required this.title,
      required this.intro, required this.commands, required this.quiz, this.objectives = const {}, this.mistakes = const {}, this.builds = const []});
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

  Lesson(
    id: 'l0-what', level: 0, skill: 'linux', lab: 'linux-01',
    title: {'en': 'What is cybersecurity?', 'fr': 'C\'est quoi la cybersécurité ?'},
    intro: {
      'en': 'Cybersecurity protects three things: confidentiality (only the right people read the data), integrity (nobody changes it secretly) and availability (it works when needed). Defenders find weaknesses before attackers do. You learn by practising on systems built for it, like MOBSEC\'s labs: testing anyone else\'s system without written permission is illegal. In a CTF, each challenge hides a flag, MOBSEC{...}, that proves you solved it.',
      'fr': 'La cybersécurité protège trois choses : la confidentialité (seules les bonnes personnes lisent les données), l\'intégrité (personne ne les modifie en secret) et la disponibilité (ça marche quand on en a besoin). Les défenseurs trouvent les failles avant les attaquants. On apprend en s\'entraînant sur des systèmes faits pour ça, comme les labs MOBSEC : tester le système de quelqu\'un d\'autre sans autorisation écrite est illégal. Dans un CTF, chaque défi cache un drapeau, MOBSEC{...}, qui prouve que tu l\'as résolu.',
    },
    commands: {
      'en': [('whoami', 'who you are on this system'), ('uname -a', 'which system you are on'), ('ls /root/labs', 'the labs installed on your phone')],
      'fr': [('whoami', 'qui tu es sur ce système'), ('uname -a', 'sur quel système tu es'), ('ls /root/labs', 'les labs installés sur ton téléphone')],
    },
    quiz: {
      'en': Quiz('Someone changes a bank balance without permission. Which property is broken?', ['Confidentiality', 'Integrity', 'Availability'], 1, 'Integrity means data is not changed secretly.'),
      'fr': Quiz('Quelqu\'un modifie un solde bancaire sans autorisation. Quelle propriété est atteinte ?', ['Confidentialité', 'Intégrité', 'Disponibilité'], 1, 'L\'intégrité, c\'est que les données ne sont pas modifiées en secret.'),
    },
  ),
  Lesson(
    id: 'l0-pipes', level: 0, skill: 'linux', lab: 'linux-04',
    title: {'en': 'Search, filter, count: pipes', 'fr': 'Chercher, filtrer, compter : les pipes'},
    intro: {
      'en': 'Linux tools do one thing each, and | (a pipe) chains them: the output of one becomes the input of the next. grep keeps matching lines, wc -l counts lines, sort sorts, uniq -c counts repeats, head shows the top. With these five you can answer most questions about a file in one line.',
      'fr': 'Les outils Linux font chacun une seule chose, et | (un pipe) les enchaîne : la sortie de l\'un devient l\'entrée du suivant. grep garde les lignes qui correspondent, wc -l compte les lignes, sort trie, uniq -c compte les répétitions, head montre le début. Avec ces cinq-là, on répond en une ligne à la plupart des questions sur un fichier.',
    },
    commands: {
      'en': [('grep -r word .', 'find a word in every file here'), ('grep ERROR app.log | wc -l', 'count the error lines'), ('sort list.txt | uniq -c | sort -rn | head', 'the most frequent lines')],
      'fr': [('grep -r mot .', 'trouver un mot dans tous les fichiers ici'), ('grep ERROR app.log | wc -l', 'compter les lignes d\'erreur'), ('sort liste.txt | uniq -c | sort -rn | head', 'les lignes les plus fréquentes')],
    },
    quiz: {
      'en': Quiz('What does grep ERROR app.log | wc -l print?', ['The error lines', 'The number of error lines', 'The size of app.log'], 1, 'grep keeps the ERROR lines, wc -l counts them.'),
      'fr': Quiz('Qu\'affiche grep ERROR app.log | wc -l ?', ['Les lignes d\'erreur', 'Le nombre de lignes d\'erreur', 'La taille de app.log'], 1, 'grep garde les lignes ERROR, wc -l les compte.'),
    },
  ),
  Lesson(
    id: 'l0-archives', level: 0, skill: 'linux', lab: 'linux-05',
    title: {'en': 'Archives and file types', 'fr': 'Archives et types de fichiers'},
    intro: {
      'en': 'A file\'s name can lie; its content cannot. file reads the first bytes (the "magic number") to tell what a file really is. Archives pack many files into one: .tar (packed), .tar.gz (packed and compressed), .zip. Each has its own command to open it.',
      'fr': 'Le nom d\'un fichier peut mentir ; son contenu, non. file lit les premiers octets (le « nombre magique ») pour dire ce qu\'est vraiment un fichier. Les archives regroupent plusieurs fichiers en un : .tar (regroupé), .tar.gz (regroupé et compressé), .zip. Chacune a sa commande pour l\'ouvrir.',
    },
    commands: {
      'en': [('file mystery', 'what the file really is'), ('tar xf a.tar', 'open a tar'), ('tar xzf a.tar.gz', 'open a compressed tar'), ('unzip a.zip', 'open a zip')],
      'fr': [('file mystere', 'ce qu\'est vraiment le fichier'), ('tar xf a.tar', 'ouvrir un tar'), ('tar xzf a.tar.gz', 'ouvrir un tar compressé'), ('unzip a.zip', 'ouvrir un zip')],
    },
    quiz: {
      'en': Quiz('report.pdf will not open. What do you run first?', ['rm report.pdf', 'file report.pdf', 'cat report.pdf'], 1, 'file tells you what the content really is.'),
      'fr': Quiz('report.pdf ne s\'ouvre pas. Que lances-tu d\'abord ?', ['rm report.pdf', 'file report.pdf', 'cat report.pdf'], 1, 'file te dit ce qu\'est vraiment le contenu.'),
    },
  ),
  Lesson(
    id: 'l0-processes', level: 0, skill: 'linux', lab: 'linux-06',
    title: {'en': 'Processes: what is running', 'fr': 'Les processus : ce qui tourne'},
    intro: {
      'en': 'Every running program is a process with a number (PID), an owner and a command line. ps aux lists them all; anyone on the machine can read the command lines, which is why passwords must never be passed as arguments. kill PID stops a process.',
      'fr': 'Chaque programme en cours est un processus avec un numéro (PID), un propriétaire et une ligne de commande. ps aux les liste tous ; tout le monde sur la machine peut lire les lignes de commande, c\'est pourquoi on ne passe jamais un mot de passe en argument. kill PID arrête un processus.',
    },
    commands: {
      'en': [('ps aux', 'every process and its command'), ('ps aux | grep python3', 'only the python3 ones'), ('kill 1234', 'stop process 1234')],
      'fr': [('ps aux', 'tous les processus et leur commande'), ('ps aux | grep python3', 'seulement ceux de python3'), ('kill 1234', 'arrêter le processus 1234')],
    },
    quiz: {
      'en': Quiz('Why not run mysql -p MyPassword123?', ['It is slower', 'Other users can see it in ps', 'MySQL refuses it'], 1, 'Command lines are visible to every user through ps.'),
      'fr': Quiz('Pourquoi ne pas lancer mysql -p MonMotDePasse123 ?', ['C\'est plus lent', 'Les autres utilisateurs le voient dans ps', 'MySQL le refuse'], 1, 'Les lignes de commande sont visibles par tous via ps.'),
    },
  ),
  Lesson(
    id: 'l1-ports', level: 1, skill: 'networking', lab: 'net-01',
    title: {'en': 'IP addresses and ports', 'fr': 'Adresses IP et ports'},
    intro: {
      'en': 'An IP address finds a machine; a port finds a program on it. 127.0.0.1 is the machine itself: MOBSEC\'s labs listen there, so you practise without touching anyone. A service "listens" on a port; you connect to it with nc, curl or a browser. ss -tln lists the listening ports; nmap scans them from outside.',
      'fr': 'Une adresse IP trouve une machine ; un port trouve un programme sur cette machine. 127.0.0.1, c\'est la machine elle-même : les labs MOBSEC y écoutent, pour s\'entraîner sans toucher personne. Un service « écoute » sur un port ; on s\'y connecte avec nc, curl ou un navigateur. ss -tln liste les ports en écoute ; nmap les analyse depuis l\'extérieur.',
    },
    commands: {
      'en': [('ss -tln', 'listening TCP ports'), ('nmap -sT 127.0.0.1', 'scan this machine (connect scan)'), ('nc 127.0.0.1 9001', 'talk to a service by hand')],
      'fr': [('ss -tln', 'ports TCP en écoute'), ('nmap -sT 127.0.0.1', 'analyser cette machine (par connexion)'), ('nc 127.0.0.1 9001', 'parler à un service à la main')],
    },
    quiz: {
      'en': Quiz('A web server usually listens on port…', ['22', '80 or 443', '25'], 1, '22 is SSH, 25 is mail, 80/443 are HTTP/HTTPS.'),
      'fr': Quiz('Un serveur web écoute en général sur le port…', ['22', '80 ou 443', '25'], 1, '22 c\'est SSH, 25 le courrier, 80/443 HTTP/HTTPS.'),
    },
  ),
  Lesson(
    id: 'l1-dns', level: 1, skill: 'networking', lab: 'mixf-02',
    title: {'en': 'DNS: from names to addresses', 'fr': 'Le DNS : des noms aux adresses'},
    intro: {
      'en': 'Computers talk with IP addresses; people use names. DNS is the internet\'s phone book: it turns example.com into an address. Records have types: A (IPv4 address), AAAA (IPv6), MX (mail server), TXT (free text, often used to prove domain ownership). dig asks DNS servers directly. Attackers abuse DNS for phishing look-alike names; defenders watch DNS logs.',
      'fr': 'Les ordinateurs se parlent avec des adresses IP ; les humains utilisent des noms. Le DNS est l\'annuaire d\'internet : il traduit example.com en adresse. Les enregistrements ont des types : A (adresse IPv4), AAAA (IPv6), MX (serveur de courrier), TXT (texte libre, souvent pour prouver qu\'on possède un domaine). dig interroge directement les serveurs DNS. Les attaquants abusent du DNS avec des noms ressemblants pour le phishing ; les défenseurs surveillent les journaux DNS.',
    },
    commands: {
      'en': [('dig example.com A', 'the IPv4 address (needs internet)'), ('dig example.com MX', 'the mail servers'), ('cat /etc/resolv.conf', 'which DNS server you use')],
      'fr': [('dig example.com A', 'l\'adresse IPv4 (demande internet)'), ('dig example.com MX', 'les serveurs de courrier'), ('cat /etc/resolv.conf', 'quel serveur DNS tu utilises')],
    },
    quiz: {
      'en': Quiz('Which DNS record gives a domain\'s mail server?', ['A', 'MX', 'TXT'], 1, 'MX = mail exchanger.'),
      'fr': Quiz('Quel enregistrement DNS donne le serveur de courrier d\'un domaine ?', ['A', 'MX', 'TXT'], 1, 'MX = mail exchanger.'),
    },
  ),
  Lesson(
    id: 'l1-hashes', level: 1, skill: 'crypto', lab: 'crypto-02',
    title: {'en': 'Hashes: fingerprints of data', 'fr': 'Les empreintes : l\'identité des données'},
    intro: {
      'en': 'A hash function turns any data into a short fixed fingerprint. The same data always gives the same hash; change one byte and the hash changes completely; and you cannot go back from the hash to the data. That is how downloads are checked (compare sha256sum with the published value) and how sites store passwords.',
      'fr': 'Une fonction de hachage transforme n\'importe quelle donnée en une courte empreinte fixe. Les mêmes données donnent toujours la même empreinte ; un seul octet changé et l\'empreinte change complètement ; et on ne peut pas revenir de l\'empreinte aux données. C\'est ainsi qu\'on vérifie les téléchargements (comparer sha256sum à la valeur publiée) et que les sites stockent les mots de passe.',
    },
    commands: {
      'en': [('sha256sum file', 'the SHA-256 fingerprint of a file'), ('echo -n hi | sha256sum', 'the fingerprint of a word'), ('sha256sum * | grep 3a7b', 'which file has this fingerprint')],
      'fr': [('sha256sum fichier', 'l\'empreinte SHA-256 d\'un fichier'), ('echo -n hi | sha256sum', 'l\'empreinte d\'un mot'), ('sha256sum * | grep 3a7b', 'quel fichier a cette empreinte')],
    },
    quiz: {
      'en': Quiz('Two different files have the same SHA-256. This is…', ['normal', 'practically impossible', 'how compression works'], 1, 'Collisions exist in theory but nobody can produce one for SHA-256.'),
      'fr': Quiz('Deux fichiers différents ont le même SHA-256. C\'est…', ['normal', 'pratiquement impossible', 'le principe de la compression'], 1, 'Les collisions existent en théorie mais personne ne sait en produire pour SHA-256.'),
    },
  ),
  Lesson(
    id: 'l2-passwords', level: 2, skill: 'passwords', lab: 'pass-01',
    title: {'en': 'How passwords get cracked', 'fr': 'Comment on casse les mots de passe'},
    intro: {
      'en': 'Sites store a hash of your password, not the password. If the hashes leak, attackers try words from huge lists (wordlists) and compare hashes: a common password falls in seconds. Defences: long unique passwords, a password manager, and on the server side slow salted hashes (bcrypt, argon2) instead of MD5.',
      'fr': 'Les sites stockent une empreinte de ton mot de passe, pas le mot de passe. Si les empreintes fuient, les attaquants essaient les mots d\'énormes listes (dictionnaires) et comparent les empreintes : un mot de passe courant tombe en quelques secondes. Défenses : des mots de passe longs et uniques, un gestionnaire de mots de passe, et côté serveur des empreintes lentes et salées (bcrypt, argon2) au lieu de MD5.',
    },
    commands: {
      'en': [('john --format=raw-md5 --wordlist=words.txt hash.txt', 'dictionary attack on MD5 hashes'), ('john --show --format=raw-md5 hash.txt', 'show cracked passwords')],
      'fr': [('john --format=raw-md5 --wordlist=words.txt hash.txt', 'attaque par dictionnaire sur des empreintes MD5'), ('john --show --format=raw-md5 hash.txt', 'afficher les mots de passe trouvés')],
    },
    quiz: {
      'en': Quiz('Which password resists a wordlist attack best?', ['sunshine2024', 'Nouakchott!', 'correct-horse-battery-staple-91'], 2, 'Length and unpredictability beat substitutions of common words.'),
      'fr': Quiz('Quel mot de passe résiste le mieux à une attaque par dictionnaire ?', ['sunshine2024', 'Nouakchott!', 'cheval-correct-batterie-agrafe-91'], 2, 'La longueur et l\'imprévisibilité battent les variantes de mots courants.'),
    },
  ),
  Lesson(
    id: 'l2-bruteforce', level: 2, skill: 'passwords', lab: 'pass-02',
    title: {'en': 'Online brute force, and how to stop it', 'fr': 'La force brute en ligne, et comment l\'arrêter'},
    intro: {
      'en': 'Without the hash, an attacker can still try passwords against the login itself. hydra automates this for many protocols. It is noisy: hundreds of failed logins in the logs. Defences: rate limiting, account lockout, two-factor authentication, and never leaving default passwords on routers and cameras.',
      'fr': 'Sans l\'empreinte, un attaquant peut quand même essayer des mots de passe sur la page de connexion. hydra automatise cela pour de nombreux protocoles. C\'est bruyant : des centaines d\'échecs dans les journaux. Défenses : limiter les tentatives, bloquer le compte, la double authentification, et ne jamais laisser les mots de passe par défaut des routeurs et caméras.',
    },
    commands: {
      'en': [('hydra -l admin -P words.txt -s 8081 127.0.0.1 http-get /', 'try every password of the list'), ('curl -u admin:PASSWORD http://127.0.0.1:8081/', 'log in with the one found')],
      'fr': [('hydra -l admin -P words.txt -s 8081 127.0.0.1 http-get /', 'essayer chaque mot de passe de la liste'), ('curl -u admin:MOTDEPASSE http://127.0.0.1:8081/', 'se connecter avec celui trouvé')],
    },
    quiz: {
      'en': Quiz('Which defence makes online brute force impractical?', ['A longer username', 'Rate limiting and lockout', 'HTTPS'], 1, 'Few tries per minute means a wordlist takes years.'),
      'fr': Quiz('Quelle défense rend la force brute en ligne impraticable ?', ['Un nom d\'utilisateur plus long', 'Limiter les tentatives et bloquer', 'HTTPS'], 1, 'Peu d\'essais par minute : un dictionnaire prendrait des années.'),
    },
  ),
  Lesson(
    id: 'l2-sqli', level: 2, skill: 'web', lab: 'logs-02',
    title: {'en': 'SQL injection, seen from the logs', 'fr': 'L\'injection SQL, vue depuis les journaux'},
    intro: {
      'en': 'When an application glues user input into a database query, the input can change the query: ?id=3 UNION SELECT password FROM users asks for passwords. The fix is parameterised queries. Defenders spot attempts in web logs: SQL words (UNION, SELECT, OR 1=1, quotes) inside URLs, often with error codes 500.',
      'fr': 'Quand une application colle l\'entrée d\'un utilisateur dans une requête de base de données, l\'entrée peut modifier la requête : ?id=3 UNION SELECT password FROM users demande les mots de passe. La correction : des requêtes paramétrées. Les défenseurs repèrent les tentatives dans les journaux web : des mots SQL (UNION, SELECT, OR 1=1, apostrophes) dans les URL, souvent avec des codes d\'erreur 500.',
    },
    commands: {
      'en': [('grep -i "union\\|select" access.log', 'SQL words in requests'), ("awk '{print \$1}' access.log | sort | uniq -c | sort -rn", 'requests per IP')],
      'fr': [('grep -i "union\\|select" access.log', 'des mots SQL dans les requêtes'), ("awk '{print \$1}' access.log | sort | uniq -c | sort -rn", 'requêtes par IP')],
    },
    quiz: {
      'en': Quiz('What really fixes SQL injection?', ['Hiding error messages', 'Parameterised queries', 'Blocking the word SELECT'], 1, 'Parameters keep data from ever being read as SQL.'),
      'fr': Quiz('Qu\'est-ce qui corrige vraiment l\'injection SQL ?', ['Cacher les messages d\'erreur', 'Les requêtes paramétrées', 'Bloquer le mot SELECT'], 1, 'Avec des paramètres, les données ne sont jamais lues comme du SQL.'),
    },
  ),
  Lesson(
    id: 'l3-cookies', level: 3, skill: 'web', lab: 'web-04',
    title: {'en': 'Headers and cookies', 'fr': 'En-têtes et cookies'},
    intro: {
      'en': 'Every HTTP response carries headers before the page: server name, cookies to store, security policies. Developers sometimes leave debug values there. Cookies come back with every request, and the client controls them completely: a server must never trust a cookie like role=user to decide who is admin.',
      'fr': 'Chaque réponse HTTP porte des en-têtes avant la page : nom du serveur, cookies à enregistrer, politiques de sécurité. Les développeurs y laissent parfois des valeurs de débogage. Les cookies reviennent à chaque requête, et le client les contrôle entièrement : un serveur ne doit jamais faire confiance à un cookie comme role=user pour décider qui est admin.',
    },
    commands: {
      'en': [('curl -i http://127.0.0.1:8083/', 'headers and page'), ('curl -b "role=admin" http://127.0.0.1:8084/', 'send a cookie of your choice')],
      'fr': [('curl -i http://127.0.0.1:8083/', 'en-têtes et page'), ('curl -b "role=admin" http://127.0.0.1:8084/', 'envoyer un cookie de ton choix')],
    },
    quiz: {
      'en': Quiz('Where should "is this user admin?" be decided?', ['In a cookie', 'On the server, from the session', 'In the page\'s JavaScript'], 1, 'Anything the client sends can be changed by the client.'),
      'fr': Quiz('Où doit-on décider « cet utilisateur est-il admin ? »', ['Dans un cookie', 'Sur le serveur, à partir de la session', 'Dans le JavaScript de la page'], 1, 'Tout ce que le client envoie peut être modifié par le client.'),
    },
  ),
  Lesson(
    id: 'l3-enum', level: 3, skill: 'web', lab: 'web-02',
    title: {'en': 'Finding hidden content', 'fr': 'Trouver le contenu caché'},
    intro: {
      'en': 'A page that is not linked is not secret: if it exists, it can be found. Testers try common names from wordlists (backup, admin, old…) and watch the status codes: 200 means found, 404 not found, 403 exists but forbidden. ffuf does this fast. The defence is to not publish what should not be public.',
      'fr': 'Une page non liée n\'est pas secrète : si elle existe, on peut la trouver. Les testeurs essaient des noms courants de listes (backup, admin, old…) et regardent les codes : 200 trouvé, 404 introuvable, 403 existe mais interdit. ffuf le fait vite. La défense : ne pas publier ce qui ne doit pas être public.',
    },
    commands: {
      'en': [('ffuf -u http://127.0.0.1:8082/FUZZ/ -w paths.txt -mc 200', 'try every name, keep the 200s'), ('curl -s -o /dev/null -w "%{http_code}" URL', 'just the status code')],
      'fr': [('ffuf -u http://127.0.0.1:8082/FUZZ/ -w paths.txt -mc 200', 'essayer chaque nom, garder les 200'), ('curl -s -o /dev/null -w "%{http_code}" URL', 'seulement le code d\'état')],
    },
    quiz: {
      'en': Quiz('ffuf reports /old-backup/ with status 200. It means…', ['the folder exists and is readable', 'the server crashed', 'access is forbidden'], 0, '200 = OK.'),
      'fr': Quiz('ffuf signale /old-backup/ avec le code 200. Ça veut dire…', ['le dossier existe et se lit', 'le serveur a planté', 'l\'accès est interdit'], 0, '200 = OK.'),
    },
  ),
  Lesson(
    id: 'l4-traffic', level: 4, skill: 'networking', lab: 'net-02',
    title: {'en': 'Reading network traffic', 'fr': 'Lire le trafic réseau'},
    intro: {
      'en': 'A packet capture (.pcap) records what crossed the network. Anything sent without encryption, such as HTTP, FTP or Telnet, can be read in it, passwords included. That is why HTTPS matters. On an unrooted phone you cannot capture live, but you can analyse captures with tcpdump -r or tshark -r.',
      'fr': 'Une capture de paquets (.pcap) enregistre ce qui a traversé le réseau. Tout ce qui est envoyé sans chiffrement, comme HTTP, FTP ou Telnet, s\'y lit, mots de passe compris. C\'est pour ça que HTTPS compte. Sur un téléphone non rooté on ne peut pas capturer en direct, mais on peut analyser des captures avec tcpdump -r ou tshark -r.',
    },
    commands: {
      'en': [('tcpdump -r capture.pcap -n', 'one line per packet'), ('tcpdump -r capture.pcap -A', 'packet contents as text'), ('strings capture.pcap', 'readable text, without any analyser')],
      'fr': [('tcpdump -r capture.pcap -n', 'une ligne par paquet'), ('tcpdump -r capture.pcap -A', 'le contenu des paquets en texte'), ('strings capture.pcap', 'le texte lisible, sans analyseur')],
    },
    quiz: {
      'en': Quiz('A login form posts over http:// on public Wi-Fi. Who can read the password?', ['Nobody', 'Anyone capturing the traffic', 'Only the server'], 1, 'Without TLS the password crosses the network in clear text.'),
      'fr': Quiz('Un formulaire de connexion envoie en http:// sur un Wi-Fi public. Qui peut lire le mot de passe ?', ['Personne', 'Quiconque capture le trafic', 'Seulement le serveur'], 1, 'Sans TLS, le mot de passe traverse le réseau en clair.'),
    },
  ),
  Lesson(
    id: 'l6-files', level: 6, skill: 'forensics', lab: 'forensics-02',
    title: {'en': 'Files that lie about themselves', 'fr': 'Les fichiers qui mentent'},
    intro: {
      'en': 'Investigators never trust a file\'s name or extension. They check its real type (file, magic bytes with xxd | head), its metadata (exiftool: author, dates, GPS), and the text hidden inside binaries (strings). Malware often hides behind a harmless-looking name like invoice.pdf.exe.',
      'fr': 'Les enquêteurs ne font jamais confiance au nom ni à l\'extension d\'un fichier. Ils vérifient son vrai type (file, octets magiques avec xxd | head), ses métadonnées (exiftool : auteur, dates, GPS) et le texte caché dans les binaires (strings). Les logiciels malveillants se cachent souvent derrière un nom anodin comme facture.pdf.exe.',
    },
    commands: {
      'en': [('file report.pdf', 'real type'), ('xxd report.pdf | head -2', 'first bytes: PK means zip, %PDF means PDF'), ('exiftool photo.jpg', 'metadata'), ('strings program | less', 'text inside a binary')],
      'fr': [('file report.pdf', 'vrai type'), ('xxd report.pdf | head -2', 'premiers octets : PK veut dire zip, %PDF veut dire PDF'), ('exiftool photo.jpg', 'métadonnées'), ('strings programme | less', 'le texte dans un binaire')],
    },
    quiz: {
      'en': Quiz('A file starts with the bytes "PK". It is probably…', ['a PDF', 'a zip archive', 'an image'], 1, 'PK are the initials of Phil Katz, the author of the zip format.'),
      'fr': Quiz('Un fichier commence par les octets « PK ». C\'est probablement…', ['un PDF', 'une archive zip', 'une image'], 1, 'PK sont les initiales de Phil Katz, l\'auteur du format zip.'),
    },
  ),
  Lesson(
    id: 'l2-osint-metadata', level: 2, skill: 'osint', lab: 'osint-01',
    title: {'en': 'Open sources and metadata', 'fr': 'Sources ouvertes et métadonnées'},
    intro: {
      'en': 'OSINT (open-source intelligence) answers questions from public information. Files carry metadata: a photo can keep where and when it was taken, a document its author. Metadata is evidence to corroborate, not proof: it can be stripped or forged. MOBSEC\'s OSINT labs use fictional people and places only.',
      'fr': 'L\'OSINT (renseignement en sources ouvertes) répond à des questions à partir d\'informations publiques. Les fichiers portent des métadonnées : une photo peut garder où et quand elle a été prise, un document son auteur. Les métadonnées sont un indice à recouper, pas une preuve : on peut les effacer ou les falsifier. Les labs OSINT de MOBSEC n\'utilisent que des personnes et lieux fictifs.',
    },
    commands: {
      'en': [('exiftool photo.png', 'show every metadata field'), ('strings photo.png | grep GPS', 'find text such as coordinates'), ('grep -i name file.json', 'search a dataset')],
      'fr': [('exiftool photo.png', 'afficher toutes les métadonnées'), ('strings photo.png | grep GPS', 'trouver du texte comme des coordonnées'), ('grep -i nom fichier.json', 'chercher dans un jeu de données')],
    },
    quiz: {
      'en': Quiz('A photo\'s GPS metadata says it was taken far from where its author claims. What do you conclude?', ['The author lied, case closed', 'It is evidence to corroborate with other sources', 'Metadata is always fake'], 1, 'Metadata can be wrong or forged: cross-check it before concluding.'),
      'fr': Quiz('Les métadonnées GPS d\'une photo la placent loin de là où son auteur dit être. Que conclure ?', ['L\'auteur a menti, affaire close', 'C\'est un indice à recouper avec d\'autres sources', 'Les métadonnées sont toujours fausses'], 1, 'Les métadonnées peuvent être fausses ou falsifiées : recoupe avant de conclure.'),
    },
  ),
  Lesson(
    id: 'l3-mobile', level: 3, skill: 'mobile', lab: 'mob-01',
    title: {'en': 'Inside an Android app', 'fr': 'Dans une app Android'},
    intro: {
      'en': 'An APK is a zip: the manifest (AndroidManifest.xml) declares the app\'s components and permissions; resources hold its texts. A component with android:exported="true" can be started by any other app: fine for the launcher, dangerous for an admin screen. Apps store settings in shared_prefs XML files; base64 there is encoding, not protection.',
      'fr': 'Un APK est un zip : le manifeste (AndroidManifest.xml) déclare les composants et permissions de l\'app ; les ressources contiennent ses textes. Un composant android:exported="true" peut être lancé par n\'importe quelle autre app : normal pour le lanceur, dangereux pour un écran d\'administration. Les apps rangent leurs réglages dans des fichiers XML shared_prefs ; du base64 y est un encodage, pas une protection.',
    },
    commands: {
      'en': [('unzip -o app.apk -d app', 'open the APK'), ('grep -n \'exported="true"\' app/AndroidManifest.xml', 'components other apps can start'), ('grep -r token shared_prefs/', 'look for stored secrets'), ('echo VALUE | base64 -d', 'decode base64')],
      'fr': [('unzip -o app.apk -d app', 'ouvrir l\'APK'), ('grep -n \'exported="true"\' app/AndroidManifest.xml', 'composants que d\'autres apps peuvent lancer'), ('grep -r token shared_prefs/', 'chercher des secrets stockés'), ('echo VALEUR | base64 -d', 'décoder du base64')],
    },
    quiz: {
      'en': Quiz('Which component may safely be exported without a permission?', ['The launcher activity', 'An admin panel activity', 'A service that deletes data'], 0, 'The launcher must be reachable; everything sensitive should not be exported, or require a permission.'),
      'fr': Quiz('Quel composant peut être exporté sans permission sans risque ?', ['L\'activité de lancement', 'Une activité d\'administration', 'Un service qui supprime des données'], 0, 'Le lanceur doit être accessible ; tout ce qui est sensible ne doit pas être exporté, ou exiger une permission.'),
    },
  ),
  Lesson(
    id: 'l4-containers', level: 4, skill: 'containers', lab: 'cont-01',
    title: {'en': 'Containers: layers and isolation', 'fr': 'Conteneurs : couches et isolation'},
    intro: {
      'en': 'A container image is a stack of tar layers; a later layer can hide a file (a whiteout) but the earlier layer still contains it, so a secret copied into an image stays in it. Isolation comes from namespaces and dropped Linux capabilities: privileged mode, cap_add: SYS_ADMIN or the Docker socket mounted inside give a container power over the host. (MOBSEC has no Docker on the phone: you analyse saved images and compose files.)',
      'fr': 'Une image de conteneur est une pile de couches tar ; une couche suivante peut cacher un fichier (un « whiteout ») mais la couche d\'avant le contient encore : un secret copié dans une image y reste. L\'isolation vient des espaces de noms et des capacités Linux retirées : le mode privilégié, cap_add: SYS_ADMIN ou le socket Docker monté dedans donnent au conteneur du pouvoir sur l\'hôte. (MOBSEC n\'a pas Docker sur le téléphone : tu analyses des images enregistrées et des fichiers compose.)',
    },
    commands: {
      'en': [('tar xf image.tar -C img', 'unpack a docker save archive'), ('jq . img/manifest.json', 'layer order'), ('tar tf layer.tar', 'list a layer'), ('grep -n privileged docker-compose.yml', 'find dangerous settings')],
      'fr': [('tar xf image.tar -C img', 'déballer une archive docker save'), ('jq . img/manifest.json', 'ordre des couches'), ('tar tf couche.tar', 'lister une couche'), ('grep -n privileged docker-compose.yml', 'trouver les réglages dangereux')],
    },
    quiz: {
      'en': Quiz('A Dockerfile copies .env, then a later step runs rm .env. Is the secret gone from the image?', ['Yes, rm deleted it', 'No, the earlier layer still contains it', 'Only if the image is compressed'], 1, 'rm adds a whiteout in a new layer; the layer that added .env is unchanged.'),
      'fr': Quiz('Un Dockerfile copie .env, puis une étape suivante fait rm .env. Le secret a-t-il disparu de l\'image ?', ['Oui, rm l\'a supprimé', 'Non, la couche d\'avant le contient encore', 'Seulement si l\'image est compressée'], 1, 'rm ajoute un « whiteout » dans une nouvelle couche ; celle qui a ajouté .env ne change pas.'),
    },
  ),
  Lesson(
    id: 'l4-malware-triage', level: 4, skill: 'malware', lab: 'mal-01',
    title: {'en': 'Malware triage without running it', 'fr': 'Trier un malware sans le lancer'},
    intro: {
      'en': 'Static analysis studies a suspicious file without running it: read scripts, decode their layers (base64, gzip) into a file instead of executing them, list readable strings, and compute hashes to compare with threat feeds. What you extract (hosts, hashes, file names) are indicators of compromise (IOCs). MOBSEC\'s samples are inert training files.',
      'fr': 'L\'analyse statique étudie un fichier suspect sans le lancer : lire les scripts, décoder leurs couches (base64, gzip) dans un fichier au lieu de les exécuter, lister les textes lisibles, calculer des empreintes pour les comparer à des flux de menaces. Ce que tu extrais (hôtes, empreintes, noms de fichiers) sont des indicateurs de compromission (IOC). Les échantillons de MOBSEC sont des fichiers d\'entraînement inertes.',
    },
    commands: {
      'en': [('cat suspicious.sh', 'read, never run'), ('echo DATA | base64 -d | gunzip > stage2.txt', 'decode a layer into a file'), ('strings sample.bin', 'readable text inside a binary'), ('sha256sum sample.bin', 'fingerprint to compare with a feed')],
      'fr': [('cat suspect.sh', 'lire, ne jamais lancer'), ('echo DONNEES | base64 -d | gunzip > etape2.txt', 'décoder une couche dans un fichier'), ('strings echantillon.bin', 'texte lisible dans un binaire'), ('sha256sum echantillon.bin', 'empreinte à comparer à un flux')],
    },
    quiz: {
      'en': Quiz('A script ends with eval "\$(echo \$P | base64 -d)". How do you see what it would run?', ['Run it in the terminal', 'Decode \$P yourself into a file and read it', 'Rename it to .txt'], 1, 'Reproduce the decoding without eval: you read the next stage instead of executing it.'),
      'fr': Quiz('Un script se termine par eval "\$(echo \$P | base64 -d)". Comment voir ce qu\'il exécuterait ?', ['Le lancer dans le terminal', 'Décoder \$P toi-même dans un fichier et le lire', 'Le renommer en .txt'], 1, 'Reproduis le décodage sans eval : tu lis l\'étape suivante au lieu de l\'exécuter.'),
    },
  ),
  Lesson(
    id: 'l3-soc', level: 3, skill: 'soc', lab: 'soc-02',
    title: {'en': 'The SOC: defending in real time', 'fr': 'Le SOC : défendre en temps réel'},
    intro: {
      'en': 'A Security Operations Center (SOC) is a defensive team: it monitors an organisation\'s systems, triages alerts, investigates and responds. It is not a red team, which plays the attacker in authorised exercises; purple teaming is when both work together to improve detection. An alert is a question, not a verdict: the analyst enriches it with context (assets, tickets, travel, VPN) and decides: true positive (real malicious or unauthorised activity), false positive (the rule fired on benign activity) or benign true positive (the rule was right, the activity is allowed). Then: close, escalate, or open an incident, and write down why.',
      'fr': 'Un SOC (centre des opérations de sécurité) est une équipe défensive : il surveille les systèmes, trie les alertes, enquête et répond. Ce n\'est pas une red team, qui joue l\'attaquant lors d\'exercices autorisés ; le purple teaming, c\'est les deux ensemble pour améliorer la détection. Une alerte est une question, pas un verdict : l\'analyste l\'enrichit de contexte (machines, tickets, déplacements, VPN) et décide : vrai positif (activité malveillante ou non autorisée), faux positif (la règle s\'est déclenchée sur du bénin) ou vrai positif bénin (la règle a raison, l\'activité est permise). Puis : clôturer, escalader ou ouvrir un incident, en écrivant pourquoi.',
    },
    commands: {
      'en': [('jq -c . alerts.jsonl', 'one alert per line'), ('jq -r \'.user\' alerts.jsonl | sort | uniq -c', 'alerts per user'), ('grep -ri chloe context/', 'everything known about one user')],
      'fr': [('jq -c . alerts.jsonl', 'une alerte par ligne'), ('jq -r \'.user\' alerts.jsonl | sort | uniq -c', 'alertes par utilisateur'), ('grep -ri chloe context/', 'tout ce qu\'on sait sur un utilisateur')],
    },
    quiz: {
      'en': Quiz('A port-scan alert comes from the company\'s scheduled vulnerability scanner. It is…', ['a true positive to escalate', 'a benign true positive (or false positive) to document and tune', 'proof of an attack'], 1, 'The activity is real but authorised: document it and tune the rule (an exception for the scanner during its window).'),
      'fr': Quiz('Une alerte de scan de ports vient du scanner de vulnérabilités planifié. C\'est…', ['un vrai positif à escalader', 'un vrai positif bénin (ou faux positif) à documenter et régler', 'la preuve d\'une attaque'], 1, 'L\'activité est réelle mais autorisée : documente-la et règle la règle (exception pour le scanner pendant sa fenêtre).'),
    },
  ),
  Lesson(
    id: 'l4-soc-investigation', level: 4, skill: 'soc', lab: 'soc-03',
    title: {'en': 'Investigating: correlate, timeline, report', 'fr': 'Enquêter : corréler, chronologie, rapport'},
    intro: {
      'en': 'One source rarely tells the story. Correlate on shared keys (host, user, address, time) across mail, endpoint, proxy, VPN and authentication logs, and build a single sorted timeline. Then classify the incident from what you can prove (initial access, what was executed, persistence, what left), decide containment (isolate, disable, block) before eradication (remove persistence, rotate secrets), and write a report: summary, classification, timeline, affected assets, evidence with sources, actions, lessons. Say what you could not establish.',
      'fr': 'Une source raconte rarement toute l\'histoire. Corrèle sur des clés communes (machine, utilisateur, adresse, heure) entre mail, poste, proxy, VPN et authentification, et bâtis une seule chronologie triée. Puis classe l\'incident d\'après ce que tu peux prouver (accès initial, exécution, persistance, ce qui est sorti), décide du confinement (isoler, désactiver, bloquer) avant l\'éradication (retirer la persistance, changer les secrets), et rédige un rapport : résumé, classification, chronologie, actifs touchés, preuves et sources, actions, leçons. Dis ce que tu n\'as pas pu établir.',
    },
    commands: {
      'en': [('grep -h WS-17 *.log | sort', 'one host across sources, in time order'), ('jq -r \'[.time,.parent,.process,.cmdline]|@tsv\' edr_events.jsonl', 'process chain as a table'), ('crontab -l', 'scheduled jobs of the current user')],
      'fr': [('grep -h WS-17 *.log | sort', 'une machine sur toutes les sources, dans l\'ordre'), ('jq -r \'[.time,.parent,.process,.cmdline]|@tsv\' edr_events.jsonl', 'la chaîne de processus en tableau'), ('crontab -l', 'tâches planifiées de l\'utilisateur')],
    },
    quiz: {
      'en': Quiz('An infected laptop is still beaconing. What comes first?', ['reimage it immediately', 'contain it (isolate the host, block the destination), preserve evidence, then eradicate', 'wait to collect more data'], 1, 'Containment stops the damage while keeping evidence; eradication and recovery follow.'),
      'fr': Quiz('Un portable infecté émet encore des balises. Que faire d\'abord ?', ['le réinstaller tout de suite', 'le confiner (isoler, bloquer la destination), préserver les preuves, puis éradiquer', 'attendre pour collecter plus de données'], 1, 'Le confinement arrête les dégâts en gardant les preuves ; éradication et reprise suivent.'),
    },
  ),
  Lesson(
    id: 'l4-detection', level: 4, skill: 'detection', lab: 'det-01',
    title: {'en': 'Detection engineering: rules that hold up', 'fr': 'Ingénierie de détection : des règles qui tiennent'},
    intro: {
      'en': 'A detection rule turns knowledge of an attack behaviour into an alert. It is judged on precision (how many alerts are real) and recall (how many attacks it catches). Describe the behaviour, not one incident\'s details: an IP list or one parent process passes yesterday\'s data and misses tomorrow\'s. Thresholds (N events from one source within S seconds) separate attacks from noise. Tune on development data and measure once on held-out data you never tuned on, or you are fooling yourself. MOBSEC\'s mdetect rules: where <field> <op> <value>, and count by <field> >= N within S.',
      'fr': 'Une règle de détection transforme la connaissance d\'un comportement d\'attaque en alerte. On la juge sur la précision (combien d\'alertes sont réelles) et le rappel (combien d\'attaques elle attrape). Décris le comportement, pas les détails d\'un incident : une liste d\'IP ou un processus parent passe les données d\'hier et manque celles de demain. Les seuils (N événements d\'une source en S secondes) séparent l\'attaque du bruit. Règle sur des données de développement et mesure une fois sur des données tenues à part, sinon tu te trompes toi-même. Règles mdetect de MOBSEC : where <champ> <op> <valeur>, et count by <champ> >= N within S.',
    },
    commands: {
      'en': [('python3 mdetect.py check rule.txt', 'score on dev, completion code on held-out test'), ('python3 mdetect.py explain rule.txt dev.jsonl d0007', 'why one event alerted or not'), ('python3 mdetect.py run rule.txt dev.jsonl', 'list the alerts')],
      'fr': [('python3 mdetect.py check rule.txt', 'score sur dev, code de fin sur le test tenu à part'), ('python3 mdetect.py explain rule.txt dev.jsonl d0007', 'pourquoi un événement a alerté ou non'), ('python3 mdetect.py run rule.txt dev.jsonl', 'lister les alertes')],
    },
    quiz: {
      'en': Quiz('Your rule has 0 false positives on dev because it names today\'s attacker IPs. On new data it will probably…', ['work just as well', 'miss attacks from other addresses (overfitting)', 'alert on everything'], 1, 'A rule fitted to one incident\'s details does not generalise: test it on held-out data.'),
      'fr': Quiz('Ta règle a 0 faux positif sur dev car elle nomme les IP de l\'attaquant du jour. Sur de nouvelles données, elle va probablement…', ['marcher aussi bien', 'manquer les attaques d\'autres adresses (surapprentissage)', 'alerter sur tout'], 1, 'Une règle ajustée aux détails d\'un incident ne se généralise pas : teste-la sur des données tenues à part.'),
    },
  ),
  Lesson(
    id: 'l0-principles', level: 0, skill: 'linux', lab: 'fnd-01',
    title: {'en': 'Security principles and threat modelling', 'fr': 'Principes de sécurité et modélisation des menaces'},
    intro: {'en': 'Security protects three properties of information: confidentiality (only the right people read it), integrity (nobody changes it unnoticed) and availability (it is there when needed). An asset is what you protect; a threat is who or what could harm it; a vulnerability is a weakness a threat can use; risk is how likely and how bad that would be. Threat modelling asks four questions before anything breaks: what are we building, what can go wrong, what will we do about it, did we do a good job? Two principles answer many of them: least privilege (each account gets only what it needs) and defence in depth (several independent layers, so one failure is not a disaster).', 'fr': 'La sécurité protège trois propriétés de l\'information : la confidentialité (seules les bonnes personnes la lisent), l\'intégrité (personne ne la modifie sans qu\'on le voie) et la disponibilité (elle est là quand il faut). Un actif est ce qu\'on protège ; une menace est qui ou quoi pourrait lui nuire ; une vulnérabilité est une faiblesse qu\'une menace peut utiliser ; le risque, c\'est la probabilité et la gravité. Modéliser les menaces, c\'est poser quatre questions avant que tout casse : que construit-on, qu\'est-ce qui peut mal tourner, que fait-on contre, l\'a-t-on bien fait ? Deux principes répondent à beaucoup : le moindre privilège (chaque compte n\'a que ce dont il a besoin) et la défense en profondeur (plusieurs couches indépendantes, pour qu\'une défaillance ne soit pas un désastre).'},
    commands: {'en': [('cat app.md', 'read what the system is and what it protects'), ('cat permissions.csv', 'what each role is actually allowed'), ('grep notes permissions.csv', 'who can touch the most sensitive asset')], 'fr': [('cat app.md', 'lire ce qu\'est le système et ce qu\'il protège'), ('cat permissions.csv', 'ce que chaque rôle peut réellement faire'), ('grep notes permissions.csv', 'qui peut toucher l\'actif le plus sensible')]},
    quiz: {'en': Quiz('A receptionist account can read every medical note although its job never needs it. Which principle is broken?', ['availability', 'least privilege', 'defence in depth'], 1, 'Granting more than the job needs breaks least privilege.'), 'fr': Quiz('Un compte d\'accueil peut lire toutes les notes médicales alors que son travail n\'en a jamais besoin. Quel principe est rompu ?', ['la disponibilité', 'le moindre privilège', 'la défense en profondeur'], 1, 'Donner plus que ce que le travail demande rompt le moindre privilège.')},
    objectives: {'en': ['name the asset, threat, vulnerability and risk in a scenario', 'explain confidentiality, integrity and availability', 'apply least privilege to a list of roles'], 'fr': ['nommer l\'actif, la menace, la vulnérabilité et le risque d\'un scénario', 'expliquer confidentialité, intégrité et disponibilité', 'appliquer le moindre privilège à une liste de rôles']},
    mistakes: {'en': ['thinking of security as one tool to install rather than properties to protect', 'protecting everything equally instead of the most valuable assets first'], 'fr': ['voir la sécurité comme un outil à installer plutôt que des propriétés à protéger', 'tout protéger pareil au lieu des actifs les plus précieux d\'abord']},
    builds: ['l0-what'],
  ),
  Lesson(
    id: 'l0-safety', level: 0, skill: 'linux', lab: 'linux-01',
    title: {'en': 'Working safely and legally', 'fr': 'Travailler de façon sûre et légale'},
    intro: {'en': 'Security skills are dual-use: the same command that audits your own server attacks someone else\'s. The rule is simple: only test systems you own or have written permission to test, within the agreed scope and time. MOBSEC\'s labs run on 127.0.0.1 inside the app, with synthetic data and inert samples, so you can practise without harming anyone. Outside the app: use your own isolated lab machines, never real malware on your daily computer, and report vulnerabilities you find to the owner privately (responsible disclosure). Professionals write down their authorisation and their actions; that record protects them.', 'fr': 'Les compétences en sécurité sont à double usage : la même commande qui audite ton serveur attaque celui d\'un autre. La règle est simple : ne teste que des systèmes qui t\'appartiennent ou pour lesquels tu as une autorisation écrite, dans le périmètre et la période convenus. Les labs de MOBSEC tournent sur 127.0.0.1 dans l\'app, avec des données synthétiques et des échantillons inertes : tu t\'entraînes sans nuire à personne. Hors de l\'app : utilise tes propres machines de labo isolées, jamais de vrai malware sur ton ordinateur de tous les jours, et signale en privé au propriétaire les failles trouvées (divulgation responsable). Les professionnels notent leur autorisation et leurs actions ; cette trace les protège.'},
    commands: {'en': [('ip addr', 'see which network this machine is on'), ('cat /root/labs/linux-01/README.txt', 'a lab\'s own description of its scope')], 'fr': [('ip addr', 'voir sur quel réseau est cette machine'), ('cat /root/labs/linux-01/README.txt', 'la description du périmètre d\'un lab')]},
    quiz: {'en': Quiz('A friend asks you to \'test\' their company\'s website from home without telling the company. What do you do?', ['go ahead, they work there', 'decline: only the owner can authorise a test, in writing', 'test only the login page'], 1, 'Authorisation must come from the system\'s owner and define the scope.'), 'fr': Quiz('Un ami te demande de « tester » le site de son entreprise depuis chez toi sans prévenir l\'entreprise. Que fais-tu ?', ['j\'y vais, il y travaille', 'je refuse : seul le propriétaire peut autoriser un test, par écrit', 'je teste seulement la page de connexion'], 1, 'L\'autorisation doit venir du propriétaire du système et définir le périmètre.')},
    objectives: {'en': ['tell an authorised test from an attack', 'keep practice inside isolated labs', 'report a finding responsibly'], 'fr': ['distinguer un test autorisé d\'une attaque', 'garder la pratique dans des labos isolés', 'signaler une découverte de façon responsable']},
    mistakes: {'en': ['assuming public means permitted', 'running unknown samples on a personal computer'], 'fr': ['croire que public veut dire autorisé', 'exécuter des échantillons inconnus sur un ordinateur personnel']},
    builds: ['l0-what'],
  ),
  Lesson(
    id: 'l1-authz', level: 1, skill: 'web', lab: 'fnd-01',
    title: {'en': 'Authentication and authorisation', 'fr': 'Authentification et autorisation'},
    intro: {'en': 'Authentication answers \'who are you?\': a password (something you know), a phone or key (something you have), a fingerprint (something you are); two of them together are multi-factor authentication. Authorisation answers \'what may you do?\': once the app knows who you are, every action must be checked against your role or ownership. A session (often a cookie or token) carries your authenticated identity between requests; if the server trusts it without checking, anyone who changes or steals it becomes you. Many real breaches are authorisation failures: a logged-in user reading someone else\'s data because the server only checked that they were logged in.', 'fr': 'L\'authentification répond à « qui es-tu ? » : un mot de passe (ce que tu sais), un téléphone ou une clé (ce que tu as), une empreinte (ce que tu es) ; deux ensemble font une authentification multifacteur. L\'autorisation répond à « que peux-tu faire ? » : une fois l\'identité connue, chaque action doit être vérifiée selon ton rôle ou ce qui t\'appartient. Une session (souvent un cookie ou un jeton) transporte ton identité entre les requêtes ; si le serveur la croit sans vérifier, quiconque la modifie ou la vole devient toi. Beaucoup de fuites réelles sont des échecs d\'autorisation : un utilisateur connecté lit les données d\'un autre parce que le serveur vérifiait seulement qu\'il était connecté.'},
    commands: {'en': [('cat permissions.csv', 'an access matrix: role → action'), ('grep receptionist permissions.csv', 'everything one role may do')], 'fr': [('cat permissions.csv', 'une matrice d\'accès : rôle → action'), ('grep receptionist permissions.csv', 'tout ce qu\'un rôle peut faire')]},
    quiz: {'en': Quiz('A logged-in patient changes the number in /appointments/1043 to 1044 and sees another patient\'s appointment. What failed?', ['authentication', 'authorisation', 'encryption'], 1, 'They were correctly identified; the server did not check that 1044 was theirs.'), 'fr': Quiz('Un patient connecté change 1043 en 1044 dans /appointments/1043 et voit le rendez-vous d\'un autre. Qu\'est-ce qui a échoué ?', ['l\'authentification', 'l\'autorisation', 'le chiffrement'], 1, 'Il était bien identifié ; le serveur n\'a pas vérifié que 1044 lui appartenait.')},
    objectives: {'en': ['tell authentication from authorisation', 'read an access matrix', 'explain why sessions must be checked server-side'], 'fr': ['distinguer authentification et autorisation', 'lire une matrice d\'accès', 'expliquer pourquoi les sessions se vérifient côté serveur']},
    mistakes: {'en': ['thinking that being logged in means being allowed', 'trusting a role or user name stored in a cookie'], 'fr': ['croire qu\'être connecté veut dire être autorisé', 'faire confiance à un rôle ou un nom stocké dans un cookie']},
    builds: ['l0-principles'],
  ),
  Lesson(
    id: 'l1-scripting', level: 1, skill: 'programming', lab: 'prog-01',
    title: {'en': 'Scripting for security work', 'fr': 'Scripter pour la sécurité'},
    intro: {'en': 'Security work repeats small tasks over many files, lines or hosts: a script does it reliably. In the shell, a variable holds a value (f=report.txt, then \$f), a loop repeats (for f in *.csv; do …; done), a test decides (if grep -q key \$f; then …; fi), and pipes chain tools. When the logic grows (parsing JSON, counting, comparing sets), Python is clearer: json.load, for loops, dictionaries and sets. Good scripts print what they found and where, so a human can check them. In MOBSEC, python3 is available in the Linux terminal.', 'fr': 'Le travail de sécurité répète de petites tâches sur beaucoup de fichiers, lignes ou machines : un script les fait sans erreur. Dans le shell, une variable garde une valeur (f=report.txt, puis \$f), une boucle répète (for f in *.csv; do …; done), un test décide (if grep -q key \$f; then …; fi), et les tubes enchaînent les outils. Quand la logique grandit (lire du JSON, compter, comparer des ensembles), Python est plus clair : json.load, boucles, dictionnaires et ensembles. Un bon script affiche ce qu\'il a trouvé et où, pour qu\'un humain vérifie. Dans MOBSEC, python3 est disponible dans le terminal Linux.'},
    commands: {'en': [('for f in *.csv; do echo \$f; grep -c . \$f; done', 'loop over files and count lines'), ('if grep -q ssh x.csv; then echo found; fi', 'decide on a search result'), ('python3 -c \'import json; print(json.load(open("a.json")))\'', 'read JSON in Python')], 'fr': [('for f in *.csv; do echo \$f; grep -c . \$f; done', 'boucler sur des fichiers et compter les lignes'), ('if grep -q ssh x.csv; then echo trouvé; fi', 'décider selon une recherche'), ('python3 -c \'import json; print(json.load(open("a.json")))\'', 'lire du JSON en Python')]},
    quiz: {'en': Quiz('You must find which of 300 daily files first contains a word. Best approach?', ['open them one by one', 'a loop with grep -q that stops at the first match', 'count all lines in all files'], 1, 'A loop with a test and break answers exactly the question.'), 'fr': Quiz('Tu dois trouver lequel de 300 fichiers quotidiens contient le premier un mot. Meilleure approche ?', ['les ouvrir un par un', 'une boucle avec grep -q qui s\'arrête au premier trouvé', 'compter toutes les lignes de tous les fichiers'], 1, 'Une boucle avec un test et un break répond exactement à la question.')},
    objectives: {'en': ['write a shell loop with a condition', 'read structured data in Python', 'make a script show its evidence'], 'fr': ['écrire une boucle shell avec une condition', 'lire des données structurées en Python', 'faire afficher ses preuves à un script']},
    mistakes: {'en': ['forgetting quotes around variables that may contain spaces', 'scripts that print a verdict but not the evidence behind it'], 'fr': ['oublier les guillemets autour de variables pouvant contenir des espaces', 'des scripts qui donnent un verdict sans la preuve']},
    builds: ['l0-pipes'],
  ),
  Lesson(
    id: 'l2-ciphers', level: 2, skill: 'crypto', lab: 'crypto-03',
    title: {'en': 'Classical ciphers and XOR', 'fr': 'Chiffrements classiques et XOR'},
    intro: {'en': 'Before modern cryptography, messages were hidden by shifting letters (Caesar), replacing them (substitution) or mixing them with a key (Vigenère). They fail because language leaves patterns: e is the most common letter in English and French, so letter frequencies reveal the key. XOR combines each byte with a key byte; it is its own inverse (a ⊕ k ⊕ k = a), and with a short repeating key, a known word or a known file header gives the key back. Modern ciphers (AES) are designed so that no such pattern survives; never invent your own.', 'fr': 'Avant la cryptographie moderne, on cachait les messages en décalant les lettres (César), en les remplaçant (substitution) ou en les mêlant à une clé (Vigenère). Ils échouent parce que la langue laisse des motifs : e est la lettre la plus fréquente en français et en anglais, donc les fréquences révèlent la clé. Le XOR combine chaque octet avec un octet de clé ; il est son propre inverse (a ⊕ k ⊕ k = a), et avec une clé courte répétée, un mot connu ou un en-tête de fichier connu redonne la clé. Les chiffrements modernes (AES) sont conçus pour qu\'aucun motif ne survive ; n\'invente jamais le tien.'},
    commands: {'en': [('echo URYYB | tr A-Z N-ZA-M', 'undo a rotation of 13 (ROT13)'), ('fold -w1 msg.txt | sort | uniq -c | sort -rn | head', 'letter frequencies'), ('python3 -c \'print(bytes(b ^ 0x2a for b in open("x.bin","rb").read()))\'', 'XOR every byte with one key byte')], 'fr': [('echo URYYB | tr A-Z N-ZA-M', 'annuler une rotation de 13 (ROT13)'), ('fold -w1 msg.txt | sort | uniq -c | sort -rn | head', 'fréquences des lettres'), ('python3 -c \'print(bytes(b ^ 0x2a for b in open("x.bin","rb").read()))\'', 'XOR de chaque octet avec un octet de clé')]},
    quiz: {'en': Quiz('Why does a one-byte XOR key protect nothing?', ['XOR is slow', 'there are only 256 keys, and a known byte reveals it', 'XOR changes the file size'], 1, '256 keys can be tried instantly; known plaintext gives the key directly.'), 'fr': Quiz('Pourquoi une clé XOR d\'un octet ne protège-t-elle rien ?', ['le XOR est lent', 'il n\'y a que 256 clés, et un octet connu la révèle', 'le XOR change la taille du fichier'], 1, '256 clés s\'essaient instantanément ; un clair connu donne la clé directement.')},
    objectives: {'en': ['break a rotation cipher', 'use letter frequencies', 'recover a short XOR key from known plaintext'], 'fr': ['casser un chiffrement par rotation', 'utiliser les fréquences des lettres', 'retrouver une clé XOR courte grâce à un clair connu']},
    mistakes: {'en': ['confusing encoding (base64) with encryption', 'believing a secret algorithm makes data safe'], 'fr': ['confondre encodage (base64) et chiffrement', 'croire qu\'un algorithme secret protège les données']},
    builds: ['l1-encoding'],
  ),
  Lesson(
    id: 'l3-linux-privilege', level: 3, skill: 'privesc', lab: 'sys-01',
    title: {'en': 'How privilege works on Linux, and how to audit it', 'fr': 'Les privilèges sous Linux, et comment les auditer'},
    intro: {'en': 'On Linux, root can do anything; every other account is limited by file permissions and by what root delegated. Delegation happens through sudo rules (/etc/sudoers), SUID programs (which run as their owner, often root), scheduled jobs (cron) run by root, and services. Each is a privilege boundary: if a root cron job runs a script that ordinary users can modify, or sudo allows a program that can open a shell, an ordinary account becomes root. Auditing means listing these delegations and checking that nothing writable or overly flexible crosses the boundary. Hardening fixes the boundary; it does not rely on nobody noticing.', 'fr': 'Sous Linux, root peut tout faire ; les autres comptes sont limités par les permissions des fichiers et par ce que root a délégué. La délégation passe par les règles sudo (/etc/sudoers), les programmes SUID (qui tournent avec les droits de leur propriétaire, souvent root), les tâches planifiées (cron) lancées par root, et les services. Chacun est une frontière de privilège : si une tâche cron de root lance un script que les utilisateurs peuvent modifier, ou si sudo autorise un programme capable d\'ouvrir un shell, un compte ordinaire devient root. Auditer, c\'est lister ces délégations et vérifier que rien de modifiable ou de trop souple ne traverse la frontière. Durcir corrige la frontière ; ça ne compte pas sur la discrétion.'},
    commands: {'en': [('sudo -l', 'what this account may run as root'), ('find / -perm -4000 -type f 2>/dev/null', 'list SUID programs'), ('cat /etc/crontab; ls -l /etc/cron.d', 'jobs run on a schedule, and by whom'), ('ls -l /opt/scripts', 'is a root job\'s script writable by others?')], 'fr': [('sudo -l', 'ce que ce compte peut lancer en root'), ('find / -perm -4000 -type f 2>/dev/null', 'lister les programmes SUID'), ('cat /etc/crontab; ls -l /etc/cron.d', 'les tâches planifiées, et par qui'), ('ls -l /opt/scripts', 'le script d\'une tâche root est-il modifiable par d\'autres ?')]},
    quiz: {'en': Quiz('A root cron job runs /opt/scripts/rotate.sh, which is rwxrwxrwx. The risk?', ['none, cron is safe', 'any user can edit it and get commands run as root', 'the disk will fill'], 1, 'Whoever can write a script that root runs controls what root does.'), 'fr': Quiz('Une tâche cron de root lance /opt/scripts/rotate.sh, qui est rwxrwxrwx. Le risque ?', ['aucun, cron est sûr', 'tout utilisateur peut le modifier et faire exécuter des commandes en root', 'le disque va se remplir'], 1, 'Qui peut écrire un script que root exécute contrôle ce que root fait.')},
    objectives: {'en': ['list the ways root delegates power', 'spot a writable script run by root', 'recommend a hardening fix'], 'fr': ['lister les manières dont root délègue son pouvoir', 'repérer un script modifiable lancé par root', 'recommander une correction de durcissement']},
    mistakes: {'en': ['checking only file permissions and forgetting sudo rules and cron', 'fixing by hiding the script instead of correcting its owner and mode'], 'fr': ['vérifier seulement les permissions et oublier sudo et cron', 'corriger en cachant le script au lieu de corriger son propriétaire et ses droits']},
    builds: ['l0-permissions', 'l0-processes'],
  ),
  Lesson(
    id: 'l2-approach', level: 2, skill: 'linux', lab: 'mixf-01',
    title: {'en': 'Approaching a problem you have never seen', 'fr': 'Aborder un problème jamais vu'},
    intro: {'en': 'Real problems do not say which chapter they belong to. A method that works: observe before acting (read everything you were given and list it); describe what is normal; look for what differs; form a hypothesis (\'someone with write access changed it at night\'); test it against every source you have (permissions, logs, history, configuration), and look for evidence that would prove it wrong; write the conclusion with the evidence behind it. An absent entry is evidence too: a request missing from a log tells you where it did not go. Mixed challenges train exactly this transfer of skills.', 'fr': 'Les vrais problèmes ne disent pas à quel chapitre ils appartiennent. Une méthode qui marche : observer avant d\'agir (tout lire et le lister) ; décrire ce qui est normal ; chercher ce qui diffère ; formuler une hypothèse (« quelqu\'un avec un droit d\'écriture l\'a modifié la nuit ») ; la confronter à chaque source (permissions, journaux, historique, configuration) en cherchant ce qui la réfuterait ; écrire la conclusion avec ses preuves. Une entrée absente est aussi une preuve : une requête qui manque dans un journal dit où elle n\'est pas allée. Les défis mixtes entraînent exactement ce transfert.'},
    commands: {'en': [('ls -laR', 'inventory: every file, with owner, mode and size'), ('grep -rn KEYWORD .', 'every place a name appears'), ('sort -k1,2 a.log b.log', 'merge two sources in time order')], 'fr': [('ls -laR', 'inventaire : chaque fichier, avec propriétaire, droits et taille'), ('grep -rn MOT .', 'chaque endroit où un nom apparaît'), ('sort -k1,2 a.log b.log', 'fusionner deux sources dans l\'ordre du temps')]},
    quiz: {'en': Quiz('A website was changed and you have the files, the login log and shell histories. First step?', ['guess the attacker', 'inventory what you have and what is normal', 'reinstall the server'], 1, 'Observation and a baseline come before hypotheses.'), 'fr': Quiz('Un site a été modifié et tu as les fichiers, le journal de connexion et les historiques. Première étape ?', ['deviner l\'attaquant', 'inventorier ce que tu as et ce qui est normal', 'réinstaller le serveur'], 1, 'L\'observation et une ligne de base viennent avant les hypothèses.')},
    objectives: {'en': ['inventory evidence before acting', 'form and test a hypothesis across sources', 'use missing evidence'], 'fr': ['inventorier les preuves avant d\'agir', 'formuler et tester une hypothèse sur plusieurs sources', 'utiliser une preuve absente']},
    mistakes: {'en': ['jumping to the first explanation and stopping', 'trusting one source when others disagree'], 'fr': ['sauter sur la première explication et s\'arrêter', 'croire une source quand les autres la contredisent']},
    builds: ['l0-pipes', 'l0-permissions', 'l2-logs'],
  ),
  Lesson(
    id: 'l4-ir', level: 4, skill: 'logs', lab: 'soc-01',
    title: {'en': 'Incident response: from detection to lessons learned', 'fr': 'Réponse à incident : de la détection aux leçons'},
    intro: {'en': 'Incident response follows a cycle: preparation (plans, contacts, logging in place), detection and analysis (confirm, scope, classify), containment (stop the spread: isolate hosts, disable accounts, block addresses), eradication (remove what the attacker left: accounts, keys, scheduled jobs, malware), recovery (restore from clean backups, rotate secrets, monitor), and lessons learned (what let it happen, what to change). Preserve evidence before changing systems: copy logs and note times. Communicate early with the owners. Write a report that someone who was not there can follow.', 'fr': 'La réponse à incident suit un cycle : préparation (plans, contacts, journalisation en place), détection et analyse (confirmer, délimiter, classer), confinement (stopper la propagation : isoler des machines, désactiver des comptes, bloquer des adresses), éradication (retirer ce que l\'attaquant a laissé : comptes, clés, tâches, malware), reprise (restaurer depuis des sauvegardes saines, changer les secrets, surveiller) et leçons apprises (ce qui l\'a permis, ce qu\'on change). Préserve les preuves avant de modifier les systèmes : copie les journaux et note les heures. Communique tôt avec les responsables. Écris un rapport qu\'une personne absente peut suivre.'},
    commands: {'en': [('cp -a /var/log /root/evidence-\$(date +%F)', 'preserve logs before changing anything'), ('grep -h shell access.log | sort', 'the attacker\'s actions in order'), ('sha256sum evidence/*', 'fingerprints proving the copies did not change')], 'fr': [('cp -a /var/log /root/evidence-\$(date +%F)', 'préserver les journaux avant de toucher à quoi que ce soit'), ('grep -h shell access.log | sort', 'les actions de l\'attaquant dans l\'ordre'), ('sha256sum evidence/*', 'empreintes prouvant que les copies n\'ont pas changé')]},
    quiz: {'en': Quiz('A web shell is found on a server. What comes before deleting it?', ['nothing, delete it now', 'preserve evidence and scope: when it arrived, what it ran, where else', 'restart the server'], 1, 'Deleting first destroys the evidence that tells you what else to clean.'), 'fr': Quiz('On trouve un web shell sur un serveur. Que faire avant de le supprimer ?', ['rien, le supprimer tout de suite', 'préserver les preuves et délimiter : quand, ce qu\'il a lancé, où ailleurs', 'redémarrer le serveur'], 1, 'Supprimer d\'abord détruit les preuves qui disent quoi d\'autre nettoyer.')},
    objectives: {'en': ['name the phases of incident response', 'choose containment before eradication', 'preserve and fingerprint evidence'], 'fr': ['nommer les phases de la réponse à incident', 'choisir le confinement avant l\'éradication', 'préserver et prendre l\'empreinte des preuves']},
    mistakes: {'en': ['cleaning before scoping, so the attacker\'s other footholds remain', 'restoring a backup taken after the compromise'], 'fr': ['nettoyer avant de délimiter, en laissant les autres accès de l\'attaquant', 'restaurer une sauvegarde prise après la compromission']},
    builds: ['l2-logs', 'l4-soc-investigation'],
  ),
  Lesson(
    id: 'l5-reversing', level: 5, skill: 'reversing', lab: 'adv-01',
    title: {'en': 'Reverse engineering: reading what a program really does', 'fr': 'Rétro-ingénierie : lire ce que fait vraiment un programme'},
    intro: {'en': 'Reverse engineering recovers how a program works without its documentation: from source you were not meant to read, from bytecode, or from machine code. Start with what it consumes and produces, then follow the data: where input enters, how it is transformed, what it is compared with. Many checks are a chain of reversible steps (add, XOR, reverse, encode): undo them in the opposite order. For native code, disassemblers and debuggers show the same logic in assembly. Practise on programs built for training, in an isolated environment; analysing software you do not have rights to may be restricted by its licence or law.', 'fr': 'La rétro-ingénierie retrouve le fonctionnement d\'un programme sans sa documentation : depuis un source qu\'on ne devait pas lire, du bytecode ou du code machine. Commence par ce qu\'il consomme et produit, puis suis les données : où entre l\'entrée, comment elle est transformée, à quoi elle est comparée. Beaucoup de vérifications sont une chaîne d\'étapes réversibles (ajout, XOR, inversion, encodage) : défais-les dans l\'ordre inverse. Pour le code natif, désassembleurs et débogueurs montrent la même logique en assembleur. Entraîne-toi sur des programmes conçus pour, dans un environnement isolé ; analyser un logiciel sur lequel tu n\'as pas de droits peut être limité par sa licence ou la loi.'},
    commands: {'en': [('python3 -m dis checker.py', 'Python bytecode of a script'), ('strings program | less', 'readable text inside a binary'), ('python3 -c \'print(chr(77 ^ 0x21))\'', 'undo one XOR step by hand')], 'fr': [('python3 -m dis checker.py', 'le bytecode Python d\'un script'), ('strings programme | less', 'le texte lisible d\'un binaire'), ('python3 -c \'print(chr(77 ^ 0x21))\'', 'défaire une étape XOR à la main')]},
    quiz: {'en': Quiz('A checker transforms input with: reverse, XOR 0x21, +i per position, then compares. To recover the input you…', ['apply the same steps again', 'undo them in the opposite order: −i, XOR 0x21, reverse', 'try every password'], 1, 'Each step has an inverse; apply the inverses last-to-first.'), 'fr': Quiz('Un vérificateur transforme l\'entrée : inversion, XOR 0x21, +i par position, puis compare. Pour retrouver l\'entrée, tu…', ['appliques les mêmes étapes à nouveau', 'les défais dans l\'ordre inverse : −i, XOR 0x21, inversion', 'essaies tous les mots de passe'], 1, 'Chaque étape a un inverse ; applique les inverses du dernier au premier.')},
    objectives: {'en': ['trace data through a program', 'invert a chain of transformations', 'practise legally on training programs'], 'fr': ['suivre les données dans un programme', 'inverser une chaîne de transformations', 's\'entraîner légalement sur des programmes conçus pour']},
    mistakes: {'en': ['guessing inputs instead of reading the logic', 'undoing steps in the original order'], 'fr': ['deviner des entrées au lieu de lire la logique', 'défaire les étapes dans l\'ordre d\'origine']},
    builds: ['l1-scripting', 'l2-ciphers'],
  ),
  Lesson(
    id: 'l3-ad', level: 3, skill: 'privesc', lab: 'ad-01',
    title: {'en': 'Active Directory: how Windows organisations manage identity', 'fr': 'Active Directory : comment les organisations Windows gèrent l\'identité'},
    intro: {'en': 'Most companies running Windows use Active Directory (AD): a directory of users, computers and groups, with domain controllers that authenticate everyone (Kerberos, older NTLM) and apply policies. Rights are given to groups, and groups can contain groups, so effective rights come from the whole chain of nesting. A few groups (Domain Admins, Enterprise Admins) control everything: this is \'tier 0\'. Common weaknesses are excessive nesting that quietly makes ordinary or service accounts admins, old service-account passwords, and admin accounts used on ordinary workstations. Assessing AD starts with exported data (members, groups, permissions) and asks: who can reach tier 0, and by which path? Live practice needs an isolated Windows lab; MOBSEC uses synthetic exports.', 'fr': 'La plupart des entreprises sous Windows utilisent Active Directory (AD) : un annuaire d\'utilisateurs, d\'ordinateurs et de groupes, avec des contrôleurs de domaine qui authentifient tout le monde (Kerberos, l\'ancien NTLM) et appliquent des stratégies. Les droits sont donnés aux groupes, et les groupes peuvent contenir des groupes : les droits effectifs viennent de toute la chaîne d\'imbrication. Quelques groupes (Domain Admins, Enterprise Admins) contrôlent tout : c\'est le « tier 0 ». Faiblesses fréquentes : imbrications excessives qui rendent admin des comptes ordinaires ou de service, vieux mots de passe de comptes de service, comptes admin utilisés sur des postes ordinaires. Évaluer AD commence par des exports (membres, groupes, droits) et demande : qui peut atteindre le tier 0, et par quel chemin ? La pratique réelle demande un labo Windows isolé ; MOBSEC utilise des exports synthétiques.'},
    commands: {'en': [('jq \'."Domain Admins".members\' export/groups.json', 'direct members of a group'), ('jq \'to_entries[] | select(.value.members | index("IT Support")) | .key\' export/groups.json', 'which groups contain a given group')], 'fr': [('jq \'."Domain Admins".members\' export/groups.json', 'membres directs d\'un groupe'), ('jq \'to_entries[] | select(.value.members | index("IT Support")) | .key\' export/groups.json', 'quels groupes contiennent un groupe donné')]},
    quiz: {'en': Quiz('Group A is in Domain Admins, group B is in A, and user u is in B. Is u a domain admin?', ['no, only direct members count', 'yes, membership is transitive', 'only if u logs in'], 1, 'Nested membership gives the rights of every enclosing group.'), 'fr': Quiz('Le groupe A est dans Domain Admins, le groupe B dans A, et l\'utilisateur u dans B. u est-il admin du domaine ?', ['non, seuls les membres directs comptent', 'oui, l\'appartenance est transitive', 'seulement s\'il se connecte'], 1, 'L\'appartenance imbriquée donne les droits de chaque groupe englobant.')},
    objectives: {'en': ['explain domains, users, groups and tier 0', 'compute effective membership through nesting', 'recommend tiering fixes'], 'fr': ['expliquer domaines, utilisateurs, groupes et tier 0', 'calculer l\'appartenance effective par imbrication', 'recommander des corrections de tiering']},
    mistakes: {'en': ['reading only direct group members', 'treating service accounts as harmless because no one logs in with them'], 'fr': ['lire seulement les membres directs', 'croire les comptes de service inoffensifs parce que personne ne s\'y connecte']},
    builds: ['l1-authz', 'l0-permissions'],
  ),
  Lesson(
    id: 'l3-cloud', level: 3, skill: 'web', lab: 'cloud-01',
    title: {'en': 'Cloud security: shared responsibility and access policies', 'fr': 'Sécurité du cloud : responsabilité partagée et politiques d\'accès'},
    intro: {'en': 'In the cloud, the provider secures the physical data centres and the platform; the customer secures what they configure: identities, permissions, storage, network exposure and their applications. This is the shared-responsibility model, and most cloud incidents are customer misconfigurations, not provider failures. Access is decided by policies: identity policies (what a user or role may do) and resource policies (who may use this bucket). A Principal of \'*\' means anyone, even without an account. Least privilege, blocking public access by default, and logging every configuration change are the basic defences. MOBSEC\'s cloud labs use simulated, generic policy documents; a real assessment needs an account you are authorised to test.', 'fr': 'Dans le cloud, le fournisseur sécurise les centres de données et la plateforme ; le client sécurise ce qu\'il configure : identités, droits, stockage, exposition réseau et ses applications. C\'est le modèle de responsabilité partagée, et la plupart des incidents cloud sont des erreurs de configuration du client, pas des failles du fournisseur. L\'accès est décidé par des politiques : d\'identité (ce qu\'un utilisateur ou un rôle peut faire) et de ressource (qui peut utiliser ce bucket). Un Principal « * » veut dire n\'importe qui, même sans compte. Moindre privilège, accès public bloqué par défaut et journalisation de chaque changement de configuration sont les défenses de base. Les labs cloud de MOBSEC utilisent des politiques simulées et génériques ; une vraie évaluation demande un compte que tu es autorisé à tester.'},
    commands: {'en': [('jq \'.Statement[] | select(.Principal == "*")\' policies/*.json', 'statements open to anyone'), ('cat inventory.txt', 'what each bucket holds and how sensitive it is')], 'fr': [('jq \'.Statement[] | select(.Principal == "*")\' policies/*.json', 'les déclarations ouvertes à tous'), ('cat inventory.txt', 'ce que contient chaque bucket et sa sensibilité')]},
    quiz: {'en': Quiz('A storage bucket full of invoices is readable by Principal \'*\'. Whose responsibility is the fix?', ['the cloud provider\'s', 'the customer\'s: it is their configuration', 'nobody\'s, it is public data'], 1, 'Configurations are on the customer\'s side of shared responsibility.'), 'fr': Quiz('Un bucket de factures est lisible par Principal « * ». À qui revient la correction ?', ['au fournisseur cloud', 'au client : c\'est sa configuration', 'à personne, ce sont des données publiques'], 1, 'Les configurations sont du côté client de la responsabilité partagée.')},
    objectives: {'en': ['explain shared responsibility', 'read identity and resource policies', 'find public exposure of sensitive data'], 'fr': ['expliquer la responsabilité partagée', 'lire des politiques d\'identité et de ressource', 'trouver une exposition publique de données sensibles']},
    mistakes: {'en': ['assuming the provider secures your configuration', 'judging a policy without knowing how sensitive the data is'], 'fr': ['croire que le fournisseur sécurise ta configuration', 'juger une politique sans savoir si les données sont sensibles']},
    builds: ['l1-authz', 'l3-http'],
  ),
  Lesson(
    id: 'l4-cloud-defense', level: 4, skill: 'detection', lab: 'cdef-01',
    title: {'en': 'Defending the cloud: audit logs and detections', 'fr': 'Défendre le cloud : journaux d\'audit et détections'},
    intro: {'en': 'Cloud platforms log the control plane: every API call that creates, changes or deletes configuration, with who made it, from where and with what parameters. These audit logs are the main evidence for cloud incidents: a policy made public, a new access key, logging turned off, a role assumed from an unusual place. Detection rules watch for high-risk changes, with exceptions for approved automation. Data-plane logs (reads of objects) are often off by default and cost more; know which you have. MOBSEC simulates audit events in a generic format to practise the reasoning; real platforms have their own schemas.', 'fr': 'Les plateformes cloud journalisent le plan de contrôle : chaque appel d\'API qui crée, modifie ou supprime une configuration, avec qui, d\'où et avec quels paramètres. Ces journaux d\'audit sont la preuve principale des incidents cloud : une politique rendue publique, une nouvelle clé d\'accès, la journalisation coupée, un rôle utilisé depuis un endroit inhabituel. Les règles de détection surveillent les changements à haut risque, avec des exceptions pour l\'automatisation approuvée. Les journaux du plan de données (lectures d\'objets) sont souvent désactivés par défaut et coûtent plus ; sache lesquels tu as. MOBSEC simule des événements d\'audit dans un format générique pour entraîner le raisonnement ; les vraies plateformes ont leurs propres schémas.'},
    commands: {'en': [('python3 mdetect.py check rule.txt', 'score a rule on dev, completion code on held-out'), ('jq -r .event dev.jsonl | sort | uniq -c', 'which actions appear and how often')], 'fr': [('python3 mdetect.py check rule.txt', 'noter une règle sur dev, code sur le test tenu à part'), ('jq -r .event dev.jsonl | sort | uniq -c', 'quelles actions apparaissent et combien de fois')]},
    quiz: {'en': Quiz('Which event deserves an immediate alert?', ['a role reading an object it owns', 'audit logging turned off on the account', 'a nightly backup job listing buckets'], 1, 'Turning off logging blinds defenders and is rarely legitimate.'), 'fr': Quiz('Quel événement mérite une alerte immédiate ?', ['un rôle qui lit un objet qui lui appartient', 'la journalisation d\'audit désactivée sur le compte', 'une sauvegarde nocturne qui liste les buckets'], 1, 'Couper la journalisation aveugle les défenseurs et est rarement légitime.')},
    objectives: {'en': ['tell control-plane from data-plane logs', 'write a rule for a risky configuration change', 'handle approved exceptions'], 'fr': ['distinguer journaux du plan de contrôle et du plan de données', 'écrire une règle pour un changement de configuration risqué', 'gérer les exceptions approuvées']},
    mistakes: {'en': ['alerting on every configuration change', 'assuming object reads are logged by default'], 'fr': ['alerter sur chaque changement de configuration', 'croire que les lectures d\'objets sont journalisées par défaut']},
    builds: ['l3-cloud', 'l4-detection'],
  ),
  Lesson(
    id: 'l4-container-runtime', level: 4, skill: 'containers', lab: 'crt-01',
    title: {'en': 'Container runtime security', 'fr': 'Sécurité des conteneurs à l\'exécution'},
    intro: {'en': 'Image scanning finds known weaknesses before deployment; runtime security watches what containers actually do once running. A container usually runs one application with a small, predictable set of processes, files and connections: that is its baseline. Deviations are signals: a shell started by the application process, a new binary written and executed, an unexpected outbound connection, access to the host\'s files. Runtime tools collect process events with their parent (lineage) and the container\'s metadata (image, environment, namespace), so rules can be precise. Expect legitimate exceptions: CI containers run shells all day, some entrypoints are shell scripts.', 'fr': 'L\'analyse d\'images trouve des faiblesses connues avant le déploiement ; la sécurité à l\'exécution observe ce que font réellement les conteneurs. Un conteneur fait d\'habitude tourner une application avec un petit ensemble prévisible de processus, fichiers et connexions : c\'est sa ligne de base. Les écarts sont des signaux : un shell lancé par l\'application, un nouveau binaire écrit puis exécuté, une connexion sortante inattendue, un accès aux fichiers de l\'hôte. Les outils d\'exécution collectent les événements de processus avec leur parent (lignée) et les métadonnées du conteneur (image, environnement, espace de noms), pour des règles précises. Attends-toi à des exceptions légitimes : les conteneurs de CI lancent des shells toute la journée, certains points d\'entrée sont des scripts shell.'},
    commands: {'en': [('jq -r \'[.container,.env,.process,.parent]|@tsv\' dev.jsonl | sort | uniq -c', 'baseline: which processes run where, started by what'), ('python3 mdetect.py explain rule.txt dev.jsonl d0001', 'why one event alerted')], 'fr': [('jq -r \'[.container,.env,.process,.parent]|@tsv\' dev.jsonl | sort | uniq -c', 'ligne de base : quels processus tournent où, lancés par quoi'), ('python3 mdetect.py explain rule.txt dev.jsonl d0001', 'pourquoi un événement a alerté')]},
    quiz: {'en': Quiz('In a production web container, which event is most suspicious?', ['node started by the container runtime', 'sh started by the node process', 'a CI container running bash'], 1, 'An application spawning a shell is outside the baseline.'), 'fr': Quiz('Dans un conteneur web de production, quel événement est le plus suspect ?', ['node lancé par le runtime du conteneur', 'sh lancé par le processus node', 'un conteneur de CI qui lance bash'], 1, 'Une application qui lance un shell sort de la ligne de base.')},
    objectives: {'en': ['describe a container\'s runtime baseline', 'use process lineage in a rule', 'separate production from CI'], 'fr': ['décrire la ligne de base d\'un conteneur', 'utiliser la lignée des processus dans une règle', 'séparer production et CI']},
    mistakes: {'en': ['alerting on every shell regardless of context', 'relying on image scanning alone'], 'fr': ['alerter sur chaque shell sans contexte', 'compter sur la seule analyse d\'images']},
    builds: ['l4-containers', 'l4-detection'],
  ),
  Lesson(
    id: 'l3-redteam', level: 3, skill: 'soc', lab: 'rt-01',
    title: {'en': 'Red team, blue team, purple team', 'fr': 'Red team, blue team, purple team'},
    intro: {'en': 'A red team plays a realistic adversary in an authorised exercise to test whether an organisation can detect and respond; it works under written rules of engagement (scope, dates, forbidden actions, emergency contacts). A blue team (the SOC and responders) defends. A purple team brings them together: the red team explains each step, the blue team checks what it saw, and both improve detections. MITRE ATT&CK is the shared vocabulary: tactics (the goal, like persistence) and techniques (the behaviour, like a scheduled task). Red teaming is not \'hacking for fun\': without authorisation it is a crime, and its value lies in the report defenders can act on.', 'fr': 'Une red team joue un adversaire réaliste lors d\'un exercice autorisé pour vérifier si une organisation détecte et réagit ; elle travaille selon des règles d\'engagement écrites (périmètre, dates, actions interdites, contacts d\'urgence). Une blue team (le SOC et les intervenants) défend. Une purple team les réunit : la red team explique chaque étape, la blue team vérifie ce qu\'elle a vu, et les deux améliorent les détections. MITRE ATT&CK est le vocabulaire commun : tactiques (le but, comme la persistance) et techniques (le comportement, comme une tâche planifiée). Le red teaming n\'est pas « pirater pour s\'amuser » : sans autorisation c\'est un délit, et sa valeur est dans le rapport exploitable par les défenseurs.'},
    commands: {'en': [('cat exercise_report.txt', 'the red team\'s narrative for defenders'), ('grep -i persist attack_subset.csv', 'find candidate techniques by keyword')], 'fr': [('cat exercise_report.txt', 'le récit de la red team pour les défenseurs'), ('grep -i persist attack_subset.csv', 'trouver des techniques candidates par mot-clé')]},
    quiz: {'en': Quiz('What makes a red-team exercise legitimate?', ['using real attacker tools', 'written authorisation and rules of engagement from the organisation', 'not telling anyone'], 1, 'Authorisation and agreed scope separate an exercise from an attack.'), 'fr': Quiz('Qu\'est-ce qui rend un exercice red team légitime ?', ['utiliser de vrais outils d\'attaquants', 'une autorisation écrite et des règles d\'engagement de l\'organisation', 'ne le dire à personne'], 1, 'L\'autorisation et le périmètre convenu séparent un exercice d\'une attaque.')},
    objectives: {'en': ['distinguish red, blue and purple teams', 'explain rules of engagement', 'map actions to ATT&CK techniques'], 'fr': ['distinguer red, blue et purple teams', 'expliquer les règles d\'engagement', 'relier des actions à des techniques ATT&CK']},
    mistakes: {'en': ['mapping by tool name instead of behaviour', 'treating the SOC as a red team'], 'fr': ['relier par nom d\'outil au lieu du comportement', 'confondre le SOC avec une red team']},
    builds: ['l0-safety', 'l3-soc'],
  ),
  Lesson(
    id: 'l3-vulnresearch', level: 3, skill: 'reversing', lab: 'vr-01',
    title: {'en': 'Vulnerability research: from a patch to a root cause', 'fr': 'Recherche de vulnérabilités : du correctif à la cause'},
    intro: {'en': 'A vulnerability is a flaw that lets someone break a security property. Researchers classify flaws with CWE (the weakness type, from general like \'improper input validation\' to specific like \'stack-based buffer overflow\') and score their impact (CVSS considers how it is reached and what it breaks). One of the best ways to learn is to read security patches: what the fix now checks shows what was missing. Ask: where does untrusted data enter, what does the code assume about it, what happens when the assumption is false? Report findings privately to the vendor and give them time to fix (coordinated disclosure).', 'fr': 'Une vulnérabilité est un défaut qui permet de briser une propriété de sécurité. Les chercheurs classent les défauts avec CWE (le type de faiblesse, du général comme « validation d\'entrée incorrecte » au précis comme « débordement de tampon sur la pile ») et notent leur impact (CVSS regarde comment on l\'atteint et ce qu\'elle casse). L\'une des meilleures façons d\'apprendre est de lire des correctifs de sécurité : ce que le correctif vérifie désormais montre ce qui manquait. Demande-toi : où entrent les données non fiables, que suppose le code, que se passe-t-il quand la supposition est fausse ? Signale en privé à l\'éditeur et laisse-lui le temps de corriger (divulgation coordonnée).'},
    commands: {'en': [('diff -u before.c after.c', 'what the patch changed'), ('grep -n \'strcpy\\|sprintf\\|gets\' *.c', 'functions that copy without a size')], 'fr': [('diff -u before.c after.c', 'ce que le correctif a changé'), ('grep -n \'strcpy\\|sprintf\\|gets\' *.c', 'fonctions qui copient sans taille')]},
    quiz: {'en': Quiz('A patch adds \'if (len >= sizeof buf) return -1;\' before a copy. The bug it fixes is most likely…', ['SQL injection', 'a buffer overflow', 'a NULL pointer dereference'], 1, 'Adding a length check before a copy closes an overflow.'), 'fr': Quiz('Un correctif ajoute « if (len >= sizeof buf) return -1; » avant une copie. Le bogue corrigé est très probablement…', ['une injection SQL', 'un débordement de tampon', 'un déréférencement de pointeur NULL'], 1, 'Ajouter une vérification de longueur avant une copie ferme un débordement.')},
    objectives: {'en': ['read a patch to find a root cause', 'classify a weakness with CWE', 'explain coordinated disclosure'], 'fr': ['lire un correctif pour trouver une cause', 'classer une faiblesse avec CWE', 'expliquer la divulgation coordonnée']},
    mistakes: {'en': ['stopping at a general class when a precise one applies', 'publishing details before the vendor can fix'], 'fr': ['s\'arrêter à une classe générale quand une précise s\'applique', 'publier les détails avant que l\'éditeur puisse corriger']},
    builds: ['l1-scripting', 'l0-safety'],
  ),
  Lesson(
    id: 'l3-memory-safety', level: 3, skill: 'programming', lab: 'bx-01',
    title: {'en': 'Memory safety and the protections around it', 'fr': 'Sécurité mémoire et protections'},
    intro: {'en': 'Programs in C and C++ manage memory themselves. A running program has a stack (function calls, local arrays, return addresses), a heap (dynamic allocations) and code. If a copy writes past the end of a local array, it can overwrite neighbouring data, including where the function returns: memory corruption. Compilers and systems add mitigations: a stack canary (a secret value checked before returning), NX (data pages cannot be executed), ASLR with PIE (addresses change at every run), RELRO (some tables become read-only). Mitigations make exploitation much harder; they do not fix the bug. Binary-exploitation practice needs purpose-built programs and a debugger in an isolated VM; on the phone MOBSEC teaches the concepts and the hardening review.', 'fr': 'Les programmes en C et C++ gèrent eux-mêmes leur mémoire. Un programme en cours a une pile (appels, tableaux locaux, adresses de retour), un tas (allocations dynamiques) et du code. Si une copie écrit au-delà d\'un tableau local, elle peut écraser les données voisines, y compris l\'adresse de retour : c\'est une corruption mémoire. Compilateurs et systèmes ajoutent des protections : un canari de pile (une valeur secrète vérifiée avant le retour), NX (les pages de données ne s\'exécutent pas), ASLR avec PIE (les adresses changent à chaque lancement), RELRO (certaines tables passent en lecture seule). Les protections rendent l\'exploitation bien plus difficile ; elles ne corrigent pas le bogue. La pratique demande des programmes conçus pour et un débogueur dans une VM isolée ; sur le téléphone, MOBSEC enseigne les concepts et la revue de durcissement.'},
    commands: {'en': [('cat checksec.txt', 'which protections each binary has'), ('grep -n \'no-pie\\|execstack\\|no-stack-protector\' Makefile', 'build flags that disable them')], 'fr': [('cat checksec.txt', 'quelles protections a chaque binaire'), ('grep -n \'no-pie\\|execstack\\|no-stack-protector\' Makefile', 'les options qui les désactivent')]},
    quiz: {'en': Quiz('A binary has no stack canary. What is lost?', ['stack overflows are no longer detected before the function returns', 'the program runs slower', 'its addresses become random'], 0, 'The canary is the check that catches an overwritten stack frame.'), 'fr': Quiz('Un binaire n\'a pas de canari de pile. Qu\'est-ce qu\'on perd ?', ['les débordements de pile ne sont plus détectés avant le retour', 'le programme ralentit', 'ses adresses deviennent aléatoires'], 0, 'Le canari est la vérification qui détecte une pile écrasée.')},
    objectives: {'en': ['describe stack, heap and code', 'explain how an overflow corrupts memory', 'name what each mitigation prevents'], 'fr': ['décrire pile, tas et code', 'expliquer comment un débordement corrompt la mémoire', 'dire ce qu\'empêche chaque protection']},
    mistakes: {'en': ['believing mitigations make a bug harmless', 'disabling protections to \'fix\' a build'], 'fr': ['croire que les protections rendent un bogue inoffensif', 'désactiver les protections pour « réparer » une compilation']},
    builds: ['l3-vulnresearch'],
  ),
  Lesson(
    id: 'l4-memdisk', level: 4, skill: 'forensics', lab: 'md-01',
    title: {'en': 'Memory and disk forensics', 'fr': 'Investigation mémoire et disque'},
    intro: {'en': 'Evidence has an order of volatility: CPU state and memory vanish at power-off, network connections within minutes, disk contents persist. Memory shows what was running: processes and their parents, command lines, network connections, loaded code, sometimes decrypted data that never touched the disk. Disk shows what was stored and when: files, deleted entries, timestamps, logs. Analysts acquire memory first when they can, work on copies, and record hashes. Masquerading is common: a process named like a system one gives itself away by its parent, its path or its connections. Real images are gigabytes and need an analysis workstation; MOBSEC uses small synthetic outputs to teach the reasoning.', 'fr': 'Les preuves ont un ordre de volatilité : l\'état du processeur et la mémoire disparaissent à l\'extinction, les connexions réseau en quelques minutes, le contenu du disque persiste. La mémoire montre ce qui tournait : processus et parents, lignes de commande, connexions, code chargé, parfois des données déchiffrées jamais écrites sur disque. Le disque montre ce qui a été stocké et quand : fichiers, entrées supprimées, horodatages, journaux. Les analystes acquièrent la mémoire d\'abord quand ils le peuvent, travaillent sur des copies et notent les empreintes. L\'usurpation de nom est courante : un processus nommé comme un processus système se trahit par son parent, son chemin ou ses connexions. Les vraies images font des gigaoctets et demandent un poste d\'analyse ; MOBSEC utilise de petites sorties synthétiques pour enseigner le raisonnement.'},
    commands: {'en': [('grep -i svchost pslist.txt', 'every process with a system name'), ('cat cmdline.txt', 'where each process was started from'), ('cat netscan.txt', 'connections with their owning process')], 'fr': [('grep -i svchost pslist.txt', 'chaque processus au nom système'), ('cat cmdline.txt', 'd\'où chaque processus a été lancé'), ('cat netscan.txt', 'les connexions avec leur processus')]},
    quiz: {'en': Quiz('You suspect a compromise on a running machine. What do you collect first?', ['a disk image', 'memory', 'nothing, shut it down'], 1, 'Memory is the most volatile and is lost at shutdown.'), 'fr': Quiz('Tu soupçonnes une compromission sur une machine allumée. Que collectes-tu d\'abord ?', ['une image disque', 'la mémoire', 'rien, je l\'éteins'], 1, 'La mémoire est la plus volatile et disparaît à l\'extinction.')},
    objectives: {'en': ['order evidence by volatility', 'use parent, path and connections to spot masquerading', 'explain what memory shows that disk does not'], 'fr': ['ordonner les preuves par volatilité', 'utiliser parent, chemin et connexions pour repérer une usurpation', 'expliquer ce que la mémoire montre et pas le disque']},
    mistakes: {'en': ['shutting down a machine before capturing memory', 'trusting a process because of its name'], 'fr': ['éteindre une machine avant de capturer sa mémoire', 'faire confiance à un processus pour son nom']},
    builds: ['l0-processes', 'l6-files'],
  ),
  Lesson(
    id: 'l4-ad-acl', level: 4, skill: 'privesc', lab: 'ad-02',
    title: {'en': 'Delegated rights: who can change whom', 'fr': 'Droits délégués : qui peut modifier qui'},
    intro: {'en': 'Group membership is only half of who controls what in a directory. Every object (user, group, computer, organisational unit) carries an access-control list (ACL): entries saying that a trustee may read it, reset its password, add members to it, or control it fully. Administrators delegate tasks this way (Helpdesk may reset staff passwords) instead of making everyone an admin, which is good, but delegations accumulate and are rarely reviewed. A right such as WriteMembers on a powerful group is equivalent to membership: whoever holds it can add themselves. Reviewing ACLs means reading them object by object, starting with tier-0 objects, and comparing each entry with the written delegation policy.', 'fr': 'L\'appartenance aux groupes n\'est que la moitié de qui contrôle quoi dans un annuaire. Chaque objet (utilisateur, groupe, ordinateur, unité d\'organisation) porte une liste de contrôle d\'accès (ACL) : des entrées disant qu\'un bénéficiaire peut le lire, réinitialiser son mot de passe, lui ajouter des membres ou le contrôler entièrement. Les administrateurs délèguent ainsi des tâches (le Helpdesk réinitialise les mots de passe) au lieu de faire de chacun un admin, ce qui est bien, mais les délégations s\'accumulent et sont rarement revues. Un droit comme WriteMembers sur un groupe puissant équivaut à en être membre : qui le détient peut s\'y ajouter. Revoir les ACL, c\'est les lire objet par objet, en commençant par le tier 0, et comparer chaque entrée à la politique de délégation écrite.'},
    commands: {'en': [('jq -r \'.[] | [.trustee,.right,.object] | @tsv\' export/acl.json', 'every delegation as a table'), ('jq \'.[] | select(.object=="Domain Admins")\' export/acl.json', 'who can change the most powerful group')], 'fr': [('jq -r \'.[] | [.trustee,.right,.object] | @tsv\' export/acl.json', 'chaque délégation en tableau'), ('jq \'.[] | select(.object=="Domain Admins")\' export/acl.json', 'qui peut modifier le groupe le plus puissant')]},
    quiz: {'en': Quiz('Group X has WriteMembers on Domain Admins but no member of X is a domain admin. Is X a risk?', ['no, nobody in X is an admin', 'yes, any member of X can add itself to Domain Admins', 'only if X is nested'], 1, 'Being able to add members is as good as being a member.'), 'fr': Quiz('Le groupe X a WriteMembers sur Domain Admins mais aucun membre de X n\'est admin. X est-il un risque ?', ['non, personne dans X n\'est admin', 'oui, tout membre de X peut s\'ajouter à Domain Admins', 'seulement s\'il est imbriqué'], 1, 'Pouvoir ajouter des membres vaut autant qu\'être membre.')},
    objectives: {'en': ['read an ACL entry (trustee, right, object)', 'spot delegations equivalent to tier-0 membership', 'compare delegations with a written policy'], 'fr': ['lire une entrée d\'ACL (bénéficiaire, droit, objet)', 'repérer les délégations équivalentes à une appartenance tier 0', 'comparer les délégations à une politique écrite']},
    mistakes: {'en': ['reviewing only group members and never ACLs', 'judging a right without looking at the object it applies to'], 'fr': ['revoir seulement les membres des groupes, jamais les ACL', 'juger un droit sans regarder l\'objet auquel il s\'applique']},
    builds: ['l3-ad'],
  ),
  Lesson(
    id: 'l4-ad-auth', level: 4, skill: 'logs', lab: 'ad-03',
    title: {'en': 'Kerberos, and the events a domain controller records', 'fr': 'Kerberos, et les événements qu\'enregistre un contrôleur de domaine'},
    intro: {'en': 'In an Active Directory domain, signing in with Kerberos is two steps. First the user proves their password to the domain controller and receives a ticket-granting ticket (event 4768; a wrong password gives 4771, pre-authentication failed). Then, for each service (file shares, databases, web apps), the user asks for a service ticket (4769). Service tickets are encrypted with the service account\'s key; with legacy RC4 encryption and a weak service password, an attacker who collects tickets can try passwords offline. Two patterns therefore matter to defenders: one source failing pre-authentication across many accounts (password spraying), and one account requesting weak service tickets for many services in a short time. NTLM and logon events (4624, 4625) complete the picture.', 'fr': 'Dans un domaine Active Directory, se connecter avec Kerberos se fait en deux temps. D\'abord l\'utilisateur prouve son mot de passe au contrôleur de domaine et reçoit un ticket TGT (événement 4768 ; un mauvais mot de passe donne 4771, pré-authentification échouée). Ensuite, pour chaque service (partages, bases de données, applications web), il demande un ticket de service (4769). Les tickets de service sont chiffrés avec la clé du compte de service ; avec l\'ancien chiffrement RC4 et un mot de passe faible, un attaquant qui collecte des tickets peut essayer des mots de passe hors ligne. Deux schémas comptent donc pour les défenseurs : une source qui échoue la pré-authentification sur beaucoup de comptes (pulvérisation), et un compte qui demande des tickets de service faibles pour beaucoup de services en peu de temps. NTLM et les événements de connexion (4624, 4625) complètent le tableau.'},
    commands: {'en': [('jq -r \'select(.event_id==4771) | .src_ip\' dc01_security.jsonl | sort | uniq -c', 'failures per source'), ('jq -r \'select(.encryption=="RC4") | [.time,.account,.service] | @tsv\' dc01_security.jsonl', 'weak service tickets')], 'fr': [('jq -r \'select(.event_id==4771) | .src_ip\' dc01_security.jsonl | sort | uniq -c', 'échecs par source'), ('jq -r \'select(.encryption=="RC4") | [.time,.account,.service] | @tsv\' dc01_security.jsonl', 'tickets de service faibles')]},
    quiz: {'en': Quiz('One address produces a 4771 for 30 different accounts in two minutes. This most likely means…', ['one user mistyping', 'password spraying', 'a domain controller restart'], 1, 'One password tried across many accounts is spraying.'), 'fr': Quiz('Une adresse produit un 4771 pour 30 comptes différents en deux minutes. Cela signifie probablement…', ['un utilisateur qui se trompe', 'une pulvérisation de mots de passe', 'un redémarrage du contrôleur'], 1, 'Un mot de passe essayé sur beaucoup de comptes, c\'est une pulvérisation.')},
    objectives: {'en': ['explain TGT and service tickets', 'read 4768, 4769 and 4771 events', 'recognise spraying and bulk weak-ticket requests'], 'fr': ['expliquer TGT et tickets de service', 'lire les événements 4768, 4769 et 4771', 'reconnaître la pulvérisation et les demandes massives de tickets faibles']},
    mistakes: {'en': ['counting failures per account and missing one failure on each of many accounts', 'ignoring the encryption type of service tickets'], 'fr': ['compter les échecs par compte et manquer un échec sur chacun de nombreux comptes', 'ignorer le chiffrement des tickets de service']},
    builds: ['l4-ad-acl', 'l2-logs'],
  ),
  Lesson(
    id: 'l5-ad-paths', level: 5, skill: 'privesc', lab: 'ad-04',
    title: {'en': 'Attack paths and tiering', 'fr': 'Chemins d\'attaque et tiering'},
    intro: {'en': 'Attackers rarely break into the most powerful account directly; they chain small relationships. A phished user belongs to a group, the group is local admin of a workstation, an administrator once logged on to that workstation and left a session, and taking over that session gives the administrator\'s rights. Seen as a graph (accounts, groups and computers as nodes; membership, admin rights, sessions and delegations as edges), each route to tier 0 is a path. Defenders use the same graph: find every path, then cut choke points (relationships many paths share) rather than chasing single sessions. Tiering prevents whole classes of paths: tier-0 accounts sign in only to tier-0 systems, so their sessions never appear on ordinary workstations.', 'fr': 'Les attaquants pénètrent rarement directement le compte le plus puissant ; ils enchaînent de petites relations. Un utilisateur hameçonné appartient à un groupe, le groupe est admin local d\'un poste, un administrateur s\'y est connecté et a laissé une session, et prendre cette session donne ses droits. Vu comme un graphe (comptes, groupes, ordinateurs comme nœuds ; appartenance, droits admin, sessions et délégations comme arêtes), chaque route vers le tier 0 est un chemin. Les défenseurs utilisent le même graphe : trouver chaque chemin, puis couper les points d\'étranglement (les liens que beaucoup de chemins partagent) plutôt que de courir après les sessions. Le tiering empêche des classes entières de chemins : les comptes tier 0 ne se connectent qu\'à des systèmes tier 0.'},
    commands: {'en': [('grep \',MemberOf,\\|,AdminTo,\' graph/edges.csv', 'memberships and admin rights'), ('awk -F, \'\$2=="HasSession"\' graph/edges.csv', 'who is logged on where')], 'fr': [('grep \',MemberOf,\\|,AdminTo,\' graph/edges.csv', 'appartenances et droits admin'), ('awk -F, \'\$2=="HasSession"\' graph/edges.csv', 'qui est connecté où')]},
    quiz: {'en': Quiz('A domain admin logs on to an ordinary workstation that a large group administers. Best lasting fix?', ['log the admin off', 'tiering: tier-0 accounts never log on to workstations', 'rename the workstation'], 1, 'Sessions come back; the tiering rule removes the class of path.'), 'fr': Quiz('Un admin du domaine se connecte sur un poste ordinaire administré par un grand groupe. Meilleure correction durable ?', ['déconnecter l\'admin', 'le tiering : un compte tier 0 ne se connecte jamais sur un poste', 'renommer le poste'], 1, 'Les sessions reviennent ; la règle de tiering supprime la classe de chemin.')},
    objectives: {'en': ['model the directory as a graph', 'enumerate paths to tier 0', 'choose a choke point and a tiering fix'], 'fr': ['modéliser l\'annuaire comme un graphe', 'énumérer les chemins vers le tier 0', 'choisir un point d\'étranglement et une correction de tiering']},
    mistakes: {'en': ['fixing one path and missing a parallel one', 'treating sessions as permanent configuration'], 'fr': ['corriger un chemin et en manquer un parallèle', 'traiter les sessions comme une configuration permanente']},
    builds: ['l4-ad-acl', 'l3-ad'],
  ),
  Lesson(
    id: 'l5-ad-defense', level: 5, skill: 'detection', lab: 'ad-05',
    title: {'en': 'Defending a directory: from findings to a remediation plan', 'fr': 'Défendre un annuaire : des constats au plan de remédiation'},
    intro: {'en': 'A directory incident ends with a plan someone else can execute. Order matters: contain first (disable the account, isolate the source machine, reset what was exposed), then eradicate (remove added memberships, keys and delegations), then harden (fix the misconfiguration and the policy that allowed it: stale delegations, service accounts with weak passwords, tier-0 logons on workstations), then monitor (detections for the behaviour you saw: tier-0 group changes by non-tier-0 accounts, spraying, bulk weak tickets) and finally validate (replay the evidence and check every alert fires; confirm the delegation is gone). Each step should name its owner and how you will know it worked.', 'fr': 'Un incident d\'annuaire se termine par un plan qu\'une autre personne peut exécuter. L\'ordre compte : confiner d\'abord (désactiver le compte, isoler la machine source, réinitialiser ce qui a été exposé), puis éradiquer (retirer les appartenances, clés et délégations ajoutées), puis durcir (corriger la mauvaise configuration et la politique qui l\'a permise : délégations périmées, comptes de service aux mots de passe faibles, connexions tier 0 sur des postes), puis surveiller (des détections du comportement observé : changements de groupes tier 0 par des comptes non tier 0, pulvérisation, tickets faibles en masse) et enfin valider (rejouer les preuves et vérifier que chaque alerte se déclenche ; confirmer que la délégation a disparu). Chaque étape doit nommer son responsable et la preuve de son efficacité.'},
    commands: {'en': [('python3 form_check.py remediation_plan.md \'Immediate containment\' Eradication Hardening Monitoring Validation', 'check the plan\'s form'), ('python3 mdetect.py check rule.txt', 'score your detection on held-out events')], 'fr': [('python3 form_check.py remediation_plan.md \'Immediate containment\' Eradication Hardening Monitoring Validation', 'vérifier la forme du plan'), ('python3 mdetect.py check rule.txt', 'noter ta détection sur des événements tenus à part')]},
    quiz: {'en': Quiz('A service account abused a forgotten delegation to join a tier-0 group. Which belongs under Hardening?', ['disable the account now', 'remove the stale delegation and move service accounts to managed passwords', 'replay the events'], 1, 'Hardening fixes the cause; containment and validation are separate steps.'), 'fr': Quiz('Un compte de service a abusé d\'une délégation oubliée pour rejoindre un groupe tier 0. Que mettre sous Durcissement ?', ['désactiver le compte maintenant', 'supprimer la délégation périmée et passer aux mots de passe gérés', 'rejouer les événements'], 1, 'Le durcissement corrige la cause ; confinement et validation sont des étapes à part.')},
    objectives: {'en': ['order containment, eradication, hardening, monitoring, validation', 'turn an observed behaviour into a detection', 'write a plan with owners and checks'], 'fr': ['ordonner confinement, éradication, durcissement, surveillance, validation', 'transformer un comportement observé en détection', 'rédiger un plan avec responsables et vérifications']},
    mistakes: {'en': ['hardening before containing, while the intruder still has access', 'a plan without a way to verify each step'], 'fr': ['durcir avant de confiner, quand l\'intrus a encore accès', 'un plan sans moyen de vérifier chaque étape']},
    builds: ['l5-ad-paths', 'l4-ad-auth', 'l4-detection'],
  ),
  Lesson(
    id: 'l3-hunting', level: 3, skill: 'detection', lab: 'th-01',
    title: {'en': 'Threat hunting: start from a hypothesis', 'fr': 'Chasse aux menaces : partir d\'une hypothèse'},
    intro: {'en': 'Alerts catch what someone already wrote a rule for. Threat hunting looks for what no rule caught yet, on purpose and with a method. A hunt starts from a hypothesis that data can confirm or refute, for example \'if malware generates domain names, one machine resolves many random names that mostly do not exist\'. Then: choose the data that can test it (DNS logs), define a measure (distinct non-existent names per host per day), describe normal (the baseline), and look at what departs from it. Every outlier needs an explanation: some are benign (a build server resolving many mirrors). A hunt ends with a result either way, and a confirmed finding becomes an incident and, later, a detection.', 'fr': 'Les alertes attrapent ce pour quoi quelqu\'un a déjà écrit une règle. La chasse cherche ce qu\'aucune règle n\'a encore vu, volontairement et avec une méthode. Une chasse part d\'une hypothèse que les données peuvent confirmer ou réfuter, par exemple « si un malware génère des noms de domaine, une machine résout beaucoup de noms aléatoires qui n\'existent pas pour la plupart ». Ensuite : choisir les données qui la testent (journaux DNS), définir une mesure (noms inexistants distincts par machine et par jour), décrire la normale (la ligne de base) et regarder ce qui s\'en écarte. Chaque anomalie demande une explication : certaines sont bénignes (un serveur de compilation qui résout beaucoup de miroirs). Une chasse se termine par un résultat dans tous les cas, et une découverte confirmée devient un incident puis une détection.'},
    commands: {'en': [('cut -d, -f2 dns.csv | sort | uniq -c | sort -n | tail', 'queries per host'), ('awk -F, \'\$4=="NXDOMAIN"{print \$2}\' dns.csv | sort | uniq -c | sort -n | tail', 'non-existent answers per host')], 'fr': [('cut -d, -f2 dns.csv | sort | uniq -c | sort -n | tail', 'requêtes par machine'), ('awk -F, \'\$4=="NXDOMAIN"{print \$2}\' dns.csv | sort | uniq -c | sort -n | tail', 'réponses inexistantes par machine')]},
    quiz: {'en': Quiz('Your hunt finds that the build server resolves 70 distinct names a day. What next?', ['open an incident', 'check whether its role explains it before concluding', 'delete the logs'], 1, 'Outliers need explanations; context separates benign from malicious.'), 'fr': Quiz('Ta chasse montre que le serveur de compilation résout 70 noms distincts par jour. Ensuite ?', ['ouvrir un incident', 'vérifier si son rôle l\'explique avant de conclure', 'supprimer les journaux'], 1, 'Les anomalies demandent des explications ; le contexte sépare le bénin du malveillant.')},
    objectives: {'en': ['write a testable hunting hypothesis', 'choose data and a measure to test it', 'separate benign outliers from findings'], 'fr': ['écrire une hypothèse de chasse testable', 'choisir des données et une mesure pour la tester', 'séparer anomalies bénignes et découvertes']},
    mistakes: {'en': ['hunting without a hypothesis and drowning in data', 'reporting the first outlier without checking its context'], 'fr': ['chasser sans hypothèse et se noyer dans les données', 'signaler la première anomalie sans vérifier son contexte']},
    builds: ['l2-approach', 'l3-soc'],
  ),
  Lesson(
    id: 'l4-hunting-stacking', level: 4, skill: 'detection', lab: 'th-02',
    title: {'en': 'Stacking: what is rare is worth a look', 'fr': 'L\'empilement : ce qui est rare mérite un regard'},
    intro: {'en': 'Stacking means counting how often each value appears across many machines: executable paths, parent-child pairs, services, scheduled tasks, user agents. Most values are common because every machine does the same things; an intruder\'s tools tend to sit in the long tail, seen on one or two machines. Stacking does not prove anything: a vendor tool installed on one server is rare too. Rank the long tail, then check each candidate against context (inventory, change tickets, owner), and look for supporting signs: a name imitating a system process, an unusual folder such as /tmp or a hidden directory, a schedule. The output is a short list of explained items and the few that deserve an incident.', 'fr': 'Empiler, c\'est compter combien de fois chaque valeur apparaît sur beaucoup de machines : chemins d\'exécutables, couples parent-enfant, services, tâches planifiées, agents utilisateurs. La plupart des valeurs sont courantes parce que chaque machine fait la même chose ; les outils d\'un intrus sont dans la longue traîne, vus sur une ou deux machines. L\'empilement ne prouve rien : un outil d\'éditeur installé sur un seul serveur est rare aussi. Classe la longue traîne, vérifie chaque candidat face au contexte (inventaire, tickets, responsable), et cherche des signes qui l\'appuient : un nom qui imite un processus système, un dossier inhabituel comme /tmp ou un répertoire caché, un rythme. Le résultat est une courte liste d\'éléments expliqués et les rares qui méritent un incident.'},
    commands: {'en': [('cut -d, -f2 executions.csv | sort | uniq -c | sort -n | head', 'the rarest paths'), ('grep -F kworker executions.csv', 'where one candidate runs')], 'fr': [('cut -d, -f2 executions.csv | sort | uniq -c | sort -n | head', 'les chemins les plus rares'), ('grep -F kworker executions.csv', 'où tourne un candidat')]},
    quiz: {'en': Quiz('A binary named like a kernel thread runs from /var/tmp/.cache on one server. Why is the name itself suspicious?', ['kernel threads are not files on disk', 'names are always random', 'it is too short'], 0, 'Real kernel workers have no executable file; a file with that name is masquerading.'), 'fr': Quiz('Un binaire nommé comme un thread du noyau tourne depuis /var/tmp/.cache sur un serveur. Pourquoi le nom est-il suspect ?', ['les threads du noyau ne sont pas des fichiers', 'les noms sont toujours aléatoires', 'il est trop court'], 0, 'Les vrais threads du noyau n\'ont pas de fichier ; un fichier de ce nom usurpe.')},
    objectives: {'en': ['stack a field across hosts', 'rank the long tail', 'explain or escalate each rare item with context'], 'fr': ['empiler un champ sur plusieurs machines', 'classer la longue traîne', 'expliquer ou escalader chaque élément rare avec le contexte']},
    mistakes: {'en': ['treating rare as malicious', 'stacking a field so unique (like a full command line with timestamps) that everything is rare'], 'fr': ['traiter le rare comme malveillant', 'empiler un champ si unique (une ligne de commande avec horodatage) que tout est rare']},
    builds: ['l3-hunting'],
  ),
  Lesson(
    id: 'l4-hunting-timing', level: 4, skill: 'detection', lab: 'th-03',
    title: {'en': 'Timing and frequency: what thresholds miss', 'fr': 'Rythme et fréquence : ce que les seuils manquent'},
    intro: {'en': 'Detection thresholds are usually set per short window (10 failures in a minute). Patient attackers stay under them: one try per hour, a different account each time, for a week. Hunting changes the window and the unit of counting. Aggregate over days instead of minutes; count distinct entities (accounts per source, hosts per domain) instead of events; and look at regularity (machines on a schedule are evenly spaced, people are bursty). Measure the benign baseline the same way: a misconfigured printer retries one account in bursts, a user retries their own account. The new measure often becomes a better rule.', 'fr': 'Les seuils de détection se règlent souvent sur une courte fenêtre (10 échecs en une minute). Un attaquant patient reste dessous : un essai par heure, un compte différent à chaque fois, pendant une semaine. La chasse change la fenêtre et l\'unité de comptage. Agrège sur des jours au lieu de minutes ; compte des entités distinctes (comptes par source, machines par domaine) au lieu d\'événements ; et regarde la régularité (une machine programmée est régulière, un humain fonctionne par rafales). Mesure la ligne de base bénigne de la même façon : une imprimante mal configurée réessaie un compte par rafales, un utilisateur réessaie le sien. La nouvelle mesure devient souvent une meilleure règle.'},
    commands: {'en': [('awk -F, \'\$4=="fail"{print \$2}\' auth_week.csv | sort | uniq -c | sort -n | tail', 'failures per source over the week'), ('awk -F, \'\$2=="203.0.113.80"{print \$3}\' auth_week.csv | sort -u | wc -l', 'distinct accounts for one source')], 'fr': [('awk -F, \'\$4=="fail"{print \$2}\' auth_week.csv | sort | uniq -c | sort -n | tail', 'échecs par source sur la semaine'), ('awk -F, \'\$2=="203.0.113.80"{print \$3}\' auth_week.csv | sort -u | wc -l', 'comptes distincts pour une source')]},
    quiz: {'en': Quiz('Which measure best reveals one guess per hour across 60 accounts?', ['failures per account per minute', 'distinct accounts per source per day', 'total logins per day'], 1, 'Spreading over accounts and time defeats per-account and per-minute counts.'), 'fr': Quiz('Quelle mesure révèle le mieux un essai par heure sur 60 comptes ?', ['échecs par compte par minute', 'comptes distincts par source par jour', 'connexions totales par jour'], 1, 'Répartir sur les comptes et le temps déjoue les comptages par compte et par minute.')},
    objectives: {'en': ['choose the aggregation window', 'count distinct entities', 'compare regular and bursty behaviour'], 'fr': ['choisir la fenêtre d\'agrégation', 'compter des entités distinctes', 'comparer comportements réguliers et en rafales']},
    mistakes: {'en': ['hunting with the same window the rule already uses', 'flagging the loudest source instead of the most deliberate one'], 'fr': ['chasser avec la même fenêtre que la règle', 'signaler la source la plus bruyante au lieu de la plus délibérée']},
    builds: ['l4-hunting-stacking', 'l4-detection'],
  ),
  Lesson(
    id: 'l5-hunting-repeatable', level: 5, skill: 'detection', lab: 'det-03',
    title: {'en': 'Hunting without a starting point, and making hunts repeatable', 'fr': 'Chasser sans point de départ, et rendre les chasses reproductibles'},
    intro: {'en': 'Some hunts start with nothing but data and a question: is anything here behaving like something we do not want? Combine the earlier techniques: baseline prevalence (how many hosts use each destination), stack the rare, then test timing (regular intervals, around the clock) and size (constant small requests). Command-and-control beaconing often shows all three: a rare destination, one host, fixed intervals with small jitter, identical sizes. Write the hunt down as a repeatable procedure (data, query, measure, thresholds, known exceptions) so it can be run again next week, and so its measure can become a detection rule.', 'fr': 'Certaines chasses partent seulement de données et d\'une question : quelque chose se comporte-t-il ici comme ce que nous ne voulons pas ? Combine les techniques : prévalence de référence (combien de machines utilisent chaque destination), empilement du rare, puis rythme (intervalles réguliers, jour et nuit) et taille (petites requêtes constantes). Une balise de commande et contrôle montre souvent les trois : une destination rare, une machine, des intervalles fixes avec peu de variation, des tailles identiques. Écris la chasse comme une procédure reproductible (données, requête, mesure, seuils, exceptions connues) pour la relancer la semaine suivante et transformer sa mesure en règle de détection.'},
    commands: {'en': [('tail -n +2 proxy.csv | cut -d, -f2,3 | sort -u | cut -d, -f2 | sort | uniq -c | sort -n | head', 'destinations used by the fewest hosts'), ('grep \',ws-17,\' proxy.csv | cut -d, -f1 | head', 'the times of one host\'s connections')], 'fr': [('tail -n +2 proxy.csv | cut -d, -f2,3 | sort -u | cut -d, -f2 | sort | uniq -c | sort -n | head', 'destinations utilisées par le moins de machines'), ('grep \',ws-17,\' proxy.csv | cut -d, -f1 | head', 'les heures des connexions d\'une machine')]},
    quiz: {'en': Quiz('Every host checks for updates hourly with large jitter. Is that beaconing?', ['yes, it is periodic', 'no: it is common to all hosts and irregular; beaconing is rare, regular and constant', 'only at night'], 1, 'Prevalence and regularity together separate beacons from routine periodic traffic.'), 'fr': Quiz('Chaque machine vérifie les mises à jour toutes les heures avec un grand décalage. Est-ce une balise ?', ['oui, c\'est périodique', 'non : c\'est commun à toutes les machines et irrégulier ; une balise est rare, régulière et constante', 'seulement la nuit'], 1, 'Prévalence et régularité ensemble séparent les balises du trafic périodique de routine.')},
    objectives: {'en': ['combine prevalence, timing and size', 'recognise beaconing', 'write a hunt as a repeatable procedure'], 'fr': ['combiner prévalence, rythme et taille', 'reconnaître une balise', 'écrire une chasse comme une procédure reproductible']},
    mistakes: {'en': ['calling any periodic traffic malicious', 'hunts that live only in someone\'s head'], 'fr': ['qualifier de malveillant tout trafic périodique', 'des chasses qui n\'existent que dans la tête de quelqu\'un']},
    builds: ['l4-hunting-timing'],
  ),
  Lesson(
    id: 'l5-hunt-report', level: 5, skill: 'detection', lab: 'th-04',
    title: {'en': 'Intelligence-driven hunts and hunt reports', 'fr': 'Chasses guidées par le renseignement et rapports de chasse'},
    intro: {'en': 'Intelligence notes describe how a group operates: its behaviours (TTPs) matter more than its addresses, which change. A professional hunt turns each behaviour into a hypothesis that your data can test, runs it across the right sources, rules out the legitimate look-alikes (TXT records are also used for mail security), and reports: the hypothesis, the data and method, findings with evidence, what was ruled out and why, the detection handed over, and recommendations. A negative result is still a result: say what you could not see and why (missing logs are findings too).', 'fr': 'Les notes de renseignement décrivent la façon d\'opérer d\'un groupe : ses comportements (TTP) comptent plus que ses adresses, qui changent. Une chasse professionnelle transforme chaque comportement en hypothèse testable sur tes données, la lance sur les bonnes sources, écarte les sosies légitimes (les enregistrements TXT servent aussi à la sécurité mail) et rend compte : hypothèse, données et méthode, découvertes avec preuves, ce qui a été écarté et pourquoi, la détection livrée et les recommandations. Un résultat négatif reste un résultat : dis ce que tu n\'as pas pu voir et pourquoi (des journaux manquants sont aussi une découverte).'},
    commands: {'en': [('awk -F, \'\$4=="TXT"{print \$2}\' evidence/dns.csv | sort | uniq -c', 'who sends TXT queries'), ('python3 form_check.py hunt_report.md Hypothesis \'Data and method\' Findings', 'check the report\'s form')], 'fr': [('awk -F, \'\$4=="TXT"{print \$2}\' evidence/dns.csv | sort | uniq -c', 'qui envoie des requêtes TXT'), ('python3 form_check.py hunt_report.md Hypothesis \'Data and method\' Findings', 'vérifier la forme du rapport')]},
    quiz: {'en': Quiz('An intel note lists a group\'s IP addresses and its habit of scheduled-task persistence. Which lasts longer as a hunting lead?', ['the IP addresses', 'the scheduled-task behaviour', 'both expire the same day'], 1, 'Behaviours are costly to change; infrastructure is cheap to replace.'), 'fr': Quiz('Une note liste les adresses IP d\'un groupe et son habitude de persister par tâches planifiées. Quelle piste dure le plus longtemps ?', ['les adresses IP', 'le comportement de tâche planifiée', 'les deux expirent le même jour'], 1, 'Les comportements coûtent cher à changer ; l\'infrastructure se remplace facilement.')},
    objectives: {'en': ['turn intelligence into hypotheses', 'rule out legitimate look-alikes', 'write a hunt report and hand over a detection'], 'fr': ['transformer le renseignement en hypothèses', 'écarter les sosies légitimes', 'rédiger un rapport de chasse et livrer une détection']},
    mistakes: {'en': ['hunting only for the note\'s IP addresses', 'a report with findings but no method, so nobody can repeat it'], 'fr': ['chasser seulement les adresses IP de la note', 'un rapport avec des découvertes mais sans méthode, impossible à refaire']},
    builds: ['l5-hunting-repeatable'],
  ),
];
