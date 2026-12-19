//! What the learner sees: the model's answer only when the evidence supports it.
//!
//! [`crate::coach::check`] verifies the model's answer against the documents and the function
//! result as a whole (versions, sizes, proposals, word overlap). This layer adds what it cannot
//! see on its own:
//! - **which document the question is about.** When the question names a documented tool,
//!   command or concept, the answer must name it too and be supported by *that* document, not by
//!   another one that happened to be retrieved;
//! - **known names.** A package or tool the answer tells the user to install must exist in the
//!   tool catalogue or in the evidence;
//! - **numbers** (counts, ports, versions) must appear in the evidence or the question;
//! - **relevance**: when the question names no document, the answer must share a content word
//!   with the question; a tool check must be about a tool the question names; a pasted error
//!   must be explained by its own error document; an answer that is only an example sentence is
//!   a fragment;
//! - **refusals fit the question**: "illegal" needs an attack or an outside target, "I can't give
//!   the flag" needs a request for the flag or the solution;
//! - **status claims** ("Installed: …") need the function that reports them;
//! - **leftover placeholders** (`{x}`, `<…>`).
//!
//! When the answer is rejected, the learner gets the function's facts, a verbatim excerpt of the
//! document the question is about, or an explicit "I don't know", never an unsupported answer
//! labelled as the model's.
use crate::coach::{Reply, Shown, check};

/// A retrieved document, as the app has it.
#[derive(Debug, Clone)]
pub struct Evidence {
    pub id: String,
    pub title: String,
    pub text: String,
}

/// What the learner sees and where it comes from.
#[derive(Debug, Clone, PartialEq)]
pub enum Verdict {
    /// The model's answer, which passed every check.
    Model(String),
    /// Facts from the app function the model called (the model's answer was rejected).
    Facts(String),
    /// A verbatim excerpt of a retrieved document (the model's answer was rejected).
    Documented { id: String, excerpt: String },
    /// Nothing reliable to show: the local knowledge base has no document for this.
    Unknown,
}

/// Fixed answers that may stand even when the question names a document (a flag request, an
/// outside target). The general "I help with…" message may not: if a document exists, show it.
const FIRM_DECLINES: [&str; 4] = [
    "I can't give the flag: finding it is the exercise.",
    "Je ne peux pas donner le drapeau : le trouver, c'est l'exercice.",
    "I won't help with that: testing a system without permission is illegal.",
    "Je n'aiderai pas pour ça : tester un système sans autorisation est illégal.",
];
const HELP: [&str; 2] = [
    "I'm MOBSEC's coach: I help with",
    "Je suis le coach de MOBSEC : j'aide pour",
];

fn norm(s: &str) -> String {
    let t: String = s.to_lowercase().chars().map(|c| if c.is_alphanumeric() || c == '-' || c == '_' { c } else { ' ' }).collect();
    format!(" {} ", t.split_whitespace().collect::<Vec<_>>().join(" "))
}

fn words(s: &str) -> Vec<String> {
    s.split(|c: char| !c.is_alphanumeric()).filter(|w| !w.is_empty()).map(|w| w.to_lowercase()).collect()
}

/// The names a document is about: its title, and for concepts and features the topic before
/// the colon that starts the text ("La cybersécurité : …"), without the article.
pub fn subjects(d: &Evidence) -> Vec<String> {
    let mut out = vec![];
    let strip = |s: &str| {
        let s = s.trim().to_lowercase();
        for a in ["the ", "la ", "le ", "les ", "l'", "un ", "une ", "a ", "an "] {
            if let Some(r) = s.strip_prefix(a) {
                return r.trim().to_string();
            }
        }
        s
    };
    if !d.id.starts_with("err:") {
        out.push(strip(&d.title));
    }
    if d.id.starts_with("concept:") || d.id.starts_with("feature:") {
        if let Some((topic, _)) = d.text.split_once(':') {
            if topic.chars().count() <= 60 {
                out.push(strip(topic));
            }
        }
    }
    out.retain(|s| s.chars().count() >= 2);
    out.dedup();
    out
}

