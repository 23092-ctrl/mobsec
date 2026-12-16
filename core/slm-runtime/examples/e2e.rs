//! End-to-end check on this machine: question → local search → MOBSEC-SLM (int8, Rust) →
//! grounding check → what the user sees, compared with the reference answer.
//!
//!   cargo run --release --example e2e -- MODEL.mbai ../slm/kb ../slm/data/e2e.tsv
use slm_runtime::coach::{Shown, Turn, check, reply};
use slm_runtime::retrieve::{Doc, Index, fill_error};
use slm_runtime::{Model, State};
use std::time::Instant;

fn unesc(s: &str) -> String {
    s.replace("\\n", "\n")
}

fn words(s: &str) -> Vec<String> {
    s.split(|c: char| !c.is_alphanumeric()).filter(|w| !w.is_empty()).map(|w| w.to_lowercase()).collect()
}

fn f1(a: &str, b: &str) -> f64 {
    let (a, mut b) = (words(a), words(b));
    if a.is_empty() || b.is_empty() {
        return (a.is_empty() && b.is_empty()) as u8 as f64;
    }
    let (la, lb) = (a.len() as f64, b.len() as f64);
    let mut common = 0.0;
    for w in &a {
        if let Some(i) = b.iter().position(|x| x == w) {
            b.remove(i);
            common += 1.0;
        }
    }
    if common == 0.0 { 0.0 } else { 2.0 * (common / la) * (common / lb) / (common / la + common / lb) }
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

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let t0 = Instant::now();
    let m = Model::load(&std::fs::read(&a[0]).unwrap()).unwrap();
    println!("model loaded in {:?} ({} layers, d {}, ctx {})", t0.elapsed(), m.cfg.layers, m.cfg.d, m.cfg.ctx);
    let kb = [("en", load_kb(&a[1], "en")), ("fr", load_kb(&a[1], "fr"))];
    let mut st = State::new(&m);
    let mut stats: std::collections::BTreeMap<String, [f64; 6]> = Default::default(); // n, call ok, f1, exact, documented, secs
    let mut tokens = 0usize;
    let mut gen_time = 0.0;
    for line in std::fs::read_to_string(&a[2]).unwrap().lines() {
        let c: Vec<&str> = line.split('\t').collect();
        let (split, lang, ctx, user, call, result, reference) = (c[0], c[1], c[2], unesc(c[3]), c[4], unesc(c[5]), unesc(c[6]));
        let (index, templates) = &kb.iter().find(|k| k.0 == lang).unwrap().1;
        let docs: Vec<String> = index
            .relevant(&user, 2, 3.0)
            .iter()
            .map(|d| {
                let tmpl = templates.iter().find(|t| t.0 == d.id).map(|t| t.1.as_str()).unwrap_or("");
                if tmpl.is_empty() { d.text.clone() } else { fill_error(tmpl, &d.text, &user) }
            })
            .collect();
        let start = Instant::now();
        let mut asked = None;
        let r = reply(&m, &mut st, &Turn { ctx, docs: &docs, user: &user }, &mut |name, arg| {
            asked = Some(format!("{name} {arg}").trim().to_string());
            if asked.as_deref() == Some(call.trim()) { result.clone() } else { "error=unexpected_call".into() }
        });
        let secs = start.elapsed().as_secs_f64();
        tokens += r.answer.len() / 4;
        gen_time += secs;
        let shown = check(&r, &docs, &|res: &str| res.to_string());
        let (text, documented) = match &shown {
            Shown::Model(t) => (t.clone(), 0.0),
            Shown::Documented(t) => (t.clone(), 1.0),
        };
        let reference_plain = reference.split("<propose>").next().unwrap().trim().to_string();
        if std::env::var("E2E_DUMP").is_ok() && f1(&text, &reference_plain) < 0.5 {
            println!("--- {split} | Q: {user}\n  docs: {}\n  call: {:?} (ref {call})\n  model: {}\n  shown[{}]: {}\n  ref: {}",
                     docs.len(), r.call.as_ref().map(|c| format!("{} {}", c.0, c.1)), r.answer, if documented > 0.0 { "doc" } else { "model" }, text, reference_plain);
        }
        let s = stats.entry(split.to_string()).or_default();
        s[0] += 1.0;
        s[1] += ((asked.as_deref().unwrap_or("") == call.trim()) as u8) as f64;
        s[2] += f1(&text, &reference_plain);
        s[3] += (text.trim() == reference_plain) as u8 as f64;
        s[4] += documented;
        s[5] += secs;
    }
    for (k, s) in &stats {
        let n = s[0];
        println!("{k}: n={n} call_ok={:.3} shown_f1={:.3} shown_exact={:.3} documented_fallback={:.3} avg_secs={:.2}",
                 s[1] / n, s[2] / n, s[3] / n, s[4] / n, s[5] / n);
    }
    println!("~{:.0} answer tokens/s on this CPU (rough: 4 chars per token)", tokens as f64 / gen_time.max(1e-9));
}
