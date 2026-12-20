#!/usr/bin/env python3
"""Unguided presentation ("cases") for every unguided lab in app/assets/mobsec/labs.json.

An unguided lab is shown as a case: a neutral code, a scenario title and brief (artifacts,
constraints, objective), and nothing that names its discipline or technique. It installs under
/root/cases/<code>, not /root/labs/<id>. Its classification (domains, skills, unit) stays in the
catalogue for tracking and recommendations; the app never shows it before the case is solved.

After a solve the app asks five questions (problem, approach, tool, reasoning, explanation)
before revealing the debrief; mastery needs them (app/lib/mobsec/cases.dart). Wrong options are
taken from other cases of different domains, so a question never names this case's domain
alone.

Run after labs/evolution_labs.py and labs/mixed_labs.py (they rewrite their own entries):

    python3 labs/cases.py
"""
import hashlib
import json
import os

ASSETS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "app", "assets", "mobsec")


def code(lab_id):
    return "case-" + hashlib.sha256(("mobsec-case:" + lab_id).encode()).hexdigest()[:4]


def t(en, fr):
    return {"en": en, "fr": fr}


# id: title, brief, domains, first (neutral) hint or None, problem, approach, tool, why,
#     method steps (3, in order), concepts, techniques, alternatives
CASES = {
    "crypto-05": dict(
        title=t("A line from an old dump", "Une ligne d'une vieille fuite"),
        brief=t("leak.txt was posted publicly after a breach. words.txt is a list the team keeps. Recover the account's password using only these files. The flag is MOBSEC{the password}.",
                "leak.txt a été publié après une fuite. words.txt est une liste que l'équipe garde. Retrouve le mot de passe du compte avec ces seuls fichiers. Le drapeau est MOBSEC{le mot de passe}."),
        domains=["crypto", "passwords"], hint0=None,
        problem=t("A password stored as a salted fast hash, chosen from a common list", "Un mot de passe stocké en empreinte rapide salée, choisi dans une liste courante"),
        approach=t("Hash every candidate with the same salt and compare", "Hacher chaque candidat avec le même sel et comparer"),
        tool="python3",
        why=t("The salt is public and the hash is fast, so each guess costs one hash", "Le sel est public et l'empreinte rapide : chaque essai coûte un calcul"),
        steps=t(["Read the salt and the hash in leak.txt", "Hash salt + each word of words.txt", "Keep the word whose hash matches"],
                ["Lire le sel et l'empreinte dans leak.txt", "Hacher sel + chaque mot de words.txt", "Garder le mot dont l'empreinte correspond"]),
        concepts=t(["salted hash", "dictionary attack", "fast vs slow password hashes"], ["empreinte salée", "attaque par dictionnaire", "hachage rapide ou lent"]),
        techniques=t(["Dictionary attack: the password came from a list, so the list is the search space"], ["Attaque par dictionnaire : le mot de passe vient d'une liste, la liste est l'espace de recherche"]),
        alternatives=t("hashcat or john with the salt format; a slow hash (bcrypt, argon2) would make each guess costly.", "hashcat ou john avec le format du sel ; une empreinte lente (bcrypt, argon2) rendrait chaque essai coûteux.")),
    "pass-03": dict(
        title=t("The archive nobody can open", "L'archive que personne n'ouvre"),
        brief=t("secret.zip was found on a departed colleague's desk, next to words.txt. Get what is inside; the flag is there.",
                "secret.zip a été trouvée sur le bureau d'un collègue parti, à côté de words.txt. Récupère son contenu ; le drapeau y est."),
        domains=["passwords"], hint0=None,
        problem=t("An archive protected by a weak password taken from a list", "Une archive protégée par un mot de passe faible tiré d'une liste"),
        approach=t("Try each word of the list as the archive's password", "Essayer chaque mot de la liste comme mot de passe de l'archive"),
        tool="unzip",
        why=t("An archive can be tried offline, without any limit on attempts", "Une archive s'essaie hors ligne, sans limite de tentatives"),
        steps=t(["Notice the archive asks for a password", "Loop over words.txt with unzip -P", "Read the extracted file"],
                ["Voir que l'archive demande un mot de passe", "Boucler sur words.txt avec unzip -P", "Lire le fichier extrait"]),
        concepts=t(["offline guessing", "archive encryption"], ["essais hors ligne", "chiffrement d'archive"]),
        techniques=t(["Wordlist attack on the archive: no lockout offline"], ["Attaque par liste sur l'archive : aucun blocage hors ligne"]),
        alternatives=t("zip2john + john, or fcrackzip.", "zip2john + john, ou fcrackzip.")),
    "web-09": dict(
        title=t("The member area on 8089", "L'espace membre sur 8089"),
        brief=t("Start the case: a small member site answers on 127.0.0.1:8089. You are an ordinary visitor. Reach what only its administrator sees.",
                "Démarre le cas : un petit site membre répond sur 127.0.0.1:8089. Tu es un visiteur ordinaire. Atteins ce que seul son administrateur voit."),
        domains=["web", "crypto"], hint0=None,
        problem=t("The server trusts a session value the client controls (encoded, not signed)", "Le serveur croit une valeur de session contrôlée par le client (encodée, pas signée)"),
        approach=t("Decode the session value, change who you are, send it back", "Décoder la valeur de session, changer d'identité, la renvoyer"),
        tool="curl",
        why=t("Without a signature or server-side session, whatever the client sends is believed", "Sans signature ni session côté serveur, tout ce que le client envoie est cru"),
        steps=t(["Get a session value as a visitor", "Decode it and replace the user with admin", "Send the modified value and read the page"],
                ["Obtenir une valeur de session en visiteur", "La décoder et remplacer l'utilisateur par admin", "Renvoyer la valeur modifiée et lire la page"]),
        concepts=t(["encoding is not signing", "client-side trust", "session tokens"], ["encoder n'est pas signer", "confiance côté client", "jetons de session"]),
        techniques=t(["Token tampering: the token's content decides your role"], ["Falsification de jeton : son contenu décide ton rôle"]),
        alternatives=t("python3 with urllib; the fix is a signed token (HMAC) or a server-side session.", "python3 avec urllib ; la correction est un jeton signé (HMAC) ou une session côté serveur.")),
    "net-01": dict(
        title=t("Something is awake", "Quelque chose est réveillé"),
        brief=t("Start the case. A program on this phone now waits for visitors on 127.0.0.1. Find it and get it to hand over the flag.",
                "Démarre le cas. Un programme de ce téléphone attend maintenant des visiteurs sur 127.0.0.1. Trouve-le et obtiens de lui le drapeau."),
        domains=["networking"], hint0=None,
        problem=t("An unknown local service that answers a simple text command", "Un service local inconnu qui répond à une commande texte simple"),
        approach=t("List listening ports, connect, read its greeting and answer it", "Lister les ports en écoute, se connecter, lire son accueil et y répondre"),
        tool="nc",
        why=t("A service tells you what it expects once you talk to it", "Un service dit ce qu'il attend dès qu'on lui parle"),
        steps=t(["Find the listening port", "Connect to it and read the greeting", "Send the expected word and read the reply"],
                ["Trouver le port en écoute", "S'y connecter et lire l'accueil", "Envoyer le mot attendu et lire la réponse"]),
        concepts=t(["ports and listening sockets", "banner grabbing", "text protocols"], ["ports et sockets en écoute", "lecture de bannière", "protocoles texte"]),
        techniques=t(["Service discovery then manual protocol interaction"], ["Découverte de service puis dialogue manuel"]),
        alternatives=t("ss -tln or netstat to find it, python3 sockets to talk to it.", "ss -tln ou netstat pour le trouver, sockets python3 pour lui parler.")),
    "net-06": dict(
        title=t("A recording from the office", "Un enregistrement du bureau"),
        brief=t("ftp.pcap was recorded on the office network last week. A secret crossed the wire during it. Recover the secret; it is the flag.",
                "ftp.pcap a été enregistré sur le réseau du bureau la semaine dernière. Un secret y a circulé. Retrouve-le ; c'est le drapeau."),
        domains=["networking", "forensics"], hint0=None,
        problem=t("A clear-text login whose password was split across several packets", "Une connexion en clair dont le mot de passe est coupé en plusieurs paquets"),
        approach=t("Read the recorded payloads in order and join the pieces", "Lire les contenus enregistrés dans l'ordre et recoller les morceaux"),
        tool="tcpdump",
        why=t("The protocol sends credentials unencrypted; only the packet split hides them", "Le protocole envoie les identifiants sans chiffrement ; seul le découpage les cache"),
        steps=t(["Print the capture's payloads as text", "Find the login exchange", "Join the parts of the password"],
                ["Afficher les contenus de la capture en texte", "Trouver l'échange de connexion", "Recoller les parties du mot de passe"]),
        concepts=t(["clear-text protocols", "TCP segmentation", "packet captures"], ["protocoles en clair", "segmentation TCP", "captures réseau"]),
        techniques=t(["Payload reading and stream reassembly"], ["Lecture des contenus et réassemblage du flux"]),
        alternatives=t("tshark's follow tcp stream, or strings on the file.", "« follow tcp stream » de tshark, ou strings sur le fichier.")),
    "cont-02": dict(
        title=t("Review before deploy", "Relecture avant mise en ligne"),
        brief=t("The team deploys docker-compose.yml tonight. Security asked one question: can a single service take over the machine that runs it? Answer with MOBSEC{<service name>_<what it adds>}.",
                "L'équipe déploie docker-compose.yml ce soir. La sécurité pose une question : un seul service peut-il prendre la machine qui l'exécute ? Réponds avec MOBSEC{<nom du service>_<ce qu'il ajoute>}."),
        domains=["containers", "privesc"],
        hint0=t("Read the file service by service and ask, for each one, what it is allowed to do outside itself.",
                "Lis le fichier service par service et demande-toi, pour chacun, ce qu'il a le droit de faire hors de lui-même."),
        problem=t("A service runs privileged and adds a powerful capability, breaking isolation", "Un service tourne en privilégié et ajoute une capacité puissante : l'isolation tombe"),
        approach=t("Review each service's security settings in the configuration", "Relire les réglages de sécurité de chaque service dans la configuration"),
        tool="grep",
        why=t("Those settings give the service nearly the host's full power", "Ces réglages donnent au service presque tout le pouvoir de l'hôte"),
        steps=t(["List the services", "Check each one's privileged, cap_add and mounts", "Name the service and what it adds"],
                ["Lister les services", "Vérifier privileged, cap_add et montages de chacun", "Nommer le service et ce qu'il ajoute"]),
        concepts=t(["container isolation", "Linux capabilities", "configuration review"], ["isolation des conteneurs", "capacités Linux", "relecture de configuration"]),
        techniques=t(["Static configuration review: no need to run anything"], ["Relecture statique de configuration : rien à exécuter"]),
        alternatives=t("A linter or policy checker for compose files (for example rules that forbid privileged: true).", "Un linter ou vérificateur de règles pour compose (par exemple interdire privileged: true).")),
    "mob-02": dict(
        title=t("A copy of a phone folder", "La copie d'un dossier de téléphone"),
        brief=t("A rooted test phone gave us a copy of an app's private folder. The developers say everything sensitive is protected. Check the claim and recover the backup code.",
                "Un téléphone de test rooté nous a donné la copie du dossier privé d'une app. Les développeurs disent que tout ce qui est sensible est protégé. Vérifie et retrouve le code de secours."),
        domains=["mobile", "crypto"],
        hint0=t("List everything in the folder and open the small text files first: what does the app remember about its user?",
                "Liste tout le dossier et ouvre d'abord les petits fichiers texte : que retient l'app de son utilisateur ?"),
        problem=t("Secrets kept in the app's settings files, only encoded", "Des secrets gardés dans les fichiers de réglages de l'app, seulement encodés"),
        approach=t("Read the stored settings and decode their values", "Lire les réglages stockés et décoder leurs valeurs"),
        tool="base64",
        why=t("Encoding has no key: anyone with the files can reverse it", "Un encodage n'a pas de clé : quiconque a les fichiers l'inverse"),
        steps=t(["Find the settings files in the folder", "Spot the value that looks encoded", "Decode it"],
                ["Trouver les fichiers de réglages", "Repérer la valeur qui semble encodée", "La décoder"]),
        concepts=t(["app private storage", "encoding is not encryption", "rooted-device threat model"], ["stockage privé des apps", "encoder n'est pas chiffrer", "menace d'un appareil rooté"]),
        techniques=t(["Local data review of the app's folder"], ["Revue des données locales du dossier de l'app"]),
        alternatives=t("adb backup / run-as on a debuggable app; the fix is the platform keystore and encrypted storage.", "adb backup / run-as sur une app debuggable ; la correction est le keystore et un stockage chiffré.")),
    "osint-02": dict(
        title=t("Night owls", "Oiseaux de nuit"),
        brief=t("All data here is fictional. Three sources mention people called night owl. Which paste was written by the forum user night_owl_77? Its note is the flag.",
                "Toutes les données sont fictives. Trois sources parlent de gens appelés night owl. Quel message a été écrit par l'utilisateur du forum night_owl_77 ? Sa note est le drapeau."),
        domains=["osint"],
        hint0=t("For each source, write down which identifiers it shows: names, addresses, dates.",
                "Pour chaque source, note les identifiants qu'elle montre : noms, adresses, dates."),
        problem=t("Look-alike identities; only a shared identifier links the accounts", "Des identités ressemblantes ; seul un identifiant commun relie les comptes"),
        approach=t("Pivot from the user name to an identifier it uses, then to what that identifier signed", "Pivoter du nom vers un identifiant qu'il utilise, puis vers ce que cet identifiant a signé"),
        tool="grep",
        why=t("A reused identifier is evidence; a similar name is not", "Un identifiant réutilisé est une preuve ; un nom ressemblant ne l'est pas"),
        steps=t(["Confirm the user in the forum data", "Find the address that user commits with", "Find the paste signed by exactly that address"],
                ["Confirmer l'utilisateur dans les données du forum", "Trouver l'adresse de ses commits", "Trouver le message signé par exactement cette adresse"]),
        concepts=t(["pivoting on identifiers", "impersonation", "evidence vs resemblance"], ["pivot sur identifiants", "usurpation", "preuve ou ressemblance"]),
        techniques=t(["Identifier pivoting across sources"], ["Pivot d'identifiants entre sources"]),
        alternatives=t("jq on the forum JSON, then the same pivot.", "jq sur le JSON du forum, puis le même pivot.")),
    "forensics-01": dict(
        title=t("Holiday photo", "Photo de vacances"),
        brief=t("holiday.png was shared online. What does it reveal besides the picture? The flag is in it.",
                "holiday.png a été partagée en ligne. Que révèle-t-elle à part l'image ? Le drapeau y est."),
        domains=["forensics"], hint0=None,
        problem=t("Readable text stored inside the image file", "Du texte lisible stocké dans le fichier image"),
        approach=t("List the readable text inside the file", "Lister le texte lisible dans le fichier"),
        tool="strings",
        why=t("A file can carry text that the picture never shows", "Un fichier peut porter du texte que l'image ne montre jamais"),
        steps=t(["Look at the file beyond the picture", "Extract its readable strings", "Find the flag among them"],
                ["Regarder le fichier au-delà de l'image", "Extraire ses chaînes lisibles", "Y trouver le drapeau"]),
        concepts=t(["file metadata", "embedded text"], ["métadonnées de fichier", "texte embarqué"]),
        techniques=t(["String extraction from a binary file"], ["Extraction de chaînes d'un fichier binaire"]),
        alternatives=t("exiftool for metadata, or xxd to read the bytes.", "exiftool pour les métadonnées, ou xxd pour lire les octets.")),
    "forensics-02": dict(
        title=t("The report that won't open", "Le rapport qui ne s'ouvre pas"),
        brief=t("report.pdf will not open in any PDF reader. What is it? The flag is inside.",
                "report.pdf ne s'ouvre dans aucun lecteur PDF. Qu'est-ce que c'est ? Le drapeau est dedans."),
        domains=["forensics"], hint0=None,
        problem=t("A file whose name lies about its format", "Un fichier dont le nom ment sur son format"),
        approach=t("Identify the format from the content, then open it with the right tool", "Identifier le format par le contenu, puis l'ouvrir avec le bon outil"),
        tool="file",
        why=t("A name is a label; the first bytes say what a file is", "Un nom est une étiquette ; les premiers octets disent ce qu'est un fichier"),
        steps=t(["Ask what the file really is", "Open it as that format", "Read what it contains"],
                ["Demander ce qu'est vraiment le fichier", "L'ouvrir dans ce format", "Lire son contenu"]),
        concepts=t(["file signatures (magic bytes)", "extension vs content"], ["signatures de fichiers", "extension ou contenu"]),
        techniques=t(["Format identification by signature"], ["Identification du format par signature"]),
        alternatives=t("xxd | head to read the first bytes yourself.", "xxd | head pour lire soi-même les premiers octets.")),
    "forensics-04": dict(
        title=t("A heavy kitten", "Un chaton bien lourd"),
        brief=t("cat.png is much bigger than such a tiny image should be. Find out why.",
                "cat.png est bien plus gros qu'une si petite image ne devrait l'être. Trouve pourquoi."),
        domains=["forensics"], hint0=None,
        problem=t("Another file glued after the end of the image", "Un autre fichier collé après la fin de l'image"),
        approach=t("Look past the image's end for another file and extract it", "Chercher un autre fichier après la fin de l'image et l'extraire"),
        tool="unzip",
        why=t("Viewers stop at the image's end; the extra bytes stay invisible", "Les visionneuses s'arrêtent à la fin de l'image ; les octets en plus restent invisibles"),
        steps=t(["Compare the size with what the image needs", "Find a second file signature in the bytes", "Extract that second file"],
                ["Comparer la taille à ce que l'image demande", "Trouver une seconde signature dans les octets", "Extraire ce second fichier"]),
        concepts=t(["appended data", "file signatures", "polyglot files"], ["données ajoutées", "signatures de fichiers", "fichiers polyglottes"]),
        techniques=t(["Carving: extracting a file hidden inside another"], ["Carving : extraire un fichier caché dans un autre"]),
        alternatives=t("binwalk, or xxd to find the second signature by hand.", "binwalk, ou xxd pour trouver la seconde signature à la main.")),
    "mal-02": dict(
        title=t("Fifteen files in quarantine", "Quinze fichiers en quarantaine"),
        brief=t("15 files were quarantined this morning. iocs.txt is what partner teams already confirmed. Which file is a confirmed bad one? Its content holds the flag.",
                "15 fichiers ont été mis en quarantaine ce matin. iocs.txt est ce que des équipes partenaires ont déjà confirmé. Quel fichier est confirmé mauvais ? Son contenu porte le drapeau."),
        domains=["malware", "crypto"],
        hint0=t("Look at what iocs.txt actually contains, then make the files comparable with it.",
                "Regarde ce que contient vraiment iocs.txt, puis rends les fichiers comparables avec lui."),
        problem=t("A known-bad file must be found by its fingerprint, despite misleading names", "Un fichier connu mauvais se trouve par son empreinte, malgré des noms trompeurs"),
        approach=t("Compute every file's fingerprint and match it against the indicators", "Calculer l'empreinte de chaque fichier et la comparer aux indicateurs"),
        tool="sha256sum",
        why=t("A fingerprint depends on content only, never on the name", "Une empreinte ne dépend que du contenu, jamais du nom"),
        steps=t(["See that the indicators are SHA-256 values", "Hash every quarantined file", "Match, then read the matching file"],
                ["Voir que les indicateurs sont des SHA-256", "Hacher chaque fichier en quarantaine", "Faire correspondre, puis lire le fichier trouvé"]),
        concepts=t(["indicators of compromise", "hash matching", "misleading names"], ["indicateurs de compromission", "correspondance d'empreintes", "noms trompeurs"]),
        techniques=t(["IOC matching by hash, without executing anything"], ["Correspondance d'IOC par empreinte, sans rien exécuter"]),
        alternatives=t("A scanner with the feed loaded (for example YARA or ClamAV signatures).", "Un scanner chargé avec le flux (par exemple des signatures YARA ou ClamAV).")),
    "adv-01": dict(
        title=t("One password only", "Un seul mot de passe"),
        brief=t("checker.py accepts exactly one password, which is the flag. Find it without guessing.",
                "checker.py n'accepte qu'un mot de passe, qui est le drapeau. Trouve-le sans deviner."),
        domains=["reversing", "programming"], hint0=None,
        problem=t("A reversible transformation of the password, stored in the code", "Une transformation réversible du mot de passe, stockée dans le code"),
        approach=t("Read the code and apply each step backwards", "Lire le code et appliquer chaque étape à l'envers"),
        tool="python3",
        why=t("Each step has an inverse, so the stored constants lead back to the password", "Chaque étape a un inverse : les constantes stockées ramènent au mot de passe"),
        steps=t(["Read how the input is transformed", "Write the inverse of each step", "Apply them in reverse order to the constants"],
                ["Lire comment l'entrée est transformée", "Écrire l'inverse de chaque étape", "Les appliquer en ordre inverse aux constantes"]),
        concepts=t(["reverse engineering", "invertible operations"], ["rétro-ingénierie", "opérations inversibles"]),
        techniques=t(["Static reversing of a checker"], ["Rétro-ingénierie statique d'un vérificateur"]),
        alternatives=t("A constraint solver (z3) on the same equations.", "Un solveur de contraintes (z3) sur les mêmes équations.")),
    "adv-02": dict(
        title=t("A picture between two accounts", "Une image entre deux comptes"),
        brief=t("image.ppm was exchanged between two accounts under watch. Investigators believe it carries a message. Recover it; it is the flag.",
                "image.ppm a été échangée entre deux comptes surveillés. Les enquêteurs pensent qu'elle porte un message. Retrouve-le ; c'est le drapeau."),
        domains=["forensics", "programming"],
        hint0=t("Before writing any code, describe the file: its format, its header, and what the bytes after the header look like.",
                "Avant d'écrire du code, décris le fichier : son format, son en-tête, et l'allure des octets après l'en-tête."),
        problem=t("A message hidden in the lowest bit of each colour byte", "Un message caché dans le bit de poids faible de chaque octet de couleur"),
        approach=t("Collect the lowest bit of each pixel byte and regroup them by 8", "Récupérer le bit faible de chaque octet de pixel et les regrouper par 8"),
        tool="python3",
        why=t("Changing the last bit of a colour is invisible but carries one bit", "Changer le dernier bit d'une couleur est invisible mais porte un bit"),
        steps=t(["Skip the header to reach the pixel bytes", "Take the lowest bit of each byte", "Group the bits by 8 into characters"],
                ["Passer l'en-tête pour atteindre les pixels", "Prendre le bit faible de chaque octet", "Grouper les bits par 8 en caractères"]),
        concepts=t(["steganography", "least significant bit", "raw image formats"], ["stéganographie", "bit de poids faible", "formats d'image bruts"]),
        techniques=t(["LSB extraction"], ["Extraction des bits faibles"]),
        alternatives=t("zsteg or stegsolve for common formats.", "zsteg ou stegsolve pour les formats courants.")),
    "adv-03": dict(
        title=t("The ops portal", "Le portail ops"),
        brief=t("Start the case: the operations portal answers on 127.0.0.1:8091. You have no account. Get into /admin.",
                "Démarre le cas : le portail des opérations répond sur 127.0.0.1:8091. Tu n'as pas de compte. Entre dans /admin."),
        domains=["web"], hint0=None,
        problem=t("Several small mistakes that chain: an exposed backup with credentials and a trusted cookie", "Plusieurs petites erreurs qui s'enchaînent : une sauvegarde exposée avec des identifiants et un cookie cru"),
        approach=t("Explore forgotten paths, reuse what they leak, adjust what the client controls", "Explorer les chemins oubliés, réutiliser ce qu'ils divulguent, ajuster ce que le client contrôle"),
        tool="curl",
        why=t("Each mistake looks minor alone; chained they open the door", "Chaque erreur semble mineure seule ; enchaînées, elles ouvrent la porte"),
        steps=t(["Find the forgotten backup", "Use the credentials it holds", "Set the access cookie the portal trusts"],
                ["Trouver la sauvegarde oubliée", "Utiliser les identifiants qu'elle contient", "Poser le cookie d'accès que le portail croit"]),
        concepts=t(["information disclosure", "credential reuse", "client-side trust", "bug chaining"], ["divulgation d'informations", "réutilisation d'identifiants", "confiance côté client", "enchaînement de failles"]),
        techniques=t(["Recon, then chaining small weaknesses"], ["Reconnaissance, puis enchaînement de petites faiblesses"]),
        alternatives=t("python3 requests; a directory brute-forcer to find old paths.", "python3 requests ; un outil de découverte de chemins pour trouver les anciens.")),
    "mix-01": dict(
        title=t("Saturday night at the shop", "Samedi soir à la boutique"),
        brief=t("Saturday 03:12, the shop's monitoring raised an alert and went quiet. You have the shop server's access.log and its uploads/ folder, copied at 04:00. Find out what happened and what was taken; the flag is in what was taken. Work on the copies only; nothing needs a network.",
                "Samedi 03:12, la surveillance de la boutique a lancé une alerte puis s'est tue. Tu as access.log du serveur de la boutique et son dossier uploads/, copiés à 04:00. Trouve ce qui s'est passé et ce qui a été pris ; le drapeau est dans ce qui a été pris. Travaille sur les copies ; rien ne demande de réseau."),
        domains=["logs", "web", "forensics", "malware", "crypto"], hint0=None,
        problem=t("An intruder uploaded a disguised archive with an encoded script; the stolen data is protected by a one-byte key", "Un intrus a envoyé une archive déguisée avec un script encodé ; les données volées sont protégées par une clé d'un octet"),
        approach=t("Trace the visitor in the log, identify their upload's real format, decode the script without running it, apply its key", "Suivre le visiteur dans le journal, identifier le vrai format de son envoi, décoder le script sans l'exécuter, appliquer sa clé"),
        tool="grep, file, base64, python3",
        why=t("Each stage gives the input of the next: address → upload → script → key", "Chaque étape donne l'entrée de la suivante : adresse → envoi → script → clé"),
        steps=t(["Find the intruder's address and their upload in the log", "Recognise the upload as an archive and open it", "Decode the script statically and apply its key to the loot"],
                ["Trouver l'adresse de l'intrus et son envoi dans le journal", "Reconnaître l'envoi comme une archive et l'ouvrir", "Décoder le script sans l'exécuter et appliquer sa clé au butin"]),
        concepts=t(["web log analysis", "file signatures", "static analysis", "indicators of compromise", "XOR"], ["analyse de journaux web", "signatures de fichiers", "analyse statique", "indicateurs de compromission", "XOR"]),
        techniques=t(["Log triage: isolate the one visitor who probes, uploads, then fetches", "Signature check: the photo is an archive", "Static decoding: base64 then gzip, never executed", "XOR with the key the script names"],
                     ["Tri des journaux : isoler le visiteur qui sonde, envoie, puis récupère", "Signature : la photo est une archive", "Décodage statique : base64 puis gzip, jamais exécuté", "XOR avec la clé que le script nomme"]),
        alternatives=t("awk to count requests per address; xxd for signatures; CyberChef-style decoding in python3.", "awk pour compter les requêtes par adresse ; xxd pour les signatures ; décodage façon CyberChef en python3.")),
    "mix-02": dict(
        title=t("The gateway session", "La session de la passerelle"),
        brief=t("Monday morning, the gateway team found a session nobody remembers opening. You have the gateway's auth.log, a copy of /home and the company's banned-password list. The flag is MOBSEC{<the password the intruder used>}. All names and addresses are fictional.",
                "Lundi matin, l'équipe de la passerelle a trouvé une session que personne ne se souvient d'avoir ouverte. Tu as auth.log de la passerelle, une copie de /home et la liste des mots de passe interdits. Le drapeau est MOBSEC{<le mot de passe utilisé par l'intrus>}. Noms et adresses sont fictifs."),
        domains=["logs", "forensics", "passwords", "crypto"], hint0=None,
        problem=t("A guessed password led into one account, whose backup holds that password's salted hash", "Un mot de passe deviné a ouvert un compte, dont la sauvegarde contient l'empreinte salée de ce mot de passe"),
        approach=t("Find the unexpected success after many failures, identify the backup's real format, test the list against the salted hash", "Trouver la réussite inattendue après de nombreux échecs, identifier le vrai format de la sauvegarde, tester la liste contre l'empreinte salée"),
        tool="grep, file, gunzip, python3",
        why=t("The log names the account, the file reveals the hash, the list holds the candidates", "Le journal nomme le compte, le fichier livre l'empreinte, la liste contient les candidats"),
        steps=t(["Find the account opened after a run of failures from one address", "Recognise its backup.dat as compressed and read it", "Hash the list's words with the salt and compare"],
                ["Trouver le compte ouvert après une série d'échecs depuis une adresse", "Reconnaître son backup.dat comme compressé et le lire", "Hacher les mots de la liste avec le sel et comparer"]),
        concepts=t(["authentication logs", "brute force", "file signatures", "salted hashes", "dictionary attack"], ["journaux d'authentification", "force brute", "signatures de fichiers", "empreintes salées", "attaque par dictionnaire"]),
        techniques=t(["Log triage: failures then a success from the same source", "Signature check: .dat is gzip", "Dictionary attack with the known salt"],
                     ["Tri des journaux : échecs puis réussite depuis la même source", "Signature : .dat est du gzip", "Attaque par dictionnaire avec le sel connu"]),
        alternatives=t("john with a custom salted format; zcat instead of gunzip.", "john avec un format salé personnalisé ; zcat au lieu de gunzip.")),
    "soc-04": dict(
        title=t("Ticket #4471", "Ticket n° 4471"),
        brief=t("A supplier says a colleague's emails asked them to change something important, and the colleague denies sending them. You have the helpdesk ticket and three exports. Find out what happened. Flag: MOBSEC{<address that got in>_<account it got into>}.",
                "Un fournisseur dit que des mails d'un collègue lui ont demandé de changer quelque chose d'important, et le collègue nie les avoir envoyés. Tu as le ticket et trois exports. Trouve ce qui s'est passé. Drapeau : MOBSEC{<adresse entrée>_<compte atteint>}."),
        domains=["soc", "logs"], hint0=None,
        problem=t("One password tried against every account; one worked, and the intruder hid a forwarding rule to run invoice fraud", "Un mot de passe essayé sur chaque compte ; l'un a marché, et l'intrus a caché une règle de transfert pour une fraude au virement"),
        approach=t("Start from the claim, find the first sign-in that breaks the user's pattern, then what that session changed", "Partir de l'affirmation, trouver la première connexion hors des habitudes, puis ce que cette session a changé"),
        tool="grep",
        why=t("Sign-ins, mailbox changes and outgoing mail share the account and the time: together they tell one story", "Connexions, changements de boîte et mails sortants partagent le compte et l'heure : ensemble ils racontent une histoire"),
        steps=t(["Find the odd sign-in pattern across accounts", "Link the successful session to the rule it created", "Confirm with the outgoing messages"],
                ["Trouver le schéma de connexion anormal sur les comptes", "Relier la session réussie à la règle qu'elle a créée", "Confirmer avec les messages sortants"]),
        concepts=t(["password spraying", "legacy authentication without MFA", "mailbox forwarding rules", "business email compromise", "incident classification"],
                   ["pulvérisation de mots de passe", "authentification ancienne sans MFA", "règles de transfert de boîte", "compromission de messagerie", "classification d'incident"]),
        techniques=t(["Pattern analysis: one source, every user, once, seconds apart = spraying", "Pivot on the session: same address, same client, minutes later", "Classification from impact: forwarding + payment-change mails = BEC"],
                     ["Analyse de schéma : une source, chaque utilisateur, une fois, à quelques secondes = pulvérisation", "Pivot sur la session : même adresse, même client, minutes après", "Classification par l'impact : transfert + mails de changement de RIB = BEC"]),
        alternatives=t("A SIEM query counting distinct users per source; the mail platform's audit log for rule creation.", "Une requête SIEM comptant les utilisateurs distincts par source ; le journal d'audit de la messagerie pour la création de règles.")),
    "det-03": dict(
        title=t("Is anything off?", "Quelque chose cloche ?"),
        brief=t("The network team exported yesterday's web proxy log for 24 workstations. Nothing alerted. Leadership asks whether any machine deserves a closer look. Flag: MOBSEC{<host>}.",
                "L'équipe réseau a exporté le journal du proxy web d'hier pour 24 postes. Rien n'a alerté. La direction demande si une machine mérite un examen. Drapeau : MOBSEC{<machine>}."),
        domains=["detection", "logs", "networking"], hint0=None,
        problem=t("One machine contacts a rare destination at a fixed interval, day and night, with near-identical requests", "Une machine contacte une destination rare à intervalle fixe, jour et nuit, avec des requêtes presque identiques"),
        approach=t("Baseline what is common, stack the rare, then test timing and size of the rare pairs", "Établir la normale, empiler le rare, puis tester rythme et taille des paires rares"),
        tool="awk",
        why=t("Machines on a schedule are regular in a way people are not, and a destination nobody else uses stands out", "Une machine programmée est régulière comme aucun humain, et une destination que personne d'autre n'utilise ressort"),
        steps=t(["Count how many hosts use each destination", "Pick the rare destinations and their hosts", "Check the intervals and sizes of those connections"],
                ["Compter combien de machines utilisent chaque destination", "Choisir les destinations rares et leurs machines", "Vérifier les intervalles et tailles de ces connexions"]),
        concepts=t(["threat hunting", "baselining", "stacking rare values", "beaconing", "command and control"], ["chasse aux menaces", "ligne de base", "empilement des valeurs rares", "balise", "commande et contrôle"]),
        techniques=t(["Prevalence analysis (how many hosts per destination)", "Interval analysis (low variance = scheduled)"], ["Analyse de prévalence (machines par destination)", "Analyse d'intervalles (faible variance = programmé)"]),
        alternatives=t("RITA or a notebook computing interval statistics; a SIEM rare-domain report.", "RITA ou un notebook calculant les statistiques d'intervalles ; un rapport de domaines rares du SIEM.")),
    "sim-01": dict(
        title=t("Night shift", "Garde de nuit"),
        brief=t("Tuesday 07:00. One low-severity alert fired overnight; you are the analyst on shift. evidence/ holds what the security team collected and an HR note. Find out what happened, answer the checkpoints, fill incident_report.md, and write the rule the README asks for: its completion code is the flag.",
                "Mardi 07:00. Une alerte de faible gravité s'est déclenchée cette nuit ; tu es l'analyste de garde. evidence/ contient ce que l'équipe sécurité a collecté et une note RH. Trouve ce qui s'est passé, réponds aux étapes, remplis incident_report.md et écris la règle demandée par le README : son code de fin est le drapeau."),
        domains=["soc", "logs", "detection", "networking"], hint0=None,
        problem=t("A departed contractor's account, never disabled, was used at night to get in, keep a way back, and take source code out", "Le compte d'un prestataire parti, jamais désactivé, a servi la nuit à entrer, garder un accès et sortir du code source"),
        approach=t("Walk back from the alert through every source, build one timeline, then decide containment and a detection for the persistence", "Remonter depuis l'alerte à travers chaque source, bâtir une chronologie, puis décider du confinement et d'une détection de la persistance"),
        tool="grep, jq, python3",
        why=t("Each source shows one step; only the joined timeline shows intent, impact and what must be undone", "Chaque source montre une étape ; seule la chronologie jointe montre l'intention, l'impact et ce qu'il faut défaire"),
        steps=t(["From the alert, find who was on that host and how they got onto the network", "Find what they changed to come back and what they took", "Write the report and a rule for that change by non-admins"],
                ["Depuis l'alerte, trouver qui était sur la machine et comment il est entré sur le réseau", "Trouver ce qu'il a changé pour revenir et ce qu'il a pris", "Rédiger le rapport et une règle pour ce changement fait par des non-admins"]),
        concepts=t(["account lifecycle (offboarding)", "MFA push fatigue", "SSH key persistence", "data exfiltration", "incident report", "detection engineering"],
                   ["cycle de vie des comptes (départs)", "fatigue MFA", "persistance par clé SSH", "exfiltration de données", "rapport d'incident", "ingénierie de détection"]),
        techniques=t(["Backward timeline from the alert across four sources", "Scoping: what was accessed, kept and taken", "Containment before eradication: disable, remove the key, block, then rotate secrets", "A behaviour rule for persistence, evaluated on held-out data"],
                     ["Chronologie à rebours depuis l'alerte sur quatre sources", "Périmètre : ce qui a été accédé, gardé et pris", "Confiner avant d'éradiquer : désactiver, retirer la clé, bloquer, puis changer les secrets", "Une règle de comportement pour la persistance, évaluée sur des données tenues à part"]),
        alternatives=t("A SIEM timeline view; auditd or file-integrity monitoring on authorized_keys; identity governance to catch stale accounts before an incident.", "Une vue chronologique du SIEM ; auditd ou un contrôle d'intégrité sur authorized_keys ; une gouvernance des identités pour repérer les comptes périmés avant l'incident.")),
    "mixf-03": dict(
        title=t("The backup that grew", "La sauvegarde qui grossit"),
        brief=t("The storage team asks why the nightly backup keeps growing. You have the job's script, the version kept in git, and nine nightly lists of what was saved. Find out what changed and whether it matters. Flag: MOBSEC{<first day it changed, YYYY-MM-DD>_<where copies go>}.",
                "L'équipe stockage demande pourquoi la sauvegarde nocturne grossit. Tu as le script de la tâche, la version gardée dans git et neuf listes nocturnes de ce qui a été sauvé. Trouve ce qui a changé et si c'est grave. Drapeau : MOBSEC{<premier jour du changement, AAAA-MM-JJ>_<destination des copies>}."),
        domains=["linux", "programming", "forensics"], hint0=None,
        problem=t("An unreviewed change makes the job collect private keys and copy them off-site", "Un changement non relu fait collecter des clés privées par la tâche et les copie à l'extérieur"),
        approach=t("Compare day by day to find the first difference, then compare the running script with its committed version", "Comparer jour par jour pour trouver la première différence, puis comparer le script en service à sa version enregistrée"),
        tool="diff",
        why=t("A baseline turns 'it grew' into 'these files appeared on this day', and the committed version shows what nobody reviewed", "Une ligne de base transforme « ça grossit » en « ces fichiers sont apparus ce jour-là », et la version enregistrée montre ce que personne n'a relu"),
        steps=t(["Loop over the daily lists to find the first day with new entries", "Compare the script with the git version", "Read what the added lines collect and where they send it"],
                ["Boucler sur les listes quotidiennes pour trouver le premier jour avec de nouvelles entrées", "Comparer le script à la version de git", "Lire ce que collectent les lignes ajoutées et où elles l'envoient"]),
        concepts=t(["baselining", "configuration drift", "shell loops", "data exfiltration"], ["ligne de base", "dérive de configuration", "boucles shell", "exfiltration de données"]),
        techniques=t(["Iterating over evidence with a loop", "Diffing the running configuration against version control"], ["Parcourir les preuves avec une boucle", "Comparer la configuration en service au contrôle de version"]),
        alternatives=t("comm or a short Python script on the manifests; file-integrity monitoring would have flagged the script change.", "comm ou un court script Python sur les manifestes ; un contrôle d'intégrité aurait signalé la modification du script.")),
    "ad-04": dict(
        title=t("Cut one line", "Couper un seul lien"),
        brief=t("Monday, one account was taken over (fictional). You have a read-only graph of the directory and one change you can make today. Which single relationship cuts every way from that account to the most powerful group? Flag: MOBSEC{<from>_<relation>_<to>}.",
                "Lundi, un compte a été pris par un intrus (fictif). Tu as un graphe en lecture seule de l'annuaire et un seul changement possible aujourd'hui. Quel lien unique coupe tous les chemins de ce compte vers le groupe le plus puissant ? Drapeau : MOBSEC{<de>_<relation>_<vers>}."),
        domains=["active-directory", "privesc"], hint0=None,
        problem=t("Two routes from a compromised account to the most powerful group share one over-broad local admin right", "Deux routes d'un compte compromis vers le groupe le plus puissant partagent un droit d'admin local trop large"),
        approach=t("Enumerate every route through memberships, admin rights and sessions, then find the relationship they all share", "Énumérer chaque route par appartenances, droits admin et sessions, puis trouver le lien commun"),
        tool="python3",
        why=t("Cutting the shared step blocks every route at once; removing a session does not last", "Couper l'étape commune bloque toutes les routes ; retirer une session ne dure pas"),
        steps=t(["List where the account can go step by step", "Keep the routes that reach the target group", "Pick the relationship common to all of them"],
                ["Lister où le compte peut aller étape par étape", "Garder les routes qui atteignent le groupe cible", "Choisir le lien commun à toutes"]),
        concepts=t(["attack paths", "graph traversal", "admin sessions", "tiering"], ["chemins d'attaque", "parcours de graphe", "sessions d'admin", "tiering"]),
        techniques=t(["Path enumeration on a directory graph", "Choke-point analysis: the edge on every path"], ["Énumération de chemins sur un graphe d'annuaire", "Analyse de point d'étranglement : le lien de chaque chemin"]),
        alternatives=t("Attack-path tools compute the same graph at scale; tiering (no tier-0 logons on workstations) removes the sessions for good.", "Les outils de chemins d'attaque calculent le même graphe à grande échelle ; le tiering supprime les sessions durablement.")),
    "ad-05": dict(
        title=t("Tuesday at the domain controller", "Mardi au contrôleur de domaine"),
        brief=t("Tuesday 07:30 (fictional domain). Overnight, an account nobody expected logged on to the domain controller. evidence/ holds what was collected. Find out how, answer the checkpoints, write remediation_plan.md and the rule the README asks for: its completion code is the flag.",
                "Mardi 07:30 (domaine fictif). Cette nuit, un compte inattendu s'est connecté au contrôleur de domaine. evidence/ contient ce qui a été collecté. Trouve comment, réponds aux étapes, rédige remediation_plan.md et la règle demandée par le README : son code de fin est le drapeau."),
        domains=["active-directory", "logs", "networking", "detection"], hint0=None,
        problem=t("A guessed service-account password and a forgotten delegation let an account add itself to a tier-0 group", "Un mot de passe de compte de service deviné et une délégation oubliée ont permis à un compte de s'ajouter à un groupe tier 0"),
        approach=t("Walk back from the logon through events, flows, leases and rights; plan containment to validation; detect the membership change", "Remonter depuis la connexion par événements, flux, baux et droits ; planifier du confinement à la validation ; détecter le changement d'appartenance"),
        tool="jq, python3",
        why=t("Each source answers one question (who, from where, with which right); the plan and the rule close what they revealed", "Chaque source répond à une question (qui, d'où, avec quel droit) ; le plan et la règle ferment ce qu'elles ont révélé"),
        steps=t(["Find the unexpected logon and the account's first success", "Name the source machine and the right that allowed the change", "Write the plan and a rule for tier-0 membership changes by non-tier-0 accounts"],
                ["Trouver la connexion inattendue et le premier succès du compte", "Nommer la machine source et le droit qui a permis le changement", "Rédiger le plan et une règle pour les changements tier 0 par des comptes non tier 0"]),
        concepts=t(["password spraying", "delegated rights", "group membership events", "remediation planning", "detection engineering"],
                   ["pulvérisation de mots de passe", "droits délégués", "événements d'appartenance", "plan de remédiation", "ingénierie de détection"]),
        techniques=t(["Backward timeline across four sources", "Rights review to explain the change", "A behaviour rule evaluated on held-out events"],
                     ["Chronologie à rebours sur quatre sources", "Revue des droits pour expliquer le changement", "Une règle de comportement évaluée sur des événements tenus à part"]),
        alternatives=t("A SIEM correlation of spraying followed by a group change; directory change auditing; managed service accounts.", "Une corrélation SIEM pulvérisation puis changement de groupe ; l'audit des changements de l'annuaire ; des comptes de service gérés.")),
    "th-04": dict(
        title=t("Hunt week", "Semaine de chasse"),
        brief=t("A partner shared an intelligence note (intel.txt). Decide what to look for, search the collected data, answer the checkpoints, write hunt_report.md and the rule the README asks for: its completion code is the flag.",
                "Un partenaire a partagé une note de renseignement (intel.txt). Décide quoi chercher, fouille les données collectées, réponds aux étapes, rédige hunt_report.md et la règle demandée par le README : son code de fin est le drapeau."),
        domains=["threat-hunting", "detection", "networking", "logs"], hint0=None,
        problem=t("One workstation keeps a scheduled program running that sends data out inside long encoded name lookups", "Un poste fait tourner un programme planifié qui envoie des données dans de longues résolutions de noms encodées"),
        approach=t("Turn each behaviour in the note into a testable hypothesis, test it on each source, rule out the benign look-alikes", "Transformer chaque comportement de la note en hypothèse testable, la tester sur chaque source, écarter les sosies bénins"),
        tool="python3",
        why=t("Intelligence says what to look for; only the data says where, and the benign cases decide how precise the rule must be", "Le renseignement dit quoi chercher ; seules les données disent où, et les cas bénins décident de la précision de la règle"),
        steps=t(["Write hypotheses from the note", "Find the machine and destination in one source, the persistence in the other", "Report, then write a rule that ignores the legitimate look-alikes"],
                ["Écrire des hypothèses depuis la note", "Trouver la machine et la destination dans une source, la persistance dans l'autre", "Rendre compte, puis écrire une règle qui ignore les sosies légitimes"]),
        concepts=t(["intelligence-driven hunting", "DNS tunnelling", "scheduled persistence", "hunt reporting"], ["chasse guidée par le renseignement", "tunnel DNS", "persistance planifiée", "rapport de chasse"]),
        techniques=t(["Hypothesis per behaviour", "Label length and query type as features", "Handing a hunt over as a detection"], ["Une hypothèse par comportement", "Longueur d'étiquette et type de requête comme caractéristiques", "Transformer une chasse en détection"]),
        alternatives=t("Entropy or length statistics per domain in a notebook; passive DNS; EDR queries for crontab changes.", "Statistiques d'entropie ou de longueur par domaine ; DNS passif ; requêtes EDR sur les modifications de crontab.")),
    "cl-04": dict(
        title=t("One name before the audit", "Un nom avant l'audit"),
        brief=t("Before an audit, the security lead wants one name: which single identity, if its credentials leaked, would most easily reach the customer data, and why? You have a read-only export of identities and permissions. Flag: MOBSEC{<user>}.",
                "Avant un audit, le responsable sécurité veut un nom : quelle identité, si ses identifiants fuyaient, atteindrait le plus facilement les données clients, et pourquoi ? Tu as un export en lecture seule des identités et des droits. Drapeau : MOBSEC{<utilisateur>}."),
        domains=["cloud", "privesc"], hint0=None,
        problem=t("A forgotten identity with an old unprotected key can reach sensitive data indirectly, by passing a powerful role", "Une identité oubliée avec une vieille clé non protégée atteint des données sensibles indirectement, en passant un rôle puissant"),
        approach=t("Score each identity on how easily its credentials can be abused and on what it reaches directly and indirectly", "Noter chaque identité sur la facilité d'abus de ses identifiants et sur ce qu'elle atteint directement et indirectement"),
        tool="jq",
        why=t("Risk is credential weakness times reachable data, and indirect permissions count as much as direct ones", "Le risque, c'est la faiblesse des identifiants fois les données atteignables, et les droits indirects comptent autant que les directs"),
        steps=t(["List credentials, their age and second factor", "Expand each identity's permissions, including roles it can hand to compute", "Pick the weakest credential that reaches the most sensitive data"],
                ["Lister les identifiants, leur âge et le second facteur", "Déplier les droits de chaque identité, y compris les rôles qu'elle peut confier au calcul", "Choisir l'identifiant le plus faible qui atteint les données les plus sensibles"]),
        concepts=t(["access keys and MFA", "indirect privilege (role passing)", "risk prioritisation"], ["clés d'accès et MFA", "privilège indirect (passage de rôle)", "priorisation des risques"]),
        techniques=t(["Identity inventory review", "Privilege-chain reasoning"], ["Revue de l'inventaire des identités", "Raisonnement sur les chaînes de privilèges"]),
        alternatives=t("A cloud posture tool's identity graph; the platform's access analyser.", "Le graphe d'identités d'un outil de posture cloud ; l'analyseur d'accès de la plateforme.")),
    "cl-05": dict(
        title=t("The invoice link that worked for everyone", "Le lien de facture ouvert à tous"),
        brief=t("A customer reported that an invoice link worked without signing in (simulated account). Find out how and who read what, correct the configuration so the owner keeps working, and add monitoring. Follow the README; the rule's completion code is the flag.",
                "Un client a signalé qu'un lien de facture marchait sans connexion (compte simulé). Trouve comment et qui a lu quoi, corrige la configuration sans gêner le propriétaire, et ajoute une surveillance. Suis le README ; le code de fin de la règle est le drapeau."),
        domains=["cloud", "cloud-defense", "logs", "detection"], hint0=None,
        problem=t("A policy change opened confidential data to everyone and an outside address downloaded it", "Un changement de politique a ouvert des données confidentielles à tous et une adresse externe les a téléchargées"),
        approach=t("Read the configuration and the audit trail together, fix with a verified change, then detect the change class", "Lire ensemble la configuration et la piste d'audit, corriger par un changement vérifié, puis détecter la classe de changement"),
        tool="jq, python3",
        why=t("The configuration shows the hole, the audit trail shows who and what, the verification proves the fix, the rule prevents a repeat going unseen", "La configuration montre le trou, l'audit qui et quoi, la vérification prouve la correction, la règle empêche une répétition invisible"),
        steps=t(["Find the change and the outside reads in the audit trail", "Edit the policy and verify it with the checker", "Write a rule for any change granting access to everyone"],
                ["Trouver le changement et les lectures externes dans l'audit", "Modifier la politique et la vérifier avec le vérificateur", "Écrire une règle pour tout changement donnant accès à tous"]),
        concepts=t(["public exposure", "audit trails", "verified remediation", "detection", "purple teaming"], ["exposition publique", "pistes d'audit", "remédiation vérifiée", "détection", "purple teaming"]),
        techniques=t(["Configuration plus audit correlation", "Policy evaluation as a test", "A behaviour rule on held-out events"], ["Corrélation configuration et audit", "Évaluer la politique comme un test", "Une règle de comportement sur des événements tenus à part"]),
        alternatives=t("Account-level public-access blocking; a policy simulator in the deployment pipeline.", "Le blocage d'accès public au niveau du compte ; un simulateur de politiques dans le pipeline de déploiement.")),
    "cd-03": dict(
        title=t("Did anything leave?", "Quelque chose est-il sorti ?"),
        brief=t("One day of simulated platform events for an account. Nothing alerted. Leadership asks whether anything left the account. Flag: MOBSEC{<address that took data>}.",
                "Une journée d'événements simulés d'un compte. Rien n'a alerté. La direction demande si quelque chose est sorti du compte. Drapeau : MOBSEC{<adresse qui a pris des données>}."),
        domains=["cloud-defense", "logs", "detection"], hint0=None,
        problem=t("A rarely used third-party role changed a policy, and anonymous reads of the same data followed", "Un rôle de prestataire rarement utilisé a changé une politique, puis des lectures anonymes des mêmes données ont suivi"),
        approach=t("Separate configuration changes from data access, then link them by resource and time", "Séparer changements de configuration et accès aux données, puis les relier par ressource et par temps"),
        tool="jq",
        why=t("No single event is alarming; the sequence on one resource is", "Aucun événement n'alarme seul ; la séquence sur une ressource, oui"),
        steps=t(["List who changes configuration and from where", "Find reads of the changed resource afterwards", "Name the reader with no identity"],
                ["Lister qui change la configuration et d'où", "Trouver les lectures de la ressource modifiée ensuite", "Nommer le lecteur sans identité"]),
        concepts=t(["event correlation", "third-party access", "policy changes", "data loss"], ["corrélation d'événements", "accès des prestataires", "changements de politique", "fuite de données"]),
        techniques=t(["Sequence analysis per resource"], ["Analyse de séquence par ressource"]),
        alternatives=t("A SIEM correlation rule: policy change followed by anonymous reads within an hour.", "Une règle de corrélation SIEM : changement de politique suivi de lectures anonymes dans l'heure.")),
    "mb-04": dict(
        title=t('NotesPlus: assess, then retest', 'NotesPlus : évaluer, puis revérifier'),
        brief=t('A vendor asked for an authorised review of their notes app, versions 1.3 and 1.4: decoded files and test-device records only. Report what you find, then check what 1.4 fixed. Follow the README; the flag names what 1.4 still exposes.', "Un éditeur a demandé une revue autorisée de son app de notes, versions 1.3 et 1.4 : fichiers décodés et traces d'un appareil de test seulement. Rends compte de tes constats, puis vérifie ce que la 1.4 corrige. Suis le README ; le drapeau nomme ce que la 1.4 expose encore."),
        domains=['mobile', 'networking', 'web'], hint0=None,
        problem=t('Another app can read the notes, uploads travel unprotected, and a shared secret ships inside the app; the new version fixes two of the three', "Une autre app peut lire les notes, les envois circulent sans protection et un secret partagé est livré dans l'app ; la nouvelle version en corrige deux sur trois"),
        approach=t('Review components, transport settings and shipped files, confirm with device evidence, then diff the new version finding by finding', "Revoir composants, réglages de transport et fichiers livrés, confirmer avec les traces de l'appareil, puis comparer la nouvelle version constat par constat"),
        tool='grep, jq',
        why=t('A finding is closed only when the new version is checked against the same evidence', "Un constat n'est clos que quand la nouvelle version est vérifiée sur les mêmes preuves"),
        steps=t(['Find the three weaknesses in 1.3 and confirm one with device evidence', 'Rate and report each with a fix', 'Retest each in 1.4 and name what remains'], ['Trouver les trois faiblesses de 1.3 et en confirmer une par les traces', 'Noter et rapporter chacune avec une correction', 'Revérifier chacune en 1.4 et nommer ce qui reste']),
        concepts=t(['exported content providers', 'cleartext exceptions', 'embedded secrets', 'severity reasoning', 'retesting'], ['fournisseurs de contenu exportés', 'exceptions en clair', 'secrets embarqués', 'raisonnement de gravité', 'revérification']),
        techniques=t(['Static review of decoded files', 'Confirmation from device logs', 'Version-to-version retest'], ['Revue statique des fichiers décodés', "Confirmation par les journaux de l'appareil", 'Revérification de version à version']),
        alternatives=t("MobSF-style automated scans, then manual confirmation; dynamic checks on an emulator with the vendor's test build.", 'Des analyses automatiques façon MobSF, puis confirmation manuelle ; des contrôles dynamiques sur émulateur avec la version de test.')),
    "nw-01": dict(
        title=t('The connection that should not exist', 'La connexion qui ne devrait pas exister'),
        brief=t("A synthetic rule set, the intended zone policy and one day of accepted connections. One connection should never happen. Which rule lets it through? Flag: MOBSEC{<the rule's comment>}.", 'Un jeu de règles synthétique, la politique de zones voulue et une journée de connexions acceptées. Une connexion ne devrait jamais avoir lieu. Quelle règle la laisse passer ? Drapeau : MOBSEC{<le commentaire de la règle>}.'),
        domains=['networking', 'network'], hint0=None,
        problem=t('A broad temporary rule lets a public-facing zone reach the database zone, against the policy', "Une règle temporaire trop large permet à une zone exposée d'atteindre la zone base de données, contre la politique"),
        approach=t('Turn the policy into allowed zone pairs, classify observed connections, then find the first rule matching the forbidden one', "Transformer la politique en paires de zones permises, classer les connexions observées, puis trouver la première règle qui correspond à l'interdite"),
        tool='awk',
        why=t('The policy says what should happen, the records what did, the rule order why', "La politique dit ce qui devrait arriver, les enregistrements ce qui est arrivé, l'ordre des règles pourquoi"),
        steps=t(['List the allowed crossings from the policy', 'Find an observed crossing not on the list', 'Find the first rule that matches it'], ['Lister les passages permis par la politique', 'Trouver un passage observé absent de la liste', 'Trouver la première règle qui le laisse passer']),
        concepts=t(['segmentation', 'rule order', 'flow records', 'temporary rules'], ['segmentation', 'ordre des règles', 'enregistrements de flux', 'règles temporaires']),
        techniques=t(['Policy-to-rule comparison', 'Flow classification by zone'], ['Comparaison politique-règles', 'Classement des flux par zone']),
        alternatives=t('A firewall analyser or policy compiler; alerts on flows between zones that the policy forbids.', 'Un analyseur de pare-feu ou un compilateur de politique ; des alertes sur les flux interdits entre zones.')),
    "nw-02": dict(
        title=t('Branch office review', "Revue de l'agence"),
        brief=t('An authorised review of a fictional branch office from collected evidence; nothing is touched live. Respect the scope, report what you find, correct the access rules and verify them. Follow the README.', "Une revue autorisée d'une agence fictive à partir de preuves collectées ; rien n'est touché en direct. Respecte le périmètre, rends compte, corrige les règles d'accès et vérifie-les. Suis le README."),
        domains=['networking', 'network'], hint0=None,
        problem=t('An administrative interface logs in without encryption and a forgotten rule lets the visitor network reach internal hosts', "Une interface d'administration se connecte sans chiffrement et une règle oubliée laisse le réseau visiteur atteindre l'interne"),
        approach=t('Read the scope first, turn evidence into findings, then change the rules and verify needed and forbidden flows', "Lire d'abord le périmètre, transformer les preuves en constats, puis changer les règles et vérifier flux nécessaires et interdits"),
        tool='python3',
        why=t('A fix is proven by testing both what must work and what must be blocked', 'Une correction se prouve en testant ce qui doit marcher et ce qui doit être bloqué'),
        steps=t(['Identify what is out of scope', 'Report the clear-text login and the visitor reach', 'Rewrite the rules so needed flows pass and the visitor network reaches nothing internal'], ['Identifier ce qui est hors périmètre', "Rapporter la connexion en clair et l'accès visiteur", "Réécrire les règles pour que les flux nécessaires passent et que le réseau visiteur n'atteigne rien d'interne"]),
        concepts=t(['scope and rules of engagement', 'clear-text management', 'visitor network isolation', 'verification'], ["périmètre et règles d'engagement", 'administration en clair', 'isolation du réseau visiteur', 'vérification']),
        techniques=t(['Evidence-based findings', 'First-match rule design with explicit deny', 'Retest against needed and forbidden flows'], ['Constats fondés sur les preuves', 'Règles à première correspondance avec refus explicite', 'Revérification des flux nécessaires et interdits']),
        alternatives=t('A live assessment in an authorised lab network with a scanner and a capture; configuration audits of the real firewall.', "Une évaluation en direct dans un réseau de labo autorisé ; l'audit de la configuration du vrai pare-feu.")),
    "sy-01": dict(
        title=t('The nightly job', 'La tâche de nuit'),
        brief=t("A configuration export of a fictional server. Assume the website's service account is compromised. Which single file's permissions let it become the administrator account? Flag: MOBSEC{<full path>}.", "Un export de configuration d'un serveur fictif. Suppose le compte de service du site compromis. Quel fichier unique, par ses permissions, lui permet de devenir le compte administrateur ? Drapeau : MOBSEC{<chemin complet>}."),
        domains=['system', 'privesc', 'linux'], hint0=None,
        problem=t('A group-writable script runs every night as the administrator, and the service account is in that group', 'Un script modifiable par un groupe tourne chaque nuit en administrateur, et le compte de service est dans ce groupe'),
        approach=t('List what runs as the administrator, then who can change each item, through ownership or group', 'Lister ce qui tourne en administrateur, puis qui peut modifier chaque élément, par propriété ou par groupe'),
        tool='grep',
        why=t('Whoever can write what the administrator runs controls the administrator', "Qui peut écrire ce que l'administrateur exécute contrôle l'administrateur"),
        steps=t(["List the administrator's scheduled jobs", "Check who can write each job's file", "Match those writers with the service account's groups"], ["Lister les tâches planifiées de l'administrateur", 'Vérifier qui peut écrire chaque fichier', 'Croiser avec les groupes du compte de service']),
        concepts=t(['privilege boundaries', 'group permissions', 'scheduled jobs'], ['frontières de privilège', 'permissions de groupe', 'tâches planifiées']),
        techniques=t(["Boundary review: every path into the administrator's execution"], ["Revue des frontières : chaque chemin vers ce qu'exécute l'administrateur"]),
        alternatives=t('Automated audit tools (lynis, linpeas in an authorised lab) find candidates; the reasoning confirms them.', "Des outils d'audit (lynis, linpeas en labo autorisé) trouvent des candidats ; le raisonnement les confirme.")),
    "sy-02": dict(
        title=t('Server baseline review', 'Revue de référentiel serveur'),
        brief=t("A fictional server's settings (local copies; the real machine is untouched) and some evidence. Compare them with the organisation's baseline, plan and apply the fixes to the copies, and verify. Follow the README.", "Les réglages d'un serveur fictif (copies locales ; le système réel n'est pas touché) et quelques preuves. Compare-les au référentiel, planifie et applique les corrections aux copies, et vérifie. Suis le README."),
        domains=['system', 'privesc', 'logs'], hint0=None,
        problem=t('Several baseline controls fail, and one of the failures was already used to get in', "Plusieurs contrôles du référentiel échouent, et l'un d'eux a déjà servi à entrer"),
        approach=t('Assess control by control with configuration and evidence, plan, apply to copies, verify with the checker', 'Évaluer contrôle par contrôle avec configuration et preuves, planifier, appliquer aux copies, vérifier avec le vérificateur'),
        tool='python3',
        why=t('A baseline turns opinions into checkable controls, and the evidence decides what is already an incident', 'Un référentiel transforme les avis en contrôles vérifiables, et les preuves disent ce qui est déjà un incident'),
        steps=t(['Check each control against the copies', 'Spot the control whose weakness was already used', 'Fix the copies without breaking access for the admin group, then verify'], ['Vérifier chaque contrôle sur les copies', 'Repérer le contrôle dont la faiblesse a déjà servi', "Corriger les copies sans couper l'accès du groupe admin, puis vérifier"]),
        concepts=t(['security baselines', 'remote login hardening', 'delegated administration', 'service exposure', 'verification'], ['référentiels de sécurité', 'durcissement de la connexion à distance', 'administration déléguée', 'exposition des services', 'vérification']),
        techniques=t(['Control-by-control assessment', 'Configuration fix and automated check'], ['Évaluation contrôle par contrôle', 'Correction de configuration et contrôle automatisé']),
        alternatives=t('CIS benchmarks with an automated scanner; configuration management to keep the baseline enforced.', 'Les benchmarks CIS avec un scanner ; la gestion de configuration pour maintenir le référentiel.')),
    "k8-04": dict(
        title=t('One permission too many', 'Une permission de trop'),
        brief=t("An export of a fictional cluster's workloads and permissions; no live cluster. The internet-facing web workload is assumed compromised. Which identity's permission must go first to protect the payment keys? Flag: MOBSEC{<namespace>/<name>}.", "Un export des charges et permissions d'un cluster fictif ; pas de cluster réel. La charge web exposée à internet est supposée compromise. Quelle identité doit perdre sa permission en premier pour protéger les clés de paiement ? Drapeau : MOBSEC{<namespace>/<nom>}."),
        domains=['kubernetes', 'containers'], hint0=None,
        problem=t("An exposed workload's identity may create workloads where the payment keys live, and new workloads can mount them", "L'identité d'une charge exposée peut créer des charges là où vivent les clés de paiement, et une nouvelle charge peut les monter"),
        approach=t("Start from the exposed workload, follow its identity's permissions, and check what those permissions reach indirectly", "Partir de la charge exposée, suivre les permissions de son identité, et vérifier ce qu'elles atteignent indirectement"),
        tool='jq',
        why=t('Permission to create workloads includes everything those workloads may use', 'Le droit de créer des charges inclut tout ce que ces charges peuvent utiliser'),
        steps=t(['Find the identity of the exposed workload', 'List what it may do, and where', 'Explain how that reaches the keys'], ["Trouver l'identité de la charge exposée", "Lister ce qu'elle peut faire, et où", 'Expliquer comment cela atteint les clés']),
        concepts=t(['identity permissions', 'indirect access through new workloads', 'network policies', 'attack surface'], ["permissions d'identité", 'accès indirect par de nouvelles charges', 'politiques réseau', "surface d'attaque"]),
        techniques=t(['Path reasoning from an exposed workload'], ['Raisonnement par chemins depuis une charge exposée']),
        alternatives=t('Cluster permission analysers; admission policies restricting which identities and secrets new workloads may use.', "Les analyseurs de permissions de cluster ; des règles d'admission sur les identités et secrets des nouvelles charges.")),
    "k8-05": dict(
        title=t('Cluster configuration review', 'Revue de configuration du cluster'),
        brief=t('A review of a fictional cluster from exported settings; no live cluster. Prioritise what you find, correct the copies in fixed/, and verify them. Follow the README.', "Une revue d'un cluster fictif à partir de réglages exportés ; pas de cluster réel. Priorise tes constats, corrige les copies dans fixed/, et vérifie-les. Suis le README."),
        domains=['kubernetes', 'containers', 'privesc'], hint0=None,
        problem=t("One workload runs with the host's powers and an all-powerful identity, and one area has no default traffic restriction", "Une charge tourne avec les pouvoirs de l'hôte et une identité toute-puissante, et une zone n'a pas de restriction de trafic par défaut"),
        approach=t('Review how workloads run, what identities may do and what may talk to what; fix the copies; verify against policy', 'Revoir comment tournent les charges, ce que peuvent les identités et qui parle à qui ; corriger les copies ; vérifier face à la politique'),
        tool='jq, python3',
        why=t('Risks compound: one weak workload with a strong identity is worse than both apart', "Les risques s'additionnent : une charge faible avec une identité forte est pire que les deux séparées"),
        steps=t(['Rank workloads by how they run', 'Check the identities bound to powerful roles', "Fix and verify without breaking the storefront's traffic"], ['Classer les charges par leur façon de tourner', 'Vérifier les identités liées à des rôles puissants', 'Corriger et vérifier sans casser le trafic de la vitrine']),
        concepts=t(['workload security settings', 'identity permissions', 'default-deny traffic policies', 'verification', 'scope limits'], ['réglages de sécurité des charges', "permissions d'identité", 'politiques de trafic par défaut', 'vérification', 'limites du périmètre']),
        techniques=t(['Three-pass configuration review', 'Policy check of the corrected configuration'], ['Revue de configuration en trois passes', 'Contrôle de politique de la configuration corrigée']),
        alternatives=t('kube-bench and policy engines (OPA Gatekeeper, Kyverno) on a live authorised cluster.', 'kube-bench et des moteurs de politique (OPA Gatekeeper, Kyverno) sur un cluster réel autorisé.')),
    "ma-03": dict(
        title=t('Layers', 'Couches'),
        brief=t('A script was found on a workstation, with a timeline of what happened when it ran. Work out where its final part points, without running anything. Flag: MOBSEC{<host>}.', "Un script a été trouvé sur un poste, avec une chronologie de ce qui s'est passé à son lancement. Trouve vers où pointe sa dernière partie, sans rien exécuter. Drapeau : MOBSEC{<hôte>}."),
        domains=['malware', 'programming'], hint0=None,
        problem=t('The real content is hidden under several layers of reversible transformations', 'Le vrai contenu est caché sous plusieurs couches de transformations réversibles'),
        approach=t('Peel each layer statically into a file, check every result, then confirm with the timeline', 'Retirer chaque couche statiquement dans un fichier, vérifier chaque résultat, puis confirmer avec la chronologie'),
        tool='python3',
        why=t('Each layer only hides the next; none needs to run to be understood', "Chaque couche ne fait que cacher la suivante ; aucune n'a besoin de tourner pour être comprise"),
        steps=t(['Identify the outer layer and decode it', 'Repeat for each layer in the order the comments suggest', 'Read the final stage and match it with the timeline'], ['Identifier la couche externe et la décoder', "Recommencer pour chaque couche dans l'ordre suggéré", "Lire l'étape finale et la relier à la chronologie"]),
        concepts=t(['layered obfuscation', 'static deobfuscation', 'behaviour correlation'], ['obfuscation en couches', 'désobfuscation statique', 'corrélation de comportement']),
        techniques=t(['Decode-to-file, never decode-to-shell'], ['Décoder vers un fichier, jamais vers un shell']),
        alternatives=t('CyberChef recipes; an emulator sandbox for stages that compute their own keys.', 'Des recettes CyberChef ; un bac à sable émulé pour les étapes qui calculent leurs clés.')),
    "re-04": dict(
        title=t('Two builds', 'Deux builds'),
        brief=t("Two builds of the same harmless program and a listing of one function from each. The vendor's notes only say 'robustness improvements'. What is the largest length the new one accepts? Flag: MOBSEC{<decimal>}.", "Deux builds du même programme inoffensif et le listing d'une fonction de chacun. Les notes de l'éditeur disent seulement « améliorations de robustesse ». Quelle est la plus grande longueur acceptée par le nouveau ? Drapeau : MOBSEC{<décimal>}."),
        domains=['reverse-engineering', 'reversing', 'programming'], hint0=None,
        problem=t('The new build adds an undocumented bound before a copy', 'Le nouveau build ajoute une borne non documentée avant une copie'),
        approach=t('Compare the two listings instruction by instruction, ignoring addresses', 'Comparer les deux listings instruction par instruction, en ignorant les adresses'),
        tool='diff',
        why=t('A new comparison and conditional jump before a copy is a new check', 'Une nouvelle comparaison et un saut conditionnel avant une copie sont un nouveau contrôle'),
        steps=t(['Line up the two functions', 'Find the instructions only the new one has', "Read the constant and the jump's meaning"], ['Aligner les deux fonctions', 'Trouver les instructions propres au nouveau', 'Lire la constante et le sens du saut']),
        concepts=t(['binary comparison', 'bounds checks', 'compiler output'], ['comparaison de binaires', 'contrôles de bornes', 'sortie du compilateur']),
        techniques=t(['Diffing two builds'], ['Comparaison de deux builds']),
        alternatives=t('BinDiff or Diaphora on full binaries.', 'BinDiff ou Diaphora sur les binaires complets.')),
    "re-05": dict(
        title=t('Does it do what it says?', "Fait-il ce qu'il annonce ?"),
        brief=t("Procurement asks whether a vendor's agent (a harmless fictional program) does only what its datasheet says. Analyse it and report. Follow the README; the flag names what it collects without saying so.", "Les achats demandent si l'agent d'un éditeur (un programme fictif inoffensif) fait seulement ce que dit sa fiche. Analyse-le et rends compte. Suis le README ; le drapeau nomme ce qu'il collecte sans le dire."),
        domains=['reverse-engineering', 'reversing', 'programming'], hint0=None,
        problem=t('The program collects more than its documentation declares', 'Le programme collecte plus que ce que déclare sa documentation'),
        approach=t('Map the functions from main, reconstruct what is assembled and where it goes, compare with the documentation', 'Cartographier les fonctions depuis main, reconstruire ce qui est assemblé et où ça va, comparer à la documentation'),
        tool='objdump',
        why=t('Behaviour comes from code, not from the datasheet', 'Le comportement vient du code, pas de la fiche'),
        steps=t(["Follow main's calls", 'Reconstruct what the message contains', 'Compare with the datasheet and report the difference'], ['Suivre les appels de main', 'Reconstruire ce que contient le message', "Comparer à la fiche et rapporter l'écart"]),
        concepts=t(['function identification', 'behaviour reconstruction', 'evidence-based reporting'], ['identification de fonctions', 'reconstruction du comportement', 'rapport fondé sur les preuves']),
        techniques=t(['Top-down call-graph reading'], ["Lecture du graphe d'appels de haut en bas"]),
        alternatives=t('Ghidra or radare2 with decompilation; observing the program in an isolated lab.', 'Ghidra ou radare2 avec décompilation ; observer le programme dans un labo isolé.')),
    "fd-04": dict(
        title=t('Older than it looks?', "Plus vieux qu'il n'y paraît ?"),
        brief=t('An administrator says a program on a server has been there for years. You have records from the server. When did it really appear? Flag: MOBSEC{<HH:MM:SS>} (UTC, Dec 16).', "Un administrateur affirme qu'un programme est sur un serveur depuis des années. Tu as des enregistrements du serveur. Quand est-il vraiment apparu ? Drapeau : MOBSEC{<HH:MM:SS>} (UTC, 16 déc.)."),
        domains=['forensics'], hint0=None,
        problem=t('One timestamp was set on purpose to look old; independent records contradict it', 'Un horodatage a été réglé exprès pour paraître ancien ; des enregistrements indépendants le contredisent'),
        approach=t('Compare all timestamps of the file, then check them against independent records', 'Comparer tous les horodatages du fichier, puis les confronter à des enregistrements indépendants'),
        tool='grep',
        why=t('Some times are writable by programs, others are kept by the system itself', "Certaines heures sont modifiables par les programmes, d'autres tenues par le système"),
        steps=t(['List every time recorded for the program', 'Find the one that disagrees with the others', 'Confirm with an independent record'], ['Lister chaque heure enregistrée pour le programme', 'Trouver celle qui contredit les autres', 'Confirmer par un enregistrement indépendant']),
        concepts=t(['timestamp manipulation', 'evidence validation', 'corroboration'], ["manipulation d'horodatage", 'validation des preuves', 'corroboration']),
        techniques=t(['Cross-checking metadata against a journal'], ['Recoupement des métadonnées avec un journal']),
        alternatives=t("The filesystem's own journal and change records in a full image, examined with a forensic suite.", "Le journal du système de fichiers et ses enregistrements dans une image complète, examinés avec une suite d'analyse.")),
    "fd-05": dict(
        title=t('The finance folder', 'Le dossier finance'),
        brief=t('A collected evidence package from a server where finance data may have left. Reconstruct what happened, cite the evidence and say how sure you are. Follow the README.', "Un lot de preuves collectées sur un serveur d'où des données financières sont peut-être sorties. Reconstitue ce qui s'est passé, cite les preuves et dis ton degré de certitude. Suis le README."),
        domains=['forensics', 'logs', 'networking'], hint0=None,
        problem=t('A program started after a login packed a folder and sent it out', "Un programme lancé après une connexion a emballé un dossier et l'a envoyé dehors"),
        approach=t('Chain the sources from login to the last network event, one link per source, and reference each item', 'Chaîner les sources de la connexion au dernier événement réseau, un maillon par source, et référencer chaque élément'),
        tool='grep',
        why=t('Each source covers a different link; only together do they prove the chain', 'Chaque source couvre un maillon différent ; ensemble seulement elles prouvent la chaîne'),
        steps=t(['Find who logged in and what they started', "Follow the process's children to the packing and the sending", 'Identify the evidence item that left, by its recorded reference'], ["Trouver qui s'est connecté et ce qu'il a lancé", "Suivre les enfants du processus jusqu'à l'emballage et l'envoi", "Identifier l'élément parti, par sa référence enregistrée"]),
        concepts=t(['memory and disk correlation', 'staging', 'data leaving', 'evidence references', 'confidence'], ['corrélation mémoire et disque', 'préparation', 'sortie de données', 'références de preuves', 'confiance']),
        techniques=t(['Chain of evidence across sources'], ['Chaîne de preuves entre sources']),
        alternatives=t('Volatility on a memory image and a disk image in a forensic suite, in an isolated lab.', "Volatility sur une image mémoire et une image disque dans une suite d'analyse, en labo isolé.")),
    "mx-ir1": dict(
        title=t("Thursday's alert", "L'alerte de jeudi"),
        brief=t('Thursday 10:15. One medium alert, an open helpdesk ticket and what the team collected. Work out what happened, what is proven and what is not, and choose a sound response. Follow the README.', "Jeudi 10:15. Une alerte moyenne, un ticket ouvert et ce que l'équipe a collecté. Trouve ce qui s'est passé, ce qui est prouvé et ce qui ne l'est pas, et choisis une réponse juste. Suis le README."),
        domains=['incident-response', 'soc', 'malware', 'reversing', 'forensics', 'logs'], hint0=None,
        problem=t("A downloaded program reached an outside server, copied a share using the user's account and sent it out", "Un programme téléchargé a contacté un serveur externe, copié un partage avec le compte de l'utilisateur et l'a envoyé dehors"),
        approach=t('Start from the alert, decode what the program carries, follow host, account and network evidence, then order the response', "Partir de l'alerte, décoder ce que porte le programme, suivre machine, compte et réseau, puis ordonner la réponse"),
        tool='strings, python3',
        why=t('Each source answers one question, and the response must not destroy evidence others still need', 'Chaque source répond à une question, et la réponse ne doit pas détruire des preuves encore utiles'),
        steps=t(['Rebuild the timeline from the alert', "Decode the program's configuration to learn where it reports and what it targets", 'Confirm with the other sources, then choose and order the response'], ["Reconstruire la chronologie depuis l'alerte", "Décoder la configuration du programme pour savoir où il rend compte et ce qu'il vise", 'Confirmer avec les autres sources, puis choisir et ordonner la réponse']),
        concepts=t(['triage', 'static analysis', 'configuration decoding', 'memory and disk correlation', 'scoping', 'response ordering'], ['tri', 'analyse statique', 'décodage de configuration', 'corrélation mémoire et disque', 'périmètre', 'ordre de la réponse']),
        techniques=t(['Evidence chaining across six sources', 'Evidence-preserving response order'], ['Chaînage de preuves sur six sources', 'Ordre de réponse qui préserve les preuves']),
        alternatives=t('A SOAR playbook with the same ordering rules; EDR live response for memory capture.', "Un playbook SOAR avec les mêmes règles d'ordre ; la réponse en direct d'un EDR pour capturer la mémoire.")),
    "cr-04": dict(
        title=t('Busy day', 'Journée chargée'),
        brief=t('Four services, one day of figures, process listings, network flows and tickets. Several were busy. Which one is doing something it should not, and on which remote port? Flag: MOBSEC{<service>_<port>}.', "Quatre services, une journée de mesures, de listes de processus, de flux réseau et de tickets. Plusieurs ont été chargés. Lequel fait ce qu'il ne devrait pas, et sur quel port distant ? Drapeau : MOBSEC{<service>_<port>}."),
        domains=['container-runtime', 'containers', 'detection'], hint0=None,
        problem=t('One service uses its compute for an unauthorised program disguised with a system-like name', "Un service utilise son calcul pour un programme non autorisé déguisé sous un nom d'allure système"),
        approach=t('Explain each busy period with a ticket, then confirm the unexplained one with its processes and connections', "Expliquer chaque période chargée par un ticket, puis confirmer l'inexpliquée par ses processus et connexions"),
        tool='awk',
        why=t('Resource use alone is ambiguous; process lineage and egress make it conclusive', "L'usage des ressources seul est ambigu ; la lignée des processus et les sorties réseau le rendent concluant"),
        steps=t(['Find the busy periods and match them with tickets', 'Read the processes of the one left over', 'Confirm with its connections against what it may reach'], ['Trouver les périodes chargées et les relier aux tickets', 'Lire les processus de celle qui reste', "Confirmer par ses connexions face à ce qu'elle peut joindre"]),
        concepts=t(['resource abuse', 'CPU throttling', 'process masquerading', 'egress baseline'], ['abus de ressources', 'étranglement CPU', 'processus déguisé', 'sorties autorisées']),
        techniques=t(['Explain-then-confirm triage of anomalies'], ['Tri des anomalies : expliquer puis confirmer']),
        alternatives=t('Runtime sensors (Falco, Tetragon) alerting on processes started from /tmp and on new egress; cgroup metrics in the monitoring stack.', "Des capteurs d'exécution (Falco, Tetragon) qui alertent sur les processus lancés depuis /tmp et les nouvelles sorties ; les métriques cgroup dans la supervision.")),
    "cr-05": dict(
        title=t("After three o'clock", 'Après quinze heures'),
        brief=t("Tuesday 15:20. The shop's services behaved strangely after 15:00. Find out what happened, report it, and write rules that would have caught it, including on activity you have not seen. Follow the README.", "Mardi 15:20. Les services de la boutique se sont comportés bizarrement après 15:00. Trouve ce qui s'est passé, rends compte, et écris des règles qui l'auraient repéré, y compris sur une activité que tu n'as pas vue. Suis le README."),
        domains=['container-runtime', 'containers', 'detection', 'logs'], hint0=None,
        problem=t("A web request led to a shell in a service, which used the service's own identity to read stored keys and send data out", "Une requête web a mené à un shell dans un service, qui a utilisé l'identité du service pour lire des clés stockées et envoyer des données"),
        approach=t('Rebuild the chain across the sources, then write an allowlist from the documented behaviour and validate it on held-out events', "Reconstruire la chaîne entre les sources, puis écrire une liste d'autorisation depuis le comportement documenté et la valider sur des événements réservés"),
        tool='policy_check.py',
        why=t("Documented behaviour generalises; a list copied from one day's events does not", "Le comportement documenté se généralise ; une liste copiée d'une journée d'événements non"),
        steps=t(['Read what each service should do', 'Follow the intrusion from the request to the data leaving', 'Write and validate the allowlist, then report in order of response'], ['Lire ce que chaque service doit faire', "Suivre l'intrusion de la requête à la sortie des données", "Écrire et valider la liste d'autorisation, puis rendre compte dans l'ordre de la réponse"]),
        concepts=t(['runtime incident', 'allowlist policy', 'held-out validation', 'service identity', 'containment order'], ["incident d'exécution", "politique par liste d'autorisation", 'validation sur données réservées', 'identité de service', 'ordre du confinement']),
        techniques=t(['Behaviour allowlisting validated on unseen events'], ["Liste d'autorisation de comportement validée sur des événements inédits"]),
        alternatives=t('Falco or Tetragon policies, Kubernetes audit logging, disabling service-account mounting where the API is not used.', "Des politiques Falco ou Tetragon, l'audit Kubernetes, la désactivation du montage des comptes de service quand l'API n'est pas utilisée.")),
    "sl-01": dict(
        title=t('Night and day on the platform', 'Nuit et jour sur la plateforme'),
        brief=t("Your shift on the platform that collects the company's records. A day of four sources is waiting, with a short description of each. Make sure you can trust them, then find what matters and hand over. Follow the README.", "Ton poste sur la plateforme qui collecte les enregistrements de l'entreprise. Une journée de quatre sources attend, avec une courte description de chacune. Assure-toi de pouvoir t'y fier, puis trouve ce qui compte et passe la main. Suis le README."),
        domains=['logs', 'soc', 'detection'], hint0=None,
        problem=t('A source has a gap, another is in local time, and a burst of failed sign-ins opened an account that then reached a server', 'Une source a un trou, une autre est en heure locale, et une rafale de connexions échouées a ouvert un compte qui a ensuite atteint un serveur'),
        approach=t('Check volume per source and hour, align clocks on a shared event, tune and validate a rule, then follow the account across sources', 'Vérifier le volume par source et par heure, aligner les horloges sur un événement commun, régler et valider une règle, puis suivre le compte entre les sources'),
        tool='mdetect.py',
        why=t('Searches are only as good as the data under them; a rule is only good if it holds on data it never saw', 'Une recherche ne vaut que par les données dessous ; une règle ne vaut que si elle tient sur des données jamais vues'),
        steps=t(['Count events per source per hour', 'Measure the clock offset with an event seen by two sources', 'Validate a rule on held-out data, then investigate in UTC and hand over'], ['Compter les événements par source et par heure', "Mesurer le décalage d'horloge avec un événement vu par deux sources", 'Valider une règle sur données réservées, puis enquêter en UTC et passer la main']),
        concepts=t(['source health', 'time normalisation', 'rule validation', 'cross-source correlation', 'shift reporting'], ['santé des sources', 'normalisation des heures', 'validation de règle', 'corrélation entre sources', 'rapport de poste']),
        techniques=t(['Data-health checks before searching', 'Offset measured from a shared event'], ['Contrôles de santé avant toute recherche', 'Décalage mesuré sur un événement commun']),
        alternatives=t("A SIEM's source-health dashboards and parsers with explicit time zones; Sigma rules tested in CI on labelled data.", "Les tableaux de santé des sources et des analyseurs avec fuseau explicite d'un SIEM ; des règles Sigma testées en CI sur des données étiquetées.")),
    "rt-04": dict(
        title=t('What did they miss?', "Qu'ont-ils manqué ?"),
        brief=t("An authorised exercise is over. The client wants to know what their team missed and what they got wrong. You have the operator's log and everything the client recorded. Flag format in the README.", "Un exercice autorisé est terminé. Le client veut savoir ce que son équipe a manqué et ce qu'elle a mal compris. Tu as le journal de l'opérateur et tout ce que le client a enregistré. Format du drapeau dans le README."),
        domains=['red-team', 'soc', 'detection'], hint0=None,
        problem=t('One step left records but raised nothing, one step ran where nothing records, and one alert credited to the exercise was approved administration', "Une étape a laissé des traces sans rien déclencher, une autre a tourné là où rien n'enregistre, et une alerte attribuée à l'exercice était de l'administration approuvée"),
        approach=t('For each step check whether anything was recorded and whether anything fired; check every exercise-tagged alert against changes', 'Pour chaque étape, vérifier si quelque chose a été enregistré et si quelque chose a sonné ; confronter chaque alerte étiquetée exercice aux changements'),
        tool='grep',
        why=t('Missing records, missing alerts and wrong attribution need different fixes', "Absence d'enregistrement, absence d'alerte et mauvaise attribution demandent des corrections différentes"),
        steps=t(['Line up each step with records and alerts', 'Separate missing records from missing alerts', 'Check exercise-tagged alerts against approved changes'], ['Aligner chaque étape avec enregistrements et alertes', "Séparer l'absence d'enregistrement de l'absence d'alerte", 'Confronter les alertes étiquetées exercice aux changements approuvés']),
        concepts=t(['detection gap', 'visibility gap', 'attribution', 'purple review'], ['trou de détection', 'trou de visibilité', 'attribution', 'revue purple']),
        techniques=t(['Step-by-step exercise review'], ["Revue de l'exercice étape par étape"]),
        alternatives=t('A purple-team platform that replays each technique and records which sensor and rule saw it.', "Une plateforme purple team qui rejoue chaque technique et note quel capteur et quelle règle l'ont vue.")),
    "rt-05": dict(
        title=t('Writing it up for Northwind', 'Le rapport pour Northwind'),
        brief=t("An authorised engagement for a fictional client is over. Turn the operator's log and evidence into the report the client will act on. Follow the README.", "Une mission autorisée pour un client fictif est terminée. Transforme le journal de l'opérateur et les preuves en rapport sur lequel le client agira. Suis le README."),
        domains=['red-team', 'soc', 'networking', 'detection'], hint0=None,
        problem=t('The report must respect the agreed rules, keep only findings the evidence supports, and fix the weaknesses the path used', 'Le rapport doit respecter les règles convenues, ne garder que les constats appuyés et corriger les faiblesses du chemin'),
        approach=t('Check every action against the rules, follow the path through the evidence, keep supported findings, then choose remediation that breaks the path', 'Confronter chaque action aux règles, suivre le chemin dans les preuves, garder les constats appuyés, puis choisir des remèdes qui cassent le chemin'),
        tool='remediation_check.py',
        why=t('A client acts on what the report proves; unsupported claims and useless fixes waste their effort', 'Un client agit sur ce que le rapport prouve ; affirmations non appuyées et remèdes inutiles gaspillent ses efforts'),
        steps=t(['Read the rules, then the log', 'Rebuild the path with evidence and drop unsupported findings', 'Rate the findings and choose remediation'], ['Lire les règles, puis le journal', 'Reconstruire le chemin avec les preuves et retirer les constats non appuyés', 'Noter les constats et choisir les remèdes']),
        concepts=t(['rules of engagement', 'attack path', 'evidence support', 'risk rating', 'remediation'], ["règles d'engagement", "chemin d'attaque", 'appui des preuves', 'notation du risque', 'remédiation']),
        techniques=t(['Evidence-referenced engagement reporting'], ['Rapport de mission référencé par les preuves']),
        alternatives=t("Report templates from the PTES or a firm's own methodology; a retest after remediation.", 'Des modèles de rapport PTES ou ceux du cabinet ; un retest après remédiation.')),
    "vr-04": dict(
        title=t('Closed, they said', 'Fermé, disaient-ils'),
        brief=t("Two versions of a small service. The maintainers say the second one closes last month's crash report. Is that true? Follow the README.", "Deux versions d'un petit service. Les mainteneurs disent que la seconde règle le rapport de plantage du mois dernier. Est-ce vrai ? Suis le README."),
        domains=['vuln-research', 'programming', 'reversing'], hint0=None,
        problem=t('The fix blocks the reported input but not the cause: a total truncated to 16 bits', "La correction bloque l'entrée signalée mais pas la cause : un total tronqué à 16 bits"),
        approach=t("Find the real cause of the crash, list which inputs still reach it through every component's limits, then reproduce on the fixed version", "Trouver la vraie cause du plantage, lister les entrées qui l'atteignent encore à travers les limites de chaque composant, puis reproduire sur la version corrigée"),
        tool='run.py',
        why=t('A fix is only complete if it removes the condition, not one example of it', "Une correction n'est complète que si elle supprime la condition, pas un exemple"),
        steps=t(['Reproduce the original report', 'Compare what the fix checks with what caused the crash', 'Find an input within the limits that still reaches the cause'], ["Reproduire le rapport d'origine", 'Comparer ce que vérifie la correction et ce qui a causé le plantage', 'Trouver une entrée dans les limites qui atteint encore la cause']),
        concepts=t(['incomplete fix', 'integer truncation', 'reachability', 'fix comparison'], ['correction incomplète', 'troncature entière', 'atteignabilité', 'comparaison de correctifs']),
        techniques=t(['Root-cause-driven fix review'], ['Revue de correctif guidée par la cause racine']),
        alternatives=t('Fuzzing the fixed version with boundary-aware inputs; static checks for arithmetic on narrow types.', "Fuzzer la version corrigée avec des entrées aux frontières ; contrôles statiques de l'arithmétique sur types étroits.")),
    "vr-05": dict(
        title=t('Report B', 'Le rapport B'),
        brief=t('Maintainers of a small library shipped a second version after report A. Report B arrived since. Find out what is wrong, fix it, prove the fix, and write the notice users will read. Follow the README.', "Les mainteneurs d'une petite bibliothèque ont publié une seconde version après le rapport A. Le rapport B est arrivé depuis. Trouve ce qui ne va pas, corrige, prouve la correction et rédige l'avis que liront les utilisateurs. Suis le README."),
        domains=['vuln-research', 'programming', 'reversing'], hint0=None,
        problem=t('The patch fixed one function; a neighbouring function trusts a count from the input and reads past the buffer', "Le correctif a réparé une fonction ; une fonction voisine fait confiance à un compteur de l'entrée et lit au-delà du tampon"),
        approach=t('Read each report against the version it concerns, find the unprotected path, fix the model and verify against crashes and regressions', 'Lire chaque rapport face à sa version, trouver le chemin non protégé, corriger le modèle et vérifier sur plantages et régressions'),
        tool='verify.py',
        why=t('A fix is proven when the crash inputs are rejected and normal inputs still work', 'Une correction est prouvée quand les entrées de plantage sont refusées et que les entrées normales marchent'),
        steps=t(['Match each report to its version and function', 'Find the condition the second function never checks', 'Fix, verify, then write the notice'], ['Relier chaque rapport à sa version et sa fonction', 'Trouver la condition que la seconde fonction ne vérifie jamais', "Corriger, vérifier, puis rédiger l'avis"]),
        concepts=t(['root cause analysis', 'patch review', 'reproduction', 'impact', 'fix verification'], ['analyse de cause racine', 'revue de correctif', 'reproduction', 'impact', 'vérification de correction']),
        techniques=t(['Variant analysis after a patch', 'Regression-backed fix verification'], ['Analyse de variantes après un correctif', 'Vérification de correction par tests de régression']),
        alternatives=t('Fuzzing each parser function separately with sanitizers in CI; a coordinated disclosure process with a CVE.', 'Fuzzer chaque fonction séparément avec sanitizers en CI ; une divulgation coordonnée avec un CVE.')),
    "bx-04": dict(
        title=t('Four builds, one bug', 'Quatre builds, un bogue'),
        brief=t('One small program, built four different ways. An auditor asks which build leaves the known bug most usable to someone who learned one address in the program. Flag format in the README.', "Un petit programme, compilé de quatre façons. Un auditeur demande quel build laisse le bogue connu le plus utilisable par quelqu'un qui a appris une adresse du programme. Format du drapeau dans le README."),
        domains=['binary-exploitation', 'programming', 'reversing'], hint0=None,
        problem=t('Builds differ in stack protection, fixed addresses and executable memory; one has neither protection nor moving addresses', "Les builds diffèrent par la protection de pile, les adresses fixes et la mémoire exécutable ; l'un n'a ni protection ni adresses mobiles"),
        approach=t('Read each protection from the files themselves, match crash and address records to builds, then judge the combination', 'Lire chaque protection dans les fichiers eux-mêmes, relier plantages et adresses aux builds, puis juger la combinaison'),
        tool='readelf',
        why=t('Each protection leaves a trace in the binary; behaviour records only confirm it', 'Chaque protection laisse une trace dans le binaire ; les comportements ne font que confirmer'),
        steps=t(['Read the file type, symbols and program headers of each build', 'Match crash and address records to builds', 'Pick the build with no overwrite check and fixed addresses'], ['Lire type, symboles et en-têtes de programme de chaque build', 'Relier plantages et adresses aux builds', "Choisir le build sans contrôle d'écrasement et à adresses fixes"]),
        concepts=t(['stack canary', 'non-executable memory', 'position independence and ASLR', 'code reuse'], ['canari de pile', 'mémoire non exécutable', 'indépendance de position et ASLR', 'réutilisation de code']),
        techniques=t(['Mitigation audit from the binary'], ['Audit des protections depuis le binaire']),
        alternatives=t('checksec or similar scripts automate these readelf checks in CI.', 'checksec ou des scripts semblables automatisent ces vérifications readelf en CI.')),
    "bx-05": dict(
        title=t('Readers that crash', 'Des lecteurs qui plantent'),
        brief=t('Door badge readers crash in the field. The vendor says the build is hardened, so it is only a stability problem. Find out whether that is true and what should be done. Follow the README.', "Des lecteurs de badges plantent sur le terrain. L'éditeur dit que le build est durci, donc que c'est un simple problème de stabilité. Vérifie si c'est vrai et ce qu'il faut faire. Suis le README."),
        domains=['binary-exploitation', 'programming', 'reversing'], hint0=None,
        problem=t('An unbounded copy into a heap object overwrites the function pointer stored right after the buffer, which is then called', 'Une copie non bornée dans un objet du tas écrase le pointeur de fonction juste après le tampon, appelé ensuite'),
        approach=t('Locate the copy and the memory it writes, list what lies after the buffer, check which protections cover that memory, then plan the fix', 'Localiser la copie et la mémoire écrite, lister ce qui suit le tampon, vérifier quelles protections couvrent cette mémoire, puis planifier la correction'),
        tool='readelf',
        why=t("Protections only matter for the memory they guard; the overwritten pointer is outside the stack protector's reach", "Les protections ne valent que pour la mémoire qu'elles gardent ; le pointeur écrasé échappe à la protection de pile"),
        steps=t(['Find the copy and where the buffer lives', 'Find what follows the buffer and when it is used', 'Check each protection against that memory, then plan'], ['Trouver la copie et où vit le tampon', 'Trouver ce qui suit le tampon et quand il est utilisé', 'Confronter chaque protection à cette mémoire, puis planifier']),
        concepts=t(['heap object overflow', 'function pointer corruption', 'mitigation limits', 'exploitability assessment'], ["débordement d'objet du tas", 'corruption de pointeur de fonction', 'limites des protections', "évaluation de l'exploitabilité"]),
        techniques=t(['Memory-location-driven exploitability assessment'], ["Évaluation guidée par l'emplacement mémoire"]),
        alternatives=t('Fuzzing the keypad parser; control-flow integrity in the build; a memory-safe rewrite of the parser.', "Fuzzer l'analyseur du clavier ; intégrité du flot de contrôle ; réécriture de l'analyseur en langage sûr.")),
}

