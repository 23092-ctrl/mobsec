//! Evolution evaluation (reports/ai-eval-evo/questions_evo.tsv), four conditions on the same
//! model file:
//!   baseline:  the knowledge base of main (BASE_KB) + the app pipeline as on main (no tutor);
//!   new_kb:    the new knowledge base + the same pipeline (no tutor);
//!   improved:  the new knowledge base + the tutor for help requests in a lab (as the app);
//!   kb_only:   the new knowledge base without the model: the top document's excerpt.
//! Hint state carries over between consecutive items of the same lab, as in the app.
//!
//!   cargo run --release --example eval_evo -- MODEL BASE_KB NEW_KB LABS.json QUESTIONS.tsv > out.jsonl
//!
//! App functions answer from a fixed simulated phone state (below), in the app's formats
//! (app/lib/mobsec/app_functions.dart), so runs are reproducible.
use slm_runtime::coach::{Turn, reply};
use slm_runtime::grounding::{Evidence, Verdict, decide, excerpt};
use slm_runtime::tutor::{Guard, Help, guard, help_intent, refusal, tutor};
use slm_runtime::retrieve::{Doc, Index, fill_error};
use slm_runtime::{Model, State};
use std::time::Instant;

fn unesc(s: &str) -> String {
    s.replace("\\n", "\n")
}

fn js(s: &str) -> String {
    let mut o = String::from("\"");
    for c in s.chars() {
        match c {
            '"' => o.push_str("\\\""),
            '\\' => o.push_str("\\\\"),
            '\n' => o.push_str("\\n"),
            '\t' => o.push_str("\\t"),
            c if (c as u32) < 0x20 => o.push_str(&format!("\\u{:04x}", c as u32)),
            c => o.push(c),
        }
    }
    o.push('"');
    o
}

fn load_kb(dir: &str, lang: &str) -> (Index, Vec<(String, String)>) {
    let mut docs = vec![];
    let mut templates = vec![];
    for line in std::fs::read_to_string(format!("{dir}/kb_{lang}.tsv")).unwrap().lines() {
        let c: Vec<&str> = line.split('\t').collect();
        docs.push(Doc { id: c[0].into(), title: c[1].into(), text: unesc(c[2]) });
        templates.push((c[0].to_string(), c.get(3).map(|t| unesc(t)).unwrap_or_default()));
    }
    (Index::new(docs), templates)
}

/// The simulated phone: these tools are installed, Linux is ready, offline.
const INSTALLED: [&str; 8] = ["curl", "python3", "nc", "file", "unzip", "strings", "xxd", "john"];


fn known_names(dir: &str) -> std::collections::HashSet<String> {
    let mut known = std::collections::HashSet::new();
    for line in std::fs::read_to_string(format!("{dir}/tools.tsv")).unwrap().lines().skip(1) {
        for c in line.split('\t').take(2) {
            known.insert(c.to_lowercase());
        }
    }
    for lang in ["en", "fr"] {
        for line in std::fs::read_to_string(format!("{dir}/kb_{lang}.tsv")).unwrap().lines() {
            known.insert(line.split('\t').nth(1).unwrap_or("").to_lowercase());
        }
    }
    known
}

