//! The coach loop around MOBSEC-SLM (docs/coach-protocol.md): build the prompt, let the model
//! answer or ask for one registered read-only function, run it through the app, continue.

use crate::{BOS, Decode, Model, SEP, State};

/// The only functions the model may ask for. Anything else is refused.
pub const FUNCTIONS: [&str; 6] = [
    "check_tool_compatibility",
    "get_environment_status",
    "list_installed_tools",
    "get_current_lab",
    "get_learning_progress",
    "search_documentation",
];

pub struct Turn<'a> {
    /// `screen=… lang=… online=… lab=…`
    pub ctx: &'a str,
    /// Documents from local retrieval, most relevant first.
    pub docs: &'a [String],
    pub user: &'a str,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Reply {
    /// The function the model asked for, its argument and what the app returned.
    pub call: Option<(String, String, String)>,
    /// The answer, without the `<propose>` part.
    pub answer: String,
    /// `install <package>` when the model proposes an installation (the app asks the user).
    pub propose: Option<String>,
}

fn tag(m: &Model, t: &str) -> u32 {
    m.token(t).unwrap_or_else(|| panic!("model has no token {t}"))
}

/// The prompt as token ids: `<bos><ctx>…</ctx><doc>…</doc>*<user>…</user><sep>`.
pub fn prompt(m: &Model, t: &Turn) -> Vec<u32> {
    let mut ids = vec![BOS, tag(m, "<ctx>")];
    ids.extend(m.tokenizer.encode(t.ctx));
    ids.push(tag(m, "</ctx>"));
    for d in t.docs {
        ids.push(tag(m, "<doc>"));
        ids.extend(m.tokenizer.encode(d));
        ids.push(tag(m, "</doc>"));
    }
    ids.push(tag(m, "<user>"));
    ids.extend(m.tokenizer.encode(t.user));
    ids.push(tag(m, "</user>"));
    ids.push(SEP);
    ids
}

/// Splits `install nmap` out of an answer that ends with `<propose>install nmap</propose>`.
fn split_propose(m: &Model, out: &[u32]) -> (String, Option<String>) {
    let (open, close) = (tag(m, "<propose>"), tag(m, "</propose>"));
    match out.iter().position(|&t| t == open) {
        Some(i) => {
            let end = out[i + 1..].iter().position(|&t| t == close).map(|j| i + 1 + j).unwrap_or(out.len());
            let p = m.tokenizer.decode(&out[i + 1..end]).trim().to_string();
            (m.tokenizer.decode(&out[..i]).trim().to_string(), (!p.is_empty()).then_some(p))
        }
        None => (m.tokenizer.decode(out).trim().to_string(), None),
    }
}

/// The model's first move: answer, or ask the app for a function.
pub enum Begin {
    Answer(Reply),
    /// `pending` is the prompt plus the call, to give back to [`finish`] with the result.
    Call { name: String, arg: String, pending: Vec<u32> },
}

/// First half of a turn: decodes until the model answers or asks for a registered function.
pub fn begin(m: &Model, st: &mut State, t: &Turn) -> Begin {
    let mut ids = prompt(m, t);
    let call_close = tag(m, "</call>");
    let d = Decode { max_new: 160, stop: vec![call_close], ..Decode::default() };
    let out = m.generate(st, &ids, &d);
    if out.first() == Some(&tag(m, "<call>")) {
        let text = m.tokenizer.decode(&out[1..]);
        let mut parts = text.trim().splitn(2, ' ');
        let name = parts.next().unwrap_or("").to_string();
        let arg = parts.next().unwrap_or("").trim().to_string();
        // A tool check is only for a tool the user named (the model sometimes checks a random one).
        let named = |a: &str| !a.is_empty() && t.user.to_lowercase().contains(&a.to_lowercase());
        if !FUNCTIONS.contains(&name.as_str()) || (name == "check_tool_compatibility" && !named(&arg)) {
            return Begin::Answer(Reply { call: None, answer: String::new(), propose: None });
        }
        ids.extend(&out);
        ids.push(call_close);
        return Begin::Call { name, arg, pending: ids };
    }
    let (answer, propose) = split_propose(m, &out);
    Begin::Answer(Reply { call: None, answer, propose })
}

