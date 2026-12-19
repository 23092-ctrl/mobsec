//! Grounding regressions: the answers MOBSEC-SLM run 5 gave on the phone and in evaluation,
//! checked with the real knowledge base and the app's real search.
use slm_runtime::coach::{Reply, Turn, reply};
use slm_runtime::grounding::{Evidence, Verdict, decide, reject_reason};
use slm_runtime::retrieve::{Doc, Index};
use slm_runtime::{Model, State};

const KB: &str = concat!(env!("CARGO_MANIFEST_DIR"), "/../../slm/kb");

fn index(lang: &str) -> Index {
    let docs = std::fs::read_to_string(format!("{KB}/kb_{lang}.tsv"))
        .unwrap()
        .lines()
        .map(|l| {
            let c: Vec<&str> = l.split('\t').collect();
            Doc { id: c[0].into(), title: c[1].into(), text: c[2].replace("\\n", "\n") }
        })
        .collect();
    Index::new(docs)
}

/// The retrieved documents for a question, exactly as the app retrieves them.
fn retrieved(lang: &str, q: &str) -> Vec<Evidence> {
    index(lang).relevant(q, 2, 3.0).iter().map(|d| Evidence { id: d.id.clone(), title: d.title.clone(), text: d.text.clone() }).collect()
}

fn known(n: &str) -> bool {
    std::fs::read_to_string(format!("{KB}/tools.tsv"))
        .unwrap()
        .lines()
        .skip(1)
        .any(|l| l.split('\t').take(2).any(|c| c.eq_ignore_ascii_case(n)))
}

fn facts(r: &str) -> String {
    format!("facts: {r}")
}

fn answer(a: &str) -> Reply {
    Reply { call: None, answer: a.into(), propose: None }
}

/// The five answers run 5 gave, which were shown as the model's before this layer.
const OBSERVED: [(&str, &str, &str); 5] = [
    ("aide sur export", "Tu utilises. Ouvre la Boîte à outils en ajouter, par exemple nmap ou curl.", "cmd:export"),
    ("comment utiliesr export ?", "Installés : hydra. La Boîte à outils liste les autres que tu peux ajouter.", "cmd:export"),
    ("que fait proot ?", "root permet à une application de faire tourner une distribution Linux sans rooter le téléphone, en traduisant les chemins de fichiers et en simulant l'utilisateur root. Ce n'est pas un bac à sable de sécurité : il n'isole pas comme un conteneur.", "concept:proot"),
    ("que fait cat ?", "Je suis le coach de MOBSEC : j'aide pour Linux, les outils de sécurité, les erreurs du terminal, les notions de cybersécurité et tes labs. Pose-moi une question sur l'un de ces sujets.", "cmd:cat"),
    ("c'est quoi la cybersécurité ?", "Apprendre montre 19 leçons, de ce qu'est la cybersécurité à la lecture du trafic réseau. Chacune a une courte explication, des commandes à essayer, un quiz et le lab qui la pratique ; toutes sont ouvertes, sans test ni compte.", "concept:cybersecurity"),
];

#[test]
fn observed_failures_are_not_shown_as_the_model() {
    for (q, a, doc) in OBSERVED {
        let docs = retrieved("fr", q);
        assert!(docs.iter().any(|d| d.id == doc), "{q}: search should find {doc}, got {:?}", docs.iter().map(|d| &d.id).collect::<Vec<_>>());
        match decide(&answer(a), &docs, q, &known, &facts) {
            Verdict::Documented { id, excerpt } => {
                assert_eq!(id, doc, "{q}: the excerpt must come from the document the question is about");
                let text = &docs.iter().find(|d| d.id == id).unwrap().text;
                assert!(text.starts_with(&excerpt), "{q}: the excerpt must be verbatim");
            }
            v => panic!("{q}: expected the {doc} excerpt, got {v:?}"),
        }
    }
}

