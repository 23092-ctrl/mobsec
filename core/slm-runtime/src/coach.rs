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