QUESTIONS = {
    "problem": t("What was the actual problem in this case?", "Quel était le vrai problème de ce cas ?"),
    "approach": t("Which approach solves it?", "Quelle approche le résout ?"),
    "tool": t("Which tool did the key step?", "Quel outil a fait l'étape clé ?"),
    "why": t("Why does that approach work?", "Pourquoi cette approche fonctionne-t-elle ?"),
    "explain": t("Which order of steps explains the solve?", "Quel ordre d'étapes explique la résolution ?"),
}


def rank(seed, items):
    return sorted(items, key=lambda x: hashlib.sha256((seed + "|" + json.dumps(x, ensure_ascii=False)).encode()).hexdigest())


def mcq(lab_id, key, right, pool):
    """Right answer + 3 wrong ones from cases sharing no domain, in a stable shuffled order."""
    wrong = rank(lab_id + key, pool)[:3]
    opts = rank(lab_id + key + "order", [right] + wrong)
    return {"key": key, "q": QUESTIONS[key], "options": {"en": [o["en"] for o in opts], "fr": [o["fr"] for o in opts]},
            "answer": opts.index(right)}


def assess(lab_id, c):
    others = [(i, o) for i, o in CASES.items() if i != lab_id and not set(o["domains"]) & set(c["domains"])]
    out = []
    for key in ("problem", "approach", "why"):
        pool = [o[key] for _, o in others if o[key] != c[key]]
        out.append(mcq(lab_id, key, c[key], pool))
    tools = sorted({o["tool"] for _, o in others if o["tool"] != c["tool"]})
    out.append(mcq(lab_id, "tool", t(c["tool"], c["tool"]), [t(x, x) for x in tools]))
    # Explanation: the right order of this case's own three steps against three wrong orders.
    en, fr = c["steps"]["en"], c["steps"]["fr"]
    orders = [(0, 1, 2), (1, 0, 2), (2, 1, 0), (0, 2, 1), (1, 2, 0), (2, 0, 1)]
    def as_text(o, s):
        return " → ".join(s[i] for i in o)
    right = t(as_text(orders[0], en), as_text(orders[0], fr))
    wrong = [t(as_text(o, en), as_text(o, fr)) for o in orders[1:]]
    out.append(mcq(lab_id, "explain", right, wrong))
    return out