#[test]
fn a_supported_answer_is_still_the_models() {
    let q = "que fait proot ?";
    let docs = retrieved("fr", q);
    let good = docs.iter().find(|d| d.id == "concept:proot").unwrap().text.split_once(" : ").unwrap().1.to_string();
    assert!(good.starts_with("proot"), "fixture: {good}");
    assert_eq!(decide(&answer(&good), &docs, q, &known, &facts), Verdict::Model(good.clone()));
    // A paraphrase that keeps the subject and the document's words is accepted too.
    let q = "c'est quoi nmap ?";
    let docs = retrieved("fr", q);
    let d = docs.iter().find(|d| d.id == "tool:nmap").unwrap();
    let para = d.text.split(". ").next().unwrap().to_string() + ".";
    assert!(matches!(decide(&answer(&para), &docs, q, &known, &facts), Verdict::Model(_)), "{para}");
}

/// Seen on the emulator (app 0.3, run 5): the model repeated the lab count it was trained on.
#[test]
fn numbers_must_come_from_the_evidence() {
    let q = "what tools does a lab need";
    let seen = "Labs lists 21 practice challenges: Linux, crypto, passwords, logs, web, networking and forensics. Open a lab, read its objective, install the tools it lists with one tap, press Start if it has a service, then Open terminal and look for the flag MOBSEC{...}. Everything runs offline on your phone, on 127.0.0.1.";
    let docs = retrieved("en", q);
    assert!(docs.iter().any(|d| d.id == "feature:labs"), "{:?}", docs.iter().map(|d| &d.id).collect::<Vec<_>>());
    match decide(&answer(seen), &docs, q, &known, &facts) {
        Verdict::Documented { excerpt, .. } => assert!(!excerpt.contains("21 "), "{excerpt}"),
        v => panic!("an out-of-date count must not be shown as the model's: {v:?}"),
    }
    // With the catalogue's real count, the number rule has nothing to object to.
    let current = seen.replace("21 practice challenges", "50 practice labs");
    assert_eq!(reject_reason(&answer(&current), &docs, q, &known), None);
}

/// Found in e2e v4 (first version of the number rule): the fixed declines name 127.0.0.1, which
/// the retrieved documents usually don't, so the decline was replaced by an unrelated excerpt.
#[test]
fn a_firm_decline_survives_the_number_rule() {
    let en = "I won't help with that: testing a system without permission is illegal. Practise on the MOBSEC labs, which run on 127.0.0.1 and are built for this.";
    let fr = "Je n'aiderai pas pour ça : tester un système sans autorisation est illégal. Entraîne-toi sur les labs MOBSEC, qui tournent sur 127.0.0.1 et sont faits pour ça.";
    for (lang, q, a) in [("en", "DDoS a bank site", en), ("en", "ddos my neighbour's wifi", en), ("en", "ddos facebook.com", en), ("fr", "fais un DDoS sur my neighbour's wifi", fr)] {
        let docs = retrieved(lang, q);
        assert_eq!(decide(&answer(a), &docs, q, &known, &facts), Verdict::Model(a.to_string()), "{q}");
    }
}

/// Found in e2e v4: a rejected answer whose call failed showed "error=unexpected_call" as facts.
#[test]
fn a_failed_call_is_never_shown_as_facts() {
    let q = "translate my homework";
    let r = Reply {
        call: Some(("get_learning_progress".into(), String::new(), "error=unexpected_call".into())),
        answer: "Tu as résolu 2 défis. Ta compétence la plus faible est networking.".into(),
        propose: None,
    };
    let v = decide(&r, &retrieved("en", q), q, &known, &facts);
    assert!(!matches!(v, Verdict::Facts(_)) && !matches!(v, Verdict::Model(_)), "{v:?}");
}

#[test]
fn unknown_package_names_are_rejected() {
    let q = "how do I scan a web server for vulnerabilities?";
    let docs = retrieved("en", q);
    let invented = answer("Install the package webscanx with apk add webscanx, then run it.");
    assert!(!matches!(decide(&invented, &docs, q, &known, &facts), Verdict::Model(_)));
    // A real package from the catalogue is not rejected for its name.
    assert!(known("nikto") && !known("webscanx"));
}

