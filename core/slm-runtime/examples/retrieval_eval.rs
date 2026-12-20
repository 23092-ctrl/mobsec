//! Retrieval evaluation (Batch 10): the labelled set of tools/qa/retrieval_set.py through the
//! trainer's evidence selection and through the whole pipeline (no model: retrieval does not use it).
//!
//!   cargo run --release --example retrieval_eval -- KB_DIR LESSONS_DIR SET.tsv > out.jsonl
//! Prints one JSON line per question, then a summary on stderr.
use slm_runtime::trainer::{Ctx, Knowledge, coverage_report, evidence, respond};
use std::collections::HashMap;
use std::time::Instant;

fn js(s: &str) -> String {
    format!("\"{}\"", s.replace('\\', "\\\\").replace('"', "\\\"").replace('\n', "\\n"))
}

fn source_id(id: &str, lesson: &Option<String>) -> String {
    match lesson {
        Some(l) => l.clone(),
        None => format!("kb:{id}"),
    }
}

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let mut k = Knowledge::new();
    for lang in ["en", "fr"] {
        k.add_kb(lang, &format!("{}\n{}", std::fs::read_to_string(format!("{}/kb_{lang}.tsv", a[0])).unwrap(), std::fs::read_to_string(format!("{}/trainer_ref_{lang}.tsv", a[0])).unwrap_or_default()));
        k.add_lessons(lang, &std::fs::read_to_string(format!("{}/lessons_{lang}.tsv", a[1])).unwrap());
    }
    k.add_tools(&std::fs::read_to_string(format!("{}/tools.tsv", a[0])).unwrap());
    // --why LANG SOURCE QUESTION: the question's weighted terms and one source's coverage.
    if a.get(2).map(|x| x.as_str()) == Some("--why") {
        let (w, cov) = coverage_report(&k, &a[3], &a[5], &a[4]);
        println!("terms: {w:?}");
        for c in cov {
            println!("{:50} {:.2} missing {:?}", c.0, c.1, c.2);
        }
        return;
    }
    // --rank LANG QUESTION: the evidence list in order.
    if a.get(2).map(|x| x.as_str()) == Some("--rank") {
        for e in evidence(&k, &a[3], &a[4], 0, &[], false).iter().take(8) {
            println!("{:45} strength {:.2} title {:.2} order {:.2} prio {} | {}", e.id, e.strength, e.title_strength, e.coverage, e.priority, e.excerpt.chars().take(70).collect::<String>());
        }
        return;
    }
    let mut stats: HashMap<String, [f64; 8]> = HashMap::new(); // n, top1, top3, none, wrong_top1, abstain_ok, final_ok, micros
    for line in std::fs::read_to_string(&a[2]).unwrap().lines() {
        if line.starts_with('#') || line.trim().is_empty() {
            continue;
        }
        let c: Vec<&str> = line.split('\t').collect();
        let (id, lang, kind, q, gold) = (c[0], c[2], c[3], c[4], c[5]);
        let gold: Vec<&str> = gold.split('|').collect();
        let t0 = Instant::now();
        let ev = evidence(&k, lang, q, 0, &[], false);
        let micros = t0.elapsed().as_micros() as f64;
        let ranked: Vec<String> = ev.iter().map(|e| source_id(&e.id, &e.lesson)).fold(vec![], |mut acc, s| {
            if !acc.contains(&s) {
                acc.push(s);
            }
            acc
        });
        let full = respond(None, &k, &Ctx::parse("lab=none"), lang, q);
        let full_src = full.refs.first().map(|r| if let Some(l) = r.0.strip_prefix("lesson:") { l.split('#').next().unwrap().to_string() } else { format!("kb:{}", r.0) });
        let none_gold = gold == ["NONE"];
        let top1 = !none_gold && ranked.first().is_some_and(|s| gold.contains(&s.as_str()));
        let top3 = !none_gold && ranked.iter().take(3).any(|s| gold.contains(&s.as_str()));
        let no_result = ranked.is_empty();
        let wrong = !no_result && !top1;
        let final_ok = if none_gold {
            full.kind == "uncertain"
        } else {
            // A clarifying question is right only for a question labelled ambiguous.
            if full.detail == "ambiguous" { kind == "ambiguous" } else { full_src.as_deref().is_some_and(|s| gold.contains(&s)) }
        };
        for key in [format!("all"), format!("lang:{lang}"), format!("kind:{kind}")] {
            let s = stats.entry(key).or_insert([0.0; 8]);
            s[0] += 1.0;
            s[1] += top1 as u8 as f64;
            s[2] += top3 as u8 as f64;
            s[3] += no_result as u8 as f64;
            s[4] += (wrong && !none_gold) as u8 as f64 + (none_gold && !no_result) as u8 as f64;
            s[5] += (none_gold && no_result) as u8 as f64;
            s[6] += final_ok as u8 as f64;
            s[7] += micros;
        }
        println!(
            "{{\"id\":{},\"lang\":{},\"kind\":{},\"question\":{},\"gold\":{},\"ranked\":[{}],\"top1\":{top1},\"top3\":{top3},\"no_result\":{no_result},\"final_kind\":{},\"final_detail\":{},\"final_source\":{},\"final_ok\":{final_ok},\"micros\":{micros}}}",
            js(id), js(lang), js(kind), js(q), js(&gold.join("|")), ranked.iter().take(3).map(|s| js(s)).collect::<Vec<_>>().join(","),
            js(&full.kind), js(&full.detail), js(full_src.as_deref().unwrap_or(""))
        );
    }
    let mut keys: Vec<&String> = stats.keys().collect();
    keys.sort();
    for k in keys {
        let s = stats[k];
        eprintln!("{k:16} n={:3} top1={:5.1}% top3={:5.1}% no_result={:5.1}% wrong_or_unwanted={:5.1}% final_ok={:5.1}% mean_latency={:.0}us",
            s[0], 100.0 * s[1] / s[0], 100.0 * s[2] / s[0], 100.0 * s[3] / s[0], 100.0 * s[4] / s[0], 100.0 * s[6] / s[0], s[7] / s[0]);
    }
}