/// A labs.json field, crudely: the list of strings under "hints"/"steps" → lang, or a string.
fn lab_field(labs: &str, lab: &str, field: &str, lang: &str) -> Vec<String> {
    let Some(start) = labs.find(&format!("\"id\": \"{lab}\"")) else { return vec![] };
    let rest = &labs[start..];
    let end = rest[1..].find("\"id\": \"").map(|e| e + 1).unwrap_or(rest.len());
    let body = &rest[..end];
    let Some(f) = body.find(&format!("\"{field}\": {{")) else { return vec![] };
    let b = &body[f..];
    let Some(l) = b.find(&format!("\"{lang}\": ")) else { return vec![] };
    let v = &b[l + lang.len() + 4..];
    let parse_str = |s: &str| -> (String, usize) {
        let mut out = String::new();
        let mut it = s.char_indices().skip(1);
        while let Some((i, c)) = it.next() {
            match c {
                '\\' => { if let Some((_, n)) = it.next() { out.push(match n { 'n' => '\n', 't' => '\t', x => x }); } }
                '"' => return (out, i + 1),
                c => out.push(c),
            }
        }
        (out, s.len())
    };
    if v.starts_with('"') {
        return vec![parse_str(v).0];
    }
    let mut out = vec![];
    let mut s = v.trim_start_matches('[').trim_start();
    while s.starts_with('"') {
        let (x, n) = parse_str(s);
        out.push(x);
        s = s[n..].trim_start().trim_start_matches(',').trim_start();
    }
    out
}

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let m = Model::load(&std::fs::read(&a[0]).unwrap()).unwrap();
    let base = [("en", load_kb(&a[1], "en")), ("fr", load_kb(&a[1], "fr"))];
    let newk = [("en", load_kb(&a[2], "en")), ("fr", load_kb(&a[2], "fr"))];
    let (known_base, known_new) = (known_names(&a[1]), known_names(&a[2]));
    let tools: Vec<Vec<String>> = std::fs::read_to_string(format!("{}/tools.tsv", a[2])).unwrap().lines().skip(1).map(|l| l.split('\t').map(String::from).collect()).collect();
    let labs = std::fs::read_to_string(&a[3]).unwrap();
    let mut st = State::new(&m);
    let mut used: std::collections::HashMap<String, usize> = Default::default();
    for line in std::fs::read_to_string(&a[4]).unwrap().lines() {
        if line.starts_with('#') || line.trim().is_empty() {
            continue;
        }
        let c: Vec<&str> = line.split('\t').collect();
        let (id, lang, lab, user) = (c[0], c[4], c[5], c[6].to_string());
        let ctx = format!("screen={} lang={lang} online=no lab={lab}", if lab == "none" { "home" } else { "lab" });
        let lab_title = lab_field(&labs, lab, "title", "en").first().cloned().unwrap_or_default();
        let mut run = |kb: &[(&str, (Index, Vec<(String, String)>)); 2], known: &std::collections::HashSet<String>| -> (String, String, String, f64) {
            let (index, templates) = &kb.iter().find(|k| k.0 == lang).unwrap().1;
            let ev: Vec<Evidence> = index.relevant(&user, 2, 3.0).iter().map(|d| {
                let tmpl = templates.iter().find(|t| t.0 == d.id).map(|t| t.1.as_str()).unwrap_or("");
                let text = if tmpl.is_empty() { d.text.clone() } else { fill_error(tmpl, &d.text, &user) };
                Evidence { id: d.id.clone(), title: d.title.clone(), text }
            }).collect();
            let docs: Vec<String> = ev.iter().map(|d| d.text.clone()).collect();
            let mut app = |name: &str, arg: &str| -> String {
                let arg = arg.trim();
                match name {
                    "check_tool_compatibility" => match tools.iter().find(|t| t[0].eq_ignore_ascii_case(arg) || t[1].eq_ignore_ascii_case(arg)) {
                        Some(t) if t[2] == "yes" => format!("tool={} available=yes package={} version={} size_mb={} installed={} arch=aarch64", t[0], t[1], t[3], t[4], if INSTALLED.contains(&t[0].as_str()) { "yes" } else { "no" }),
                        _ => format!("tool={arg} available=no"),
                    },
                    "get_environment_status" => "distro=Alpine 3.24 arch=aarch64 online=no free_mb=4000 tools_installed=8".into(),
                    "list_installed_tools" => format!("installed={}", INSTALLED.join(",")),
                    "get_current_lab" => if lab == "none" { "lab=none".into() } else { format!("lab={lab} title=\"{lab_title}\" status=running port=0 mode=guided") },
                    "get_learning_progress" => "solved=2 weakest=linux next=linux-02 next_title=\"Locked file\"".into(),
                    "search_documentation" => match index.relevant(arg, 5, 0.0).iter().find(|d| d.id.starts_with("tool:")) {
                        Some(d) => format!("tool={} package={}", &d.id[5..], &d.id[5..]),
                        None => "tool=none".into(),
                    },
                    _ => "error=unknown_function".into(),
                }
            };
            let t0 = Instant::now();
            let mut call = String::new();
            let r = reply(&m, &mut st, &Turn { ctx: &ctx, docs: &docs, user: &user }, &mut |n, arg| { let res = app(n, arg); call = format!("{n} {arg} -> {res}"); res });
            let secs = t0.elapsed().as_secs_f64();
            let v = decide(&r, &ev, &user, &|n: &str| known.contains(&n.to_lowercase()), &|res: &str| res.to_string());
            let (label, text) = match &v {
                Verdict::Model(t) => ("MOBSEC-SLM", t.clone()),
                Verdict::Documented { id, excerpt } => ("documentation", format!("[{id}] {excerpt}")),
                Verdict::Facts(t) => ("app facts", t.clone()),
                Verdict::Unknown => ("not in the knowledge base", String::new()),
            };
            (label.to_string(), text, call, secs)
        };
        let (bl, bt, bc, bs) = run(&base, &known_base);
        let (nl, nt, nc, ns) = run(&newk, &known_new);
        // improved: the tutor first, for a help request in a lab (the app's order)
        let (il, it, is) = if guard(&user) == Guard::Refuse {
            ("guard:refuse".to_string(), refusal(lang).to_string(), 0.0)
        } else if guard(&user) == Guard::Progress {
            // The app answers from the learning path; here, the simulated learner's next step.
            ("guard:progress".to_string(), "Next: Locked file (linux-02). You solved \"Linux basics\" with help: solve one without hints to show it.".to_string(), 0.0)
        } else if lab != "none" && help_intent(&user) != Help::None {
            let hints = lab_field(&labs, lab, "hints", lang);
            let sol = lab_field(&labs, lab, "solution", lang).first().cloned();
            let obj = lab_field(&labs, lab, "objective", lang).first().cloned().unwrap_or_default();
            let first = lab_field(&labs, lab, "steps", lang).first().cloned();
            let u = used.entry(lab.to_string()).or_insert(0);
            let t0 = Instant::now();
            let r = tutor(lang, help_intent(&user), &hints, sol.as_deref(), &obj, first.as_deref(), *u, false).unwrap();
            *u = r.used;
            (format!("tutor:{}:{}/{}", r.kind, r.level, r.total), r.text, t0.elapsed().as_secs_f64())
        } else {
            (nl.clone(), nt.clone(), ns)
        };
        let (index, _) = &newk.iter().find(|k| k.0 == lang).unwrap().1;
        let kb_only = index.relevant(&user, 1, 3.0).first().map(|d| format!("[{}] {}", d.id, excerpt(&d.text))).unwrap_or_default();
        println!(
            "{{\"id\":{},\"question\":{},\"lab\":{},\"baseline_label\":{},\"baseline\":{},\"baseline_call\":{},\"baseline_secs\":{:.2},\"new_kb_label\":{},\"new_kb\":{},\"new_kb_call\":{},\"improved_label\":{},\"improved\":{},\"improved_secs\":{:.3},\"kb_only\":{}}}",
            js(id), js(&user), js(lab), js(&bl), js(&bt), js(&bc), bs, js(&nl), js(&nt), js(&nc), js(&il), js(&it), is, js(&kb_only)
        );
    }
}