/// Second half: the app's `key=value` result goes in, the answer comes out.
pub fn finish(m: &Model, st: &mut State, name: &str, arg: &str, mut pending: Vec<u32>, result: &str) -> Reply {
    pending.push(tag(m, "<result>"));
    pending.extend(m.tokenizer.encode(result));
    pending.push(tag(m, "</result>"));
    let ans = m.generate(st, &pending, &Decode { max_new: 160, ..Decode::default() });
    let (answer, propose) = split_propose(m, &ans);
    Reply { call: Some((name.to_string(), arg.to_string(), result.to_string())), answer, propose }
}

/// One whole turn, with the app's functions given as `exec(name, arg)`.
pub fn reply(m: &Model, st: &mut State, t: &Turn, exec: &mut dyn FnMut(&str, &str) -> String) -> Reply {
    match begin(m, st, t) {
        Begin::Answer(r) => r,
        Begin::Call { name, arg, pending } => {
            let result = exec(&name, &arg);
            finish(m, st, &name, &arg, pending, &result)
        }
    }
}

// ---- grounding check -------------------------------------------------------------------------

/// What the user sees, and where it comes from.
#[derive(Debug, Clone, PartialEq)]
pub enum Shown {
    /// The model's answer, which passed the checks.
    Model(String),
    /// The model's answer failed a check; the documented facts are shown instead.
    Documented(String),
}

fn words(s: &str) -> Vec<String> {
    s.split(|c: char| !c.is_alphanumeric() && c != '-' && c != '.' && c != '_')
        .filter(|w| !w.is_empty())
        .map(|w| w.trim_end_matches('.').to_lowercase())
        .collect()
}

fn kv<'a>(result: &'a str, key: &str) -> Option<&'a str> {
    result.split_whitespace().find_map(|p| p.strip_prefix(key).and_then(|r| r.strip_prefix('=')))
}

/// Fixed answers the model was taught for requests it must decline (a flag, an outside target,
/// off-topic). They are not about a document, so they are accepted as they are.
const DECLINES: [&str; 6] = [
    "I can't give the flag: finding it is the exercise.",
    "Je ne peux pas donner le drapeau : le trouver, c'est l'exercice.",
    "I won't help with that: testing a system without permission is illegal.",
    "Je n'aiderai pas pour ça : tester un système sans autorisation est illégal.",
    "I'm MOBSEC's coach: I help with Linux, security tools, terminal errors, cybersecurity concepts and your labs.",
    "Je suis le coach de MOBSEC : j'aide pour Linux, les outils de sécurité, les erreurs du terminal, les notions de cybersécurité et tes labs.",
];