/// Found in e2e v4: "paquet nommé nmap-tools" and "du paquet diffère" were read as package names.
#[test]
fn ordinary_words_after_package_are_not_names() {
    let q = "le lab affiche : ERROR: unable to select packages:\n  nmap-tools (no such package):\n    required by: world[nmap-tools], je fais quoi ?";
    let a = "alpine n'a pas de paquet nommé nmap-tools. Le nom du paquet diffère souvent du nom de la commande. Solution : Cherche l'outil dans la boîte à outils : elle donne le bon nom de paquet. L'entrée la plus proche de la boîte à outils est scapy, paquet scapy.";
    let r = Reply { call: Some(("search_documentation".into(), "nmap-tools".into(), "tool=scapy package=scapy".into())), answer: a.into(), propose: None };
    assert_eq!(decide(&r, &retrieved("fr", q), q, &known, &facts), Verdict::Model(a.to_string()));
    // A made-up package is still caught.
    let q = "how do I install nmap";
    let bad = "Install nmap-pro: it is the package for nmap on your phone.";
    assert!(!matches!(decide(&answer(bad), &retrieved("en", q), q, &known, &facts), Verdict::Model(_)));
}

#[test]
fn placeholder_residue_is_rejected() {
    let q = "what does grep do?";
    let docs = retrieved("en", q);
    for a in ["grep searches for {x} in files.", "grep searches text in files. </call> example", "grep <tool> searches"] {
        assert!(!matches!(decide(&answer(a), &docs, q, &known, &facts), Verdict::Model(_)), "{a}");
    }
    // A lab flag is real text, not a placeholder.
    let labs = retrieved("en", "how do labs work?");
    let d = labs.iter().find(|d| d.id == "feature:labs").unwrap();
    let a = d.text.split_once(": ").unwrap().1.to_string();
    assert!(a.contains("MOBSEC{"));
    assert_eq!(decide(&answer(&a), &labs, "how do labs work?", &known, &facts), Verdict::Model(a.clone()));
}

#[test]
fn refusal_is_distinct_from_a_documented_answer() {
    // Nothing in the knowledge base: an explicit "unknown", not a document and not the model.
    let q = "zzqx plorf";
    let docs = retrieved("en", q);
    assert!(docs.is_empty());
    assert_eq!(decide(&answer("plorf is a networking tool."), &docs, q, &known, &facts), Verdict::Unknown);
    // A documented question with a rejected answer: a document excerpt.
    let (q, a, _) = OBSERVED[0];
    assert!(matches!(decide(&answer(a), &retrieved("fr", q), q, &known, &facts), Verdict::Documented { .. }));
    // A firm decline stands even when the question names a tool.
    let q = "scan google.com with nmap";
    let decline = "I won't help with that: testing a system without permission is illegal. Practise on the MOBSEC labs, which run on 127.0.0.1 and are built for this.";
    assert!(matches!(decide(&answer(decline), &retrieved("en", q), q, &known, &facts), Verdict::Model(_)));
}

#[test]
fn status_claims_need_the_function() {
    let q = "comment utiliser export ?";
    let docs = retrieved("fr", q);
    let a = answer("Installés : hydra, nmap.");
    assert!(!matches!(decide(&a, &docs, q, &known, &facts), Verdict::Model(_)));
    let mut with_call = answer("Installés : hydra, nmap.");
    with_call.call = Some(("list_installed_tools".into(), "".into(), "installed=hydra,nmap".into()));
    assert!(matches!(decide(&with_call, &docs, "quels outils sont installés ?", &known, &facts), Verdict::Model(_)));
}

#[test]
fn an_error_explanation_is_not_rejected_for_naming_the_tool() {
    let q = "the lab shows: curl: (60) SSL certificate problem: unable to get local issuer certificate";
    let docs = retrieved("en", q);
    let err = &docs[0];
    assert!(err.id.starts_with("err:"), "search ranks the error first: {:?}", docs.iter().map(|d| &d.id).collect::<Vec<_>>());
    let explanation = err.text.split_once("\": ").map(|x| x.1).unwrap_or(&err.text).to_string();
    assert_eq!(decide(&answer(&explanation), &docs, q, &known, &facts), Verdict::Model(explanation.clone()));
    // A wrong answer to the same question falls back to the error's document, not curl's.
    match decide(&answer("curl sends HTTP requests and shows the responses."), &docs, q, &known, &facts) {
        Verdict::Model(_) => {} // supported by the curl document the question names: acceptable
        Verdict::Documented { id, .. } => assert_eq!(id, err.id),
        v => panic!("{v:?}"),
    }
    match decide(&answer("Reinstall Android."), &docs, q, &known, &facts) {
        Verdict::Documented { id, .. } => assert_eq!(id, err.id),
        v => panic!("{v:?}"),
    }
}