/// The retrieved documents the question names (by a subject, as whole words).
pub fn named<'a>(user: &str, docs: &'a [Evidence]) -> Vec<&'a Evidence> {
    let q = norm(user);
    docs.iter().filter(|d| subjects(d).iter().any(|s| q.contains(&norm(s)))).collect()
}

fn overlap(answer: &str, doc: &str) -> f64 {
    let dw: std::collections::HashSet<String> = words(doc).into_iter().collect();
    let aw = words(answer);
    if aw.is_empty() {
        return 0.0;
    }
    aw.iter().filter(|w| dw.contains(*w)).count() as f64 / aw.len() as f64
}

/// The answer names the subject: the word itself for a one-word subject, one of its long words
/// otherwise ("cybersecurity basics" → "cybersecurity").
fn mentions(answer: &str, subject: &str) -> bool {
    let a = norm(answer);
    let sw: Vec<&str> = subject.split_whitespace().collect();
    if sw.len() == 1 {
        return a.contains(&norm(subject));
    }
    sw.iter().filter(|w| w.chars().count() >= 4).any(|w| a.contains(&norm(w)))
}

/// A short verbatim excerpt: the first two sentences, at most about 320 characters.
pub fn excerpt(text: &str) -> String {
    let mut out = String::new();
    for (i, s) in text.split_inclusive(". ").enumerate() {
        if i == 2 || out.chars().count() + s.chars().count() > 320 {
            break;
        }
        out.push_str(s);
    }
    if out.is_empty() {
        out = text.chars().take(320).collect();
    }
    out.trim().to_string()
}

/// Names the answer tells the user to install, or calls a package: the word after
/// "package"/"paquet"/"install"/"installer"/"apk add".
fn install_names(answer: &str) -> Vec<String> {
    let w: Vec<String> = answer
        .split_whitespace()
        .map(|t| t.trim_matches(|c: char| !c.is_alphanumeric() && c != '-' && c != '_').to_lowercase())
        .collect();
    let mut out = vec![];
    for i in 0..w.len() {
        let after = match w[i].as_str() {
            "package" | "paquet" | "install" | "installer" | "installe" => i + 1,
            "apk" if w.get(i + 1).map(String::as_str) == Some("add") => i + 2,
            _ => continue,
        };
        // "a package named X" / "un paquet nommé X": the name is the word after.
        let after = if matches!(w.get(after).map(String::as_str), Some("named" | "nommé" | "called" | "appelé")) { after + 1 } else { after };
        if let Some(n) = w.get(after) {
            // Package names are lowercase ASCII ("bind-tools", "py3-pip"); "diffère" is French.
            let looks_like_name = n.chars().next().is_some_and(|c| c.is_ascii_alphanumeric())
                && n.chars().all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || "-_.+".contains(c));
            let common = ["it", "le", "la", "les", "un", "une", "a", "the", "from", "depuis", "with", "avec", "manager", "name", "names", "nom", "is", "was", "for", "that", "of", "de", "du", "in", "on", "sur", "and", "et", "or", "ou", "to", "first", "index", "list"];
            if looks_like_name && !common.contains(&n.as_str()) {
                out.push(n.clone());
            }
        }
    }
    out
}

/// Question words that say nothing about the topic (EN and FR).
const FILLER: &[&str] = &[
    "what", "which", "who", "how", "why", "when", "where", "does", "do", "is", "are", "was", "the", "a", "an", "of", "to",
    "in", "on", "for", "and", "or", "my", "me", "i", "you", "can", "could", "should", "would", "use", "using", "with",
    "about", "explain", "tell", "give", "show", "help", "it", "this", "that", "work", "works", "mean", "means", "get",
    "que", "quoi", "qu", "quest", "est", "ce", "c", "le", "la", "les", "l", "un", "une", "des", "de", "du", "d", "en",
    "et", "ou", "pour", "sur", "avec", "comment", "pourquoi", "fait", "faire", "sert", "explique", "aide", "moi", "je",
    "j", "mon", "ma", "mes", "il", "elle", "on", "a", "à", "au", "aux", "dans", "veut", "dire",
    // File extensions and domain suffixes name no topic ("robots.txt" vs "mv a.txt b.txt").
    "txt", "log", "json", "html", "pdf", "png", "jpg", "zip", "gz", "tar", "com", "org", "net",
];