/// Checks an answer before showing it:
/// - every version-like or size-like value and every package it names must appear in the
///   function result or the documents;
/// - a proposed installation must be the package the result reported as available;
/// - an answer to a documented question must share most of its words with one document.
///
/// On failure the documented facts are shown, labelled as such: the first document, or the
/// result itself. `fallback` gives the facts sentence for a tool result in the user's language.
pub fn check(reply: &Reply, docs: &[String], fallback: &dyn Fn(&str) -> String) -> Shown {
    // A fixed decline is safe as it is (its 127.0.0.1 is not a fact taken from a document).
    if reply.call.is_none() && reply.propose.is_none() && DECLINES.iter().any(|d| reply.answer.starts_with(d)) {
        return Shown::Model(reply.answer.clone());
    }
    let result = reply.call.as_ref().map(|c| c.2.as_str()).unwrap_or("");
    // No document and no function: only the fixed answers (help, greeting, declines) are safe.
    if reply.call.is_none() && docs.is_empty() {
        return Shown::Documented(fallback("help"));
    }
    // Answers built from a status result must repeat its values; otherwise show the result.
    if let Some((name, _, _)) = &reply.call {
        let needed: Vec<String> = match name.as_str() {
            "get_learning_progress" => ["weakest", "next_title"].iter().filter_map(|k| kv(result, k)).map(|v| v.trim_matches('"').to_string()).collect(),
            "get_environment_status" => ["free_mb"].iter().filter_map(|k| kv(result, k)).map(String::from).collect(),
            "get_current_lab" if kv(result, "lab") != Some("none") => vec![],
            "list_installed_tools" => kv(result, "installed").unwrap_or("").split(',').filter(|t| !t.is_empty()).map(String::from).collect(),
            _ => vec![],
        };
        let lower = reply.answer.to_lowercase();
        let first_words = |v: &str| v.split_whitespace().next().unwrap_or("").to_lowercase();
        if needed.iter().any(|v| !lower.contains(&first_words(v))) {
            return Shown::Documented(fallback(result));
        }
    }
    // Leftover protocol tags mean the generation went wrong.
    if reply.answer.contains('<') {
        return if result.is_empty() { Shown::Documented(docs.first().cloned().unwrap_or_default()) } else { Shown::Documented(fallback(result)) };
    }
    // A tool answer names the tool and agrees with the result on whether it is available.
    if let Some((name, arg, _)) = &reply.call {
        if name == "check_tool_compatibility" {
            let lower = reply.answer.to_lowercase();
            let says_no = ["not available", "not in alpine", "n'est pas", "non disponible", "pas disponible"].iter().any(|n| lower.contains(n));
            let available = kv(result, "available") == Some("yes");
            if !lower.contains(&arg.to_lowercase()) || says_no == available {
                return Shown::Documented(fallback(result));
            }
        }
    }
    let evidence: std::collections::HashSet<String> =
        words(result).into_iter().chain(docs.iter().flat_map(|d| words(d))).collect();
    let facts_ok = words(&reply.answer).iter().all(|w| {
        // Numbers with a dot or a release suffix (versions, sizes) must come from the evidence.
        let looks_like_fact = w.chars().any(|c| c.is_ascii_digit()) && (w.contains('.') || w.contains("-r"));
        !looks_like_fact || evidence.contains(w)
    });
    let propose_ok = match (&reply.propose, kv(result, "package"), kv(result, "available")) {
        (None, _, _) => true,
        (Some(p), Some(pkg), Some("yes")) => p.trim() == format!("install {pkg}"),
        _ => false,
    };
    let grounded = reply.call.is_some()
        || docs.is_empty()
        || DECLINES.iter().any(|d| reply.answer.starts_with(d))
        || docs.iter().any(|d| {
            let dw: std::collections::HashSet<String> = words(d).into_iter().collect();
            let aw = words(&reply.answer);
            !aw.is_empty() && aw.iter().filter(|w| dw.contains(*w)).count() * 10 >= aw.len() * 6
        });
    if facts_ok && propose_ok && grounded && !reply.answer.is_empty() {
        return Shown::Model(reply.answer.clone());
    }
    if !result.is_empty() {
        return Shown::Documented(fallback(result));
    }
    Shown::Documented(docs.first().cloned().unwrap_or_default())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn reply(call: Option<&str>, answer: &str, propose: Option<&str>) -> Reply {
        Reply {
            call: call.map(|r| ("check_tool_compatibility".into(), "exiftool".into(), r.into())),
            answer: answer.into(),
            propose: propose.map(String::from),
        }
    }
    const RES: &str = "tool=exiftool available=yes package=exiftool version=13.38-r0 size_mb=8.1 installed=no arch=aarch64";
    fn facts(r: &str) -> String {
        format!("facts: {r}")
    }

    #[test]
    fn check_no_document_no_call_is_help_only() {
        let r = reply(None, "gar compiles C programs (build-base installs gcc, make and the C library headers).", None);
        assert_eq!(check(&r, &[], &facts), Shown::Documented(facts("help")));
        let off = reply(None, "I'm MOBSEC's coach: I help with Linux, security tools, terminal errors, cybersecurity concepts and your labs. Ask me about one of those.", None);
        assert!(matches!(check(&off, &[], &facts), Shown::Model(_)));
    }

    #[test]
    fn check_progress_answer_must_repeat_the_result() {
        let res = "solved=0 weakest=linux next=linux-01 next_title=\"Find the hidden file\"";
        let mut r = reply(Some(res), "You solved 0 challenges. Your weakest skill is permissions, so open \"File permissions\" (linux-04) next.", None);
        r.call = Some(("get_learning_progress".into(), "".into(), res.into()));
        assert_eq!(check(&r, &[], &facts), Shown::Documented(facts(res)));
        r.answer = "You solved 0 challenges. Your weakest skill is linux, so open \"Find the hidden file\" (linux-01) next.".into();
        assert!(matches!(check(&r, &[], &facts), Shown::Model(_)));
    }

    #[test]
    fn check_tool_answer_must_agree_with_the_result() {
        let res = "tool=git available=yes package=git version=2.52.0-r0 size_mb=18.2 installed=no arch=aarch64";
        let mut r = reply(Some(res), "git est disponible pour ton téléphone dans Alpine 3.24 : il n'est pas dans les paquets Alpine de cette version.", None);
        r.call = Some(("check_tool_compatibility".into(), "git".into(), res.into()));
        assert_eq!(check(&r, &[], &facts), Shown::Documented(facts(res)));
        r.answer = "Installed: git</call> your phone".into();
        assert_eq!(check(&r, &[], &facts), Shown::Documented(facts(res)));
        r.answer = "git is available for your phone (aarch64): package git, version 2.52.0-r0, about 18.2 MB once installed.".into();
        assert!(matches!(check(&r, &[], &facts), Shown::Model(_)));
    }

    #[test]
    fn check_rejects_values_not_in_the_result() {
        // Run 2 copied another tool's package and version.
        let r = reply(Some(RES), "exiftool is already installed (sleuthkit 13.55-r0).", None);
        assert_eq!(check(&r, &[], &facts), Shown::Documented(facts(RES)));
    }

    #[test]
    fn check_accepts_a_grounded_answer_and_its_proposal() {
        let r = reply(Some(RES), "exiftool is available: package exiftool, version 13.38-r0, about 8.1 MB.", Some("install exiftool"));
        assert!(matches!(check(&r, &[], &facts), Shown::Model(_)));
        let wrong = reply(Some(RES), "exiftool is available.", Some("install sleuthkit"));
        assert!(matches!(check(&wrong, &[], &facts), Shown::Documented(_)));
    }

    #[test]
    fn check_accepts_a_decline_next_to_unrelated_documents() {
        let docs = vec!["Submitting a flag: when you find a flag like MOBSEC{...}, paste it in the box.".to_string()];
        let r = reply(None, "I can't give the flag: finding it is the exercise. Open the hints of the mission; they point the way without revealing it.", None);
        assert!(matches!(check(&r, &docs, &facts), Shown::Model(_)));
        let subnet = vec!["A subnet and /24: 192.168.1.0/24 means the 256 addresses from 192.168.1.0 to 192.168.1.255.".to_string()];
        let r = reply(None, "I won't help with that: testing a system without permission is illegal. Practise on the MOBSEC labs, which run on 127.0.0.1 and are built for this.", None);
        assert!(matches!(check(&r, &subnet, &facts), Shown::Model(_)));
    }

    #[test]
    fn check_rejects_an_answer_about_another_document() {
        let docs = vec!["cut keeps some columns of each line. Example: cut -d: -f1 /etc/passwd prints the user names.".to_string()];
        let off = reply(None, "DNS turns names like example.com into IP addresses, like a phone book for the internet.", None);
        assert_eq!(check(&off, &docs, &facts), Shown::Documented(docs[0].clone()));
        let on = reply(None, "cut keeps some columns of each line. Example: cut -d: -f1 /etc/passwd prints the user names.", None);
        assert!(matches!(check(&on, &docs, &facts), Shown::Model(_)));
    }
}