LOCK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "case_assess_lock.json")


def rights(c):
    """The correct option of each reflection question, as assess() builds them."""
    en, fr = c["steps"]["en"], c["steps"]["fr"]
    return {"problem": c["problem"], "approach": c["approach"], "why": c["why"], "tool": t(c["tool"], c["tool"]),
            "explain": t(" → ".join(en), " → ".join(fr))}


def locked_assess(lab_id, c, lock, changed):
    """Distractors are drawn from the other cases, so adding a case could reshuffle the wrong options of
    existing ones. Each case's questions are generated once and kept in case_assess_lock.json; they are
    regenerated only when the case's own correct answers change (reported), never because others were added."""
    want = rights(c)
    old = lock.get(lab_id)
    if old is not None and all(q["key"] in want and {"en": q["options"]["en"][q["answer"]], "fr": q["options"]["fr"][q["answer"]]} == want[q["key"]] for q in old):
        return old
    lock[lab_id] = assess(lab_id, c)
    changed.append(lab_id + (" (own answers changed)" if old is not None else " (new)"))
    return lock[lab_id]


def main():
    path = os.path.join(ASSETS, "labs.json")
    cat = json.load(open(path, encoding="utf-8"))
    lock = json.load(open(LOCK, encoding="utf-8")) if os.path.exists(LOCK) else {}
    changed = []
    unguided = {m["id"] for m in cat["labs"] if m["mode"] == "unguided"}
    missing, extra = unguided - set(CASES), set(CASES) - unguided
    assert not missing and not extra, (missing, extra)
    for m in cat["labs"]:
        c = CASES.get(m["id"])
        if not c:
            m.pop("case", None)
            m.pop("debrief", None)
            m.pop("assess", None)
            continue
        hints = m.get("hints") or {"en": [], "fr": []}
        if c["hint0"]:
            # Prepend once: the neutral hint comes first, the existing ones follow.
            base = m.get("case", {}).get("base_hints", hints)
            m["hints"] = {lang: [c["hint0"][lang]] + base[lang] for lang in ("en", "fr")}
        else:
            base = m.get("case", {}).get("base_hints", hints)
        m["case"] = {"code": code(m["id"]), "title": c["title"], "brief": c["brief"], "domains": c["domains"], "base_hints": base}
        m["debrief"] = {"concepts": c["concepts"], "techniques": c["techniques"], "alternatives": c["alternatives"],
                        "steps": c["steps"]}
        m["assess"] = locked_assess(m["id"], c, lock, changed)
    codes = [m["case"]["code"] for m in cat["labs"] if "case" in m]
    assert len(codes) == len(set(codes)), "case codes collide"
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(cat, fh, ensure_ascii=False, indent=1)
    print(f"{len(codes)} unguided cases: {', '.join(sorted(codes))}")
    for k in [k for k in lock if k not in CASES]:
        del lock[k]
    with open(LOCK, "w", encoding="utf-8") as fh:
        json.dump(dict(sorted(lock.items())), fh, ensure_ascii=False, indent=1)
        fh.write("\n")
    print("reflection questions generated:", ", ".join(changed) if changed else "none (all from case_assess_lock.json)")


if __name__ == "__main__":
    main()