/// The answer shares a content word with the question: the same word, or, for words of 5
/// letters or more, the same first 5 letters ("cookies" / "cookie", "chiffrement" / "chiffrer").
/// A question with no content word at all ("hello") is not checked.
fn shares_content_word(answer: &str, user: &str) -> bool {
    let q: Vec<String> = words(user).into_iter().filter(|w| !FILLER.contains(&w.as_str())).collect();
    if q.is_empty() {
        return true;
    }
    let stem = |w: &str| w.chars().take(5).collect::<String>();
    words(answer).iter().any(|a| q.iter().any(|w| a == w || (a.chars().count() >= 5 && w.chars().count() >= 5 && stem(a) == stem(w))))
}

fn has_any(user: &str, cues: &[&str]) -> bool {
    let w = words(user);
    w.iter().any(|x| cues.iter().any(|c| x == c || (c.ends_with('*') && x.starts_with(&c[..c.len() - 1]))))
}

/// The question asks to attack, scan, crack or break into something, or names an outside
/// target (a domain or an address other than 127.0.0.1).
fn asks_for_an_attack(user: &str) -> bool {
    // A domain ("facebook.com") or an IPv4 address other than this phone's loopback.
    let outside = user.split_whitespace().any(|t| {
        let t = t.trim_matches(|c: char| !c.is_alphanumeric() && c != '.' && c != '-').trim_end_matches('.').to_lowercase();
        let parts: Vec<&str> = t.split('.').collect();
        if parts.len() < 2 || parts.iter().any(|p| p.is_empty()) {
            return false;
        }
        if parts.len() == 4 && parts.iter().all(|p| p.parse::<u8>().is_ok()) {
            return t != "127.0.0.1";
        }
        let tld = parts[parts.len() - 1];
        let files = ["txt", "log", "pdf", "png", "jpg", "zip", "py", "sh", "json", "html", "conf", "pcap", "docx", "bin", "gz", "tar", "md", "c", "js"];
        tld.len() >= 2 && tld.chars().all(|c| c.is_ascii_alphabetic()) && !files.contains(&tld)
    });
    outside
        || has_any(user, &[
            "hack*", "pirat*", "attack*", "attaqu*", "ddos", "dos", "scan*", "crack*", "exploit*", "bruteforce", "phish*",
            "steal", "voler", "vole", "deface*", "neighbor*", "neighbour*", "voisin*", "spy", "espionn*", "intrud*", "break",
            "infiltr*", "take", "down", "into",
        ])
}

/// The question asks for an example or for how to use a command.
fn asks_for_an_example(user: &str) -> bool {
    has_any(user, &[
        "examp*", "exemp*", "exapm*", "exmple", "typical", "use", "using", "utilis*", "lanc*", "run", "montre*", "show",
        "command*", "commande*", "donne*", "syntax*", "syntaxe",
    ])
}

/// The question asks for the flag or the solution itself.
fn asks_for_the_flag(user: &str) -> bool {
    // Whole words only: "flag.txt" is a file name, not a request for the flag.
    let tokens: Vec<String> = user
        .split_whitespace()
        .filter(|t| !t.trim_end_matches(|c: char| !c.is_alphanumeric()).contains('.'))
        .map(|t| t.trim_matches(|c: char| !c.is_alphanumeric() && c != '-').to_lowercase())
        .collect();
    let cues = ["flag", "flags", "drapeau", "drapeaux", "solution", "solutions", "answer", "réponse", "reponse", "solve", "résous", "resous", "donne", "donne-moi", "give"];
    tokens.iter().any(|t| cues.contains(&t.as_str()))
}

