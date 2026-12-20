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
    id: 'l1-dns', level: 1, skill: 'networking', lab: '',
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
];
