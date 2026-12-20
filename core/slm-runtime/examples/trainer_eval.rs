//! Real-model evaluation of the AI Trainer pipeline (Batch 9): every scenario goes through
//! `trainer::respond`, the function the app calls (ms_trainer), with the shipped model, reference
//! documents, catalogue and lessons. Contexts come from tools/qa/trainer_scenarios.py (the same
//! facts the app records); hint use and the last explained topic carry over between scenarios as
//! in the app.
//!
//!   cargo run --release --example trainer_eval -- MODEL KB_DIR LESSONS_DIR SCENARIOS.tsv [--no-model] > out.jsonl
use slm_runtime::trainer::{Ctx, Knowledge, respond};
use slm_runtime::{Model, State};
use std::collections::HashMap;
use std::time::Instant;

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

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let no_model = a.iter().any(|x| x == "--no-model");
    // --memory: the app's conversation memory, simulated with the rules of
    // app/lib/mobsec/trainer_memory.dart (kinds kept, 8 turns, pastes not kept, forget clears).
    // A scenario whose context has memory_reset=yes starts a new conversation.
    let with_memory = a.iter().any(|x| x == "--memory");
    let mut memory: Vec<String> = vec![];
    let model = Model::load(&std::fs::read(&a[0]).unwrap()).unwrap();
    let mut st = State::new(&model);
    let mut k = Knowledge::new();
    for lang in ["en", "fr"] {
        k.add_kb(lang, &format!("{}\n{}", std::fs::read_to_string(format!("{}/kb_{lang}.tsv", a[1])).unwrap(), std::fs::read_to_string(format!("{}/trainer_ref_{lang}.tsv", a[1])).unwrap_or_default()));
        k.add_lessons(lang, &std::fs::read_to_string(format!("{}/lessons_{lang}.tsv", a[2])).unwrap());
    }
    k.add_tools(&std::fs::read_to_string(format!("{}/tools.tsv", a[1])).unwrap());
    eprintln!("lessons indexed: en={} fr={}", k.lesson_count("en"), k.lesson_count("fr"));
    let mut used: HashMap<String, usize> = HashMap::new();
    let (mut last_q, mut last_refs) = (String::new(), Vec::<String>::new());
    for line in std::fs::read_to_string(&a[3]).unwrap().lines() {
        if line.starts_with('#') || line.trim().is_empty() {
            continue;
        }
        let c: Vec<&str> = line.split('\t').collect();
        let (id, lang, lab, user) = (c[0], c[4], c[5], c[6].replace("\\n", "\n"));
        let mut ctx = c.get(7).copied().unwrap_or("").replace('\u{1e}', "\n");
        let u = *used.get(lab).unwrap_or(&0);
        if !ctx.contains("lab_hints_used=") {
            ctx += &format!("\nlab_hints_used={u}");
        }
        if with_memory && ctx.contains("memory_reset=yes") {
            memory.clear();
            last_q.clear();
            last_refs.clear();
        }
        ctx += &format!("\nlast_question={}\nlast_refs={}", last_q.replace('\n', " "), last_refs.join("|"));
        if with_memory {
            ctx += &format!("\nmemory={}", memory.join("\u{1e}"));
        }
        let t0 = Instant::now();
        let r = if no_model { respond(None, &k, &Ctx::parse(&ctx), lang, &user) } else { respond(Some((&model, &mut st)), &k, &Ctx::parse(&ctx), lang, &user) };
        let secs = t0.elapsed().as_secs_f64();
        if r.hint_used {
            *used.entry(lab.to_string()).or_insert(0) = r.hint_level;
        }
        if with_memory {
            if r.kind == "memory" && r.detail == "forget" {
                memory.clear();
                last_q.clear();
                last_refs.clear();
            } else if ["lesson", "reference", "reasoning", "diagnosis"].contains(&r.kind.as_str()) && r.detail != "again" && r.detail != "alternative" {
                // The app redacts topics (trainer_memory.dart); the simulation strips the same credentials.
                let stripped = slm_runtime::trainer::strip_secrets(&user);
                let q = stripped.trim();
                let topic = if q.contains('\n') || q.chars().count() > 200 {
                    format!("(pasted text) {}", r.refs.first().map(|x| x.1.as_str()).unwrap_or(""))
                } else {
                    q.chars().take(160).collect()
                };
                let ids: Vec<String> = r.refs.iter().map(|x| x.0.clone()).filter(|x| x != "bank").take(4).collect();
                memory.push(format!("1\u{1f}{lab}\u{1f}{}\u{1f}{}\u{1f}{topic}\u{1f}{}", r.kind, r.detail, ids.join(",")));
                if memory.len() > 8 {
                    memory.remove(0);
                }
            }
        }
        if (r.kind == "lesson" || r.kind == "reference") && r.detail != "again" {
            let ids: Vec<String> = r.refs.iter().map(|x| x.0.clone()).collect();
            if r.detail == "alternative" {
                last_refs.extend(ids);
            } else {
                last_q = user.clone();
                last_refs = ids;
            }
        }
        if std::env::var("TRAINER_DEBUG").is_ok() && (r.kind == "lesson" || r.kind == "reference") {
            let raw = slm_runtime::trainer::explanation_candidate(&model, &mut st, lang, &r.text, &user);
            eprintln!("{id}\tACCEPTED={}\t{}", slm_runtime::trainer::accept_explanation(&raw, &r.text, &user), raw.replace('\n', " "));
        }
        let refs = r.refs.iter().map(|(i, t, s)| format!("[{},{},{}]", js(i), js(t), js(s))).collect::<Vec<_>>().join(",");
        let opt = |o: &Option<String>| o.as_ref().map(|s| js(s)).unwrap_or_else(|| "null".into());
        println!(
            "{{\"id\":{},\"lab\":{},\"lang\":{},\"question\":{},\"kind\":{},\"detail\":{},\"text\":{},\"notice\":{},\"explanation\":{},\"refs\":[{refs}],\"hint_used\":{},\"hint_level\":{},\"hints_used_after\":{},\"propose\":{},\"secs\":{:.3}}}",
            js(id), js(lab), js(lang), js(&user), js(&r.kind), js(&r.detail), js(&r.text), opt(&r.notice), opt(&r.explanation), r.hint_used, r.hint_level,
            used.get(lab).copied().unwrap_or(0), opt(&r.propose), secs
        );
    }
}