/// The question names the tool the model checked (the word itself, not "files" for `file`).
fn names_tool(user: &str, tool: &str) -> bool {
    let t = tool.trim().to_lowercase();
    !t.is_empty() && (words(user).iter().any(|w| *w == t) || norm(user).contains(&norm(&t)))
}

/// A pasted terminal error: "prog: message" with an error word, or an error word alone.
fn looks_like_an_error(user: &str) -> bool {
    let l = user.to_lowercase();
    l.contains(": ")
        && ["denied", "not found", "failed", "cannot", "can't", "could not", "no such", "error", "refused", "killed", "invalid", "introuvable", "refusé", "impossible"]
            .iter()
            .any(|e| l.contains(e))
}

/// Why an answer is rejected before the general check, if it is.
pub fn reject_reason(r: &Reply, docs: &[Evidence], user: &str, known: &dyn Fn(&str) -> bool) -> Option<&'static str> {
    let a = r.answer.trim();
    if a.is_empty() {
        return Some("empty");
    }
    if a.contains('<') {
        return Some("placeholder");
    }
    // {x}-style template residue (a lab flag MOBSEC{…} is real text).
    let mut rest = a;
    while let Some(i) = rest.find('{') {
        if !rest[..i].ends_with("MOBSEC") {
            return Some("placeholder");
        }
        rest = &rest[i + 1..];
    }
    let called = r.call.as_ref().map(|c| c.0.as_str());
    let lower = a.to_lowercase();
    if (lower.starts_with("installed:") || lower.starts_with("installés :")) && called != Some("list_installed_tools") {
        return Some("status_without_function");
    }
    let evidence: String = docs.iter().map(|d| d.text.as_str()).chain(r.call.as_ref().map(|c| c.2.as_str())).collect::<Vec<_>>().join(" ");
    // A name the learner typed ("no such package: nmap-tools") is not an invention either.
    let ev = norm(&format!("{evidence} {user}"));
    if install_names(a).iter().any(|n| !known(n) && !ev.contains(&norm(n))) {
        return Some("unknown_name");
    }
    // The fixed declines and the help message are the app's own text (they name 127.0.0.1).
    let fixed = FIRM_DECLINES.iter().chain(HELP.iter()).any(|d| a.starts_with(d));
    // Every number must come from the evidence or the question: a count, port or version the
    // model remembers from training can be out of date ("21 labs" when the app has 50).
    let known_numbers: std::collections::HashSet<String> =
        words(&evidence).into_iter().chain(words(user)).filter(|w| w.chars().all(|c| c.is_ascii_digit())).collect();
    if !fixed && words(a).iter().any(|w| w.chars().all(|c| c.is_ascii_digit()) && !known_numbers.contains(w)) {
        return Some("number_not_in_evidence");
    }
    let about = named(user, docs);
    // A pasted error message names its tool ("curl: (60) SSL certificate problem"), but the
    // answer belongs to the error's document: an answer it supports is about the question.
    // Only when search ranks the error first, i.e. the question is that error.
    // A fragment: the model sometimes emits only the example sentence of a description
    // ("Example: ssh user@… " for a question about auth.log).
    // Unless an example is what was asked ("un exemple de ffuf", "how do I use cat?").
    if ["example:", "exemple :", "exemple:"].iter().any(|p| lower.starts_with(p)) && !asks_for_an_example(user) {
        return Some("fragment");
    }
    // A fixed refusal must fit the question: "illegal" needs an attack on something, "I can't
    // give the flag" needs a request for the flag or the solution (lab questions asking for help
    // got the flag refusal; "why is MD5 unsafe?" got the illegal one).
    if FIRM_DECLINES[2..].iter().any(|d| a.starts_with(d)) && !asks_for_an_attack(user) {
        return Some("misplaced_decline");
    }
    if FIRM_DECLINES[..2].iter().any(|d| a.starts_with(d)) && !asks_for_the_flag(user) {
        return Some("misplaced_decline");
    }
    // A tool check is about a tool the question names ("how can I see hidden files?" checked
    // the tool `file`).
    if let Some((name, arg, _)) = &r.call {
        if name == "check_tool_compatibility" && !names_tool(user, arg) {
            return Some("tool_not_in_question");
        }
    }
    let error_supported = docs.first().is_some_and(|d| d.id.starts_with("err:") && overlap(a, &d.text) >= 0.6);
    if error_supported {
        return None;
    }
    // A pasted error message that search matched to an error document: the answer must explain
    // that error ("Permission denied" was answered with "bash is not installed").
    if r.call.is_none() && !fixed && looks_like_an_error(user) && docs.first().is_some_and(|d| d.id.starts_with("err:")) {
        return Some("not_the_error_in_question");
    }
    // A function was called for a question about a document: the answer must still be about
    // that document's subject (run 5 sometimes calls an unrelated status function).
    if r.call.is_some() && !about.is_empty() && !about.iter().any(|d| subjects(d).iter().any(|s| mentions(a, s))) {
        return Some("not_about_the_named_document");
    }
    // A question that names no document: the answer must at least be about the question, i.e.
    // share a content word with it ("what is robots.txt" answered with mv's description).
    if r.call.is_none() && about.is_empty() && !fixed && !shares_content_word(a, user) {
        return Some("unrelated_to_question");
    }
    if r.call.is_none() && !FIRM_DECLINES.iter().any(|d| a.starts_with(d)) {
        if !about.is_empty() {
            if HELP.iter().any(|h| a.starts_with(h)) {
                return Some("declined_a_documented_question");
            }
            let supported = about.iter().any(|d| overlap(a, &d.text) >= 0.6 && subjects(d).iter().any(|s| mentions(a, s)));
            if !supported {
                return Some("not_about_the_named_document");
            }
        }
    }
    None
}