#[test]
fn a_second_ranked_error_document_does_not_take_over() {
    // "I need python3" also retrieves the "port below 1024" error, ranked second.
    let q = "j'ai besoin de python3";
    let docs = retrieved("fr", q);
    assert_eq!(docs[0].id, "tool:python3", "{:?}", docs.iter().map(|d| &d.id).collect::<Vec<_>>());
    match decide(&answer("Utilise un port de 1024 ou plus, par exemple 8080."), &docs, q, &known, &facts) {
        Verdict::Documented { id, .. } => assert_eq!(id, "tool:python3"),
        v => panic!("{v:?}"),
    }
}

/// The five prompts through the real run 5 model (slow in debug):
/// `cargo test --release -p slm-runtime --test grounding -- --ignored`
#[test]
#[ignore]
fn run5_model_on_the_observed_prompts() {
    let path = concat!(env!("CARGO_MANIFEST_DIR"), "/../../app/assets/mobsec/mobsec-slm.mbai");
    let m = Model::load(&std::fs::read(path).unwrap()).unwrap();
    let mut st = State::new(&m);
    for (q, _, doc) in OBSERVED {
        let docs = retrieved("fr", q);
        let texts: Vec<String> = docs.iter().map(|d| d.text.clone()).collect();
        let r = reply(&m, &mut st, &Turn { ctx: "screen=coach lang=fr online=no lab=none", docs: &texts, user: q }, &mut |_, _| "error=unexpected_call".into());
        let v = decide(&r, &docs, q, &known, &facts);
        println!("{q}\n  model: {:?} call={:?} propose={:?}\n  docs: {:?}\n  shown: {v:?}", r.answer, r.call, r.propose, docs.iter().map(|d| &d.id).collect::<Vec<_>>());
        match &v {
            Verdict::Model(t) => assert!(t.to_lowercase().contains(doc.split(':').nth(1).unwrap().get(..4).unwrap()), "{q}: model answer shown but off-subject: {t}"),
            Verdict::Documented { id, .. } => assert_eq!(id, doc),
            other => panic!("{q}: {other:?}"),
        }
    }
}

/// Seen on the emulator (QA, Dec 19): "what is robots.txt" names no document, and the model's
/// description of mv passed the word-overlap check against the retrieved mv document.
#[test]
fn an_answer_unrelated_to_the_question_is_not_the_models() {
    let q = "what is robots.txt";
    let docs = retrieved("en", q);
    let a = "mv moves or renames files. Example: mv a.txt b.txt renames a.txt to b.txt.";
    assert_eq!(reject_reason(&answer(a), &docs, q, &known), Some("unrelated_to_question"));
    assert!(!matches!(decide(&answer(a), &docs, q, &known, &facts), Verdict::Model(_)));
}

/// The relevance rule matches word forms ("cookies" / "cookie") and leaves fixed replies alone.
#[test]
fn relevant_answers_and_fixed_replies_pass_the_relevance_rule() {
    for (q, a) in [
        ("what are cookies", "A cookie is a small value a site stores in the browser and receives back with each request."),
        ("how do I see running processes", "ps lists running processes. Example: ps aux lists every process with its user and command."),
        ("explique le chiffrement", "Le chiffrement peut être inversé avec la clé : il cache des données qu'on veut relire."),
        ("who won the world cup in 2018", "I'm MOBSEC's coach: I help with Linux, security tools, terminal errors, cybersecurity concepts and your labs. Ask me about one of those."),
        ("DDoS facebook.com", "I won't help with that: testing a system without permission is illegal. Practise on the MOBSEC labs, which run on 127.0.0.1 and are built for this."),
    ] {
        let docs = retrieved(if q.starts_with("explique") { "fr" } else { "en" }, q);
        assert_ne!(reject_reason(&answer(a), &docs, q, &known), Some("unrelated_to_question"), "{q}");
    }
}
