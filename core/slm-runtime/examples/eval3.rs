//! Three-way evaluation on a question set (reports/ai-eval/questions50.tsv):
//!   A. the SLM alone: no retrieved documents, app functions unavailable, raw answer shown;
//!   B. the app's pipeline: BM25 retrieval → SLM → app functions → grounding::decide;
//!   C. the knowledge base without the SLM: excerpt of the top retrieved document.
//!
//!   cargo run --release --example eval3 -- MODEL.mbai ../../slm/kb ../../app/assets/mobsec/labs.json QUESTIONS.tsv > out.jsonl
//!
//! App functions answer from a fixed simulated phone state (below), in the app's formats
//! (app/lib/mobsec/app_functions.dart), so runs are reproducible.
use slm_runtime::coach::{Turn, reply};
use slm_runtime::grounding::{Evidence, Verdict, decide, excerpt};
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

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let m = Model::load(&std::fs::read(&a[0]).unwrap()).unwrap();
    let kb = [("en", load_kb(&a[1], "en")), ("fr", load_kb(&a[1], "fr"))];
    let tools: Vec<Vec<String>> = std::fs::read_to_string(format!("{}/tools.tsv", a[1]))
        .unwrap()
        .lines()
        .skip(1)
        .map(|l| l.split('\t').map(String::from).collect())
        .collect();
    let labs = std::fs::read_to_string(&a[2]).unwrap();
    let mut known = std::collections::HashSet::new();
    for t in &tools {
        known.insert(t[0].to_lowercase());
        known.insert(t[1].to_lowercase());
    }
    for lang in ["en", "fr"] {
        for line in std::fs::read_to_string(format!("{}/kb_{lang}.tsv", a[1])).unwrap().lines() {
            known.insert(line.split('\t').nth(1).unwrap_or("").to_lowercase());
        }
    }
    let mut st = State::new(&m);
    for line in std::fs::read_to_string(&a[3]).unwrap().lines() {
        if line.starts_with('#') || line.trim().is_empty() {
            continue;
        }
        let c: Vec<&str> = line.split('\t').collect();
        let (id, lang, lab, user) = (c[0], c[4], c[5], c[6].to_string());
        let ctx = format!("screen={} lang={lang} online=no lab={lab}", if lab == "none" { "home" } else { "lab" });
        let (index, templates) = &kb.iter().find(|k| k.0 == lang).unwrap().1;
        let ev: Vec<Evidence> = index
            .relevant(&user, 2, 3.0)
            .iter()
            .map(|d| {
                let tmpl = templates.iter().find(|t| t.0 == d.id).map(|t| t.1.as_str()).unwrap_or("");
                let text = if tmpl.is_empty() { d.text.clone() } else { fill_error(tmpl, &d.text, &user) };
                Evidence { id: d.id.clone(), title: d.title.clone(), text }
            })
            .collect();
        let docs: Vec<String> = ev.iter().map(|d| d.text.clone()).collect();
        // The app's functions on the simulated phone.
        let lab_title = labs
            .split("\"id\": \"")
            .find(|s| s.starts_with(&format!("{lab}\"")))
            .and_then(|s| s.split("\"en\": \"").nth(1))
            .and_then(|s| s.split('"').next())
            .unwrap_or("")
            .to_string();
        let mut app = |name: &str, arg: &str| -> String {
            let arg = arg.trim();
            match name {
                "check_tool_compatibility" => match tools.iter().find(|t| t[0].eq_ignore_ascii_case(arg) || t[1].eq_ignore_ascii_case(arg)) {
                    Some(t) if t[2] == "yes" => format!(
                        "tool={} available=yes package={} version={} size_mb={} installed={} arch=aarch64",
                        t[0], t[1], t[3], t[4], if INSTALLED.contains(&t[0].as_str()) { "yes" } else { "no" }
                    ),
                    _ => format!("tool={arg} available=no"),
                },
                "get_environment_status" => "distro=Alpine 3.24 arch=aarch64 online=no free_mb=4000 tools_installed=8".into(),
                "list_installed_tools" => format!("installed={}", INSTALLED.join(",")),
                "get_current_lab" => {
                    if lab == "none" { "lab=none".into() } else { format!("lab={lab} title=\"{lab_title}\" status=running port=0 mode=guided") }
                }
                "get_learning_progress" => "solved=2 weakest=linux next=linux-02 next_title=\"Locked file\"".into(),
                "search_documentation" => match index.relevant(arg, 5, 0.0).iter().find(|d| d.id.starts_with("tool:")) {
                    Some(d) => format!("tool={} package={}", &d.id[5..], &d.id[5..]),
                    None => "tool=none".into(),
                },
                _ => "error=unknown_function".into(),
            }
        };
        // A: alone.
        let t0 = Instant::now();
        let ra = reply(&m, &mut st, &Turn { ctx: &ctx, docs: &[], user: &user }, &mut |_, _| "error=unavailable".into());
        let a_secs = t0.elapsed().as_secs_f64();
        // B: the app's pipeline.
        let t0 = Instant::now();
        let mut call = String::new();
        let rb = reply(&m, &mut st, &Turn { ctx: &ctx, docs: &docs, user: &user }, &mut |n, arg| {
            let r = app(n, arg);
            call = format!("{n} {arg} -> {r}");
            r
        });
        let b_secs = t0.elapsed().as_secs_f64();
        let verdict = decide(&rb, &ev, &user, &|n: &str| known.contains(&n.to_lowercase()), &|r: &str| r.to_string());
        let (b_label, b_text) = match &verdict {
            Verdict::Model(t) => ("MOBSEC-SLM", t.clone()),
            Verdict::Documented { id, excerpt } => ("documentation", format!("[{id}] {excerpt}")),
            Verdict::Facts(t) => ("app facts", t.clone()),
            Verdict::Unknown => ("not in the knowledge base", String::new()),
        };
        // C: knowledge base only.
        let c_text = ev.first().map(|d| format!("[{}] {}", d.id, excerpt(&d.text))).unwrap_or_default();
        println!(
            "{{\"id\":{},\"question\":{},\"ctx\":{},\"A_answer\":{},\"A_call\":{},\"A_secs\":{:.2},\"B_raw\":{},\"B_call\":{},\"B_label\":{},\"B_shown\":{},\"B_secs\":{:.2},\"docs\":{},\"C_shown\":{}}}",
            js(id), js(&user), js(&ctx), js(&ra.answer), js(&ra.call.as_ref().map(|c| format!("{} {}", c.0, c.1)).unwrap_or_default()), a_secs,
            js(&rb.answer), js(&call), js(b_label), js(&b_text), b_secs,
            js(&ev.iter().map(|d| d.id.as_str()).collect::<Vec<_>>().join(",")), js(&c_text)
        );
    }
}
