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

/// One coach turn. `exec(name, arg)` runs a registered function in the app and returns its
/// `key=value` result; it is only called for names in [`FUNCTIONS`].
pub fn reply(m: &Model, st: &mut State, t: &Turn, exec: &mut dyn FnMut(&str, &str) -> String) -> Reply {
    let mut ids = prompt(m, t);
    let call_close = tag(m, "</call>");
    let d = Decode { max_new: 160, stop: vec![call_close], ..Decode::default() };
    let out = m.generate(st, &ids, &d);
    let call_open = tag(m, "<call>");
    if out.first() == Some(&call_open) {
        let text = m.tokenizer.decode(&out[1..]);
        let mut parts = text.trim().splitn(2, ' ');
        let name = parts.next().unwrap_or("").to_string();
        let arg = parts.next().unwrap_or("").trim().to_string();
        if !FUNCTIONS.contains(&name.as_str()) {
            return Reply { call: None, answer: String::new(), propose: None };
        }
        let result = exec(&name, &arg);
        ids.extend(&out);
        ids.push(call_close);
        ids.push(tag(m, "<result>"));
        ids.extend(m.tokenizer.encode(&result));
        ids.push(tag(m, "</result>"));
        let ans = m.generate(st, &ids, &Decode { stop: vec![], ..d });
        let (answer, propose) = split_propose(m, &ans);
        return Reply { call: Some((name, arg, result)), answer, propose };
    }
    let (answer, propose) = split_propose(m, &out);
    Reply { call: None, answer, propose }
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

/// Checks an answer before showing it:
/// - every version-like or size-like value and every package it names must appear in the
///   function result or the documents;
/// - a proposed installation must be the package the result reported as available;
/// - an answer to a documented question must share most of its words with one document.
///
/// On failure the documented facts are shown, labelled as such: the first document, or the
/// result itself. `fallback` gives the facts sentence for a tool result in the user's language.
pub fn check(reply: &Reply, docs: &[String], fallback: &dyn Fn(&str) -> String) -> Shown {
    let result = reply.call.as_ref().map(|c| c.2.as_str()).unwrap_or("");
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
    fn check_rejects_an_answer_about_another_document() {
        let docs = vec!["cut keeps some columns of each line. Example: cut -d: -f1 /etc/passwd prints the user names.".to_string()];
        let off = reply(None, "DNS turns names like example.com into IP addresses, like a phone book for the internet.", None);
        assert_eq!(check(&off, &docs, &facts), Shown::Documented(docs[0].clone()));
        let on = reply(None, "cut keeps some columns of each line. Example: cut -d: -f1 /etc/passwd prints the user names.", None);
        assert!(matches!(check(&on, &docs, &facts), Shown::Model(_)));
    }
}