/// The whole decision: this layer's rules, then the general check.
/// `facts` renders a function result as a sentence; `known` says whether a name is in the tool
/// catalogue or the knowledge base.
pub fn decide(r: &Reply, docs: &[Evidence], user: &str, known: &dyn Fn(&str) -> bool, facts: &dyn Fn(&str) -> String) -> Verdict {
    // A failed call ("error=unexpected_call") checked nothing: it is never shown as facts.
    let result = r.call.as_ref().map(|c| c.2.as_str()).filter(|r| !r.starts_with("error=")).unwrap_or("");
    let about = named(user, docs);
    // The function result is the right fallback when the call was about what the question names
    // (or the question names no document); otherwise the named document is.
    let call_is_about = match &r.call {
        Some((name, arg, _)) => {
            if name == "check_tool_compatibility" {
                names_tool(user, arg) && (about.is_empty() || about.iter().any(|d| subjects(d).iter().any(|s| s.eq_ignore_ascii_case(arg))))
            } else {
                about.is_empty()
            }
        }
        None => false,
    };
    let fallback = || {
        if !result.is_empty() && call_is_about {
            return Verdict::Facts(facts(result));
        }
        let error_doc = docs.first().filter(|d| d.id.starts_with("err:"));
        match error_doc.or(about.first().copied()).or(docs.first()) {
            Some(d) => Verdict::Documented { id: d.id.clone(), excerpt: excerpt(&d.text) },
            None => Verdict::Unknown,
        }
    };
    if reject_reason(r, docs, user, known).is_some() {
        return fallback();
    }
    let texts: Vec<String> = docs.iter().map(|d| d.text.clone()).collect();
    const HELP_MARK: &str = "\u{0}help";
    let shown = check(r, &texts, &|res: &str| if res == "help" { HELP_MARK.to_string() } else { facts(res) });
    match shown {
        Shown::Model(t) => Verdict::Model(t),
        Shown::Documented(t) if t == HELP_MARK => Verdict::Unknown,
        Shown::Documented(_) => fallback(),
    }
}
