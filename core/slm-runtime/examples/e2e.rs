//! End-to-end check on this machine: question → local search → MOBSEC-SLM (int8, Rust) →
//! grounding check → what the user sees, compared with the reference answer.
//!
//!   cargo run --release --example e2e -- MODEL.mbai ../slm/kb ../slm/data/e2e.tsv
//!
//! Each answer is scored twice on the same model output: with the original check (`check`)
//! and with the grounding layer the app uses (`grounding::decide`).
use slm_runtime::coach::{Shown, Turn, check, reply};
use slm_runtime::grounding::{Evidence, Verdict, decide, reject_reason};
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
    let mut stats: std::collections::BTreeMap<String, [f64; 8]> = Default::default(); // n, call ok, f1, exact, documented, secs, model shown, model shown but wrong (f1 < 0.5)
    // Grounded: n, f1, exact, shown as model, model and correct (f1 >= 0.5), model but wrong (f1 < 0.5), documented, facts, unknown
    let mut gstats: std::collections::BTreeMap<String, [f64; 9]> = Default::default();
    let mut known = std::collections::HashSet::new();
    for line in std::fs::read_to_string(format!("{}/tools.tsv", a[1])).unwrap().lines().skip(1) {
        for c in line.split('\t').take(2) {
            known.insert(c.to_lowercase());
        }
    }
    for lang in ["en", "fr"] {
        for line in std::fs::read_to_string(format!("{}/kb_{lang}.tsv", a[1])).unwrap().lines() {
            known.insert(line.split('\t').nth(1).unwrap_or("").to_lowercase());
        }
    }
    let mut tokens = 0usize;
    let mut gen_time = 0.0;
    for line in std::fs::read_to_string(&a[2]).unwrap().lines() {
        let c: Vec<&str> = line.split('\t').collect();
        let (split, lang, ctx, user, call, result, reference) = (c[0], c[1], c[2], unesc(c[3]), c[4], unesc(c[5]), unesc(c[6]));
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
        let verdict = decide(&r, &ev, &user, &|n: &str| known.contains(&n.to_lowercase()), &|res: &str| res.to_string());
        let (gtext, kind) = match &verdict {
            Verdict::Model(t) => (t.clone(), 0),
            Verdict::Documented { excerpt, .. } => (excerpt.clone(), 1),
            Verdict::Facts(t) => (t.clone(), 2),
            Verdict::Unknown => (String::new(), 3),
        };
        let gf1 = f1(&gtext, &reference_plain);
        // E2E_REASONS: which rule rejected the model's answer, and whether that answer was good.
        if std::env::var("E2E_REASONS").is_ok() && kind != 0 {
            let why = reject_reason(&r, &ev, &user, &|n: &str| known.contains(&n.to_lowercase())).unwrap_or("general_check");
            println!("REASON\t{split}\t{why}\t{:.2}\t{}", f1(&r.answer, &reference_plain), user.replace('\n', " "));
        }
        let g = gstats.entry(split.to_string()).or_default();
        g[0] += 1.0;
        g[1] += gf1;
        g[2] += (gtext.trim() == reference_plain) as u8 as f64;
        if kind == 0 {
            g[3] += 1.0;
            if gf1 >= 0.5 { g[4] += 1.0 } else { g[5] += 1.0 }
        }
        if kind > 0 {
            g[5 + kind] += 1.0;
        }
        if std::env::var("E2E_DUMP").is_ok() && kind != 0 && matches!(shown, Shown::Model(_)) {
            println!("+++ {split} | Q: {user}\n  was shown as model: {}\n  now: {verdict:?}\n  ref: {reference_plain}", r.answer);
        }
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
        s[6] += 1.0 - documented;
        s[7] += ((documented == 0.0 && f1(&text, &reference_plain) < 0.5) as u8) as f64;
    }
    for (k, s) in &stats {
        let n = s[0];
        println!("{k}: n={n} call_ok={:.3} shown_f1={:.3} shown_exact={:.3} documented_fallback={:.3} avg_secs={:.2} model_shown={:.3} model_shown_wrong={:.3}",
                 s[1] / n, s[2] / n, s[3] / n, s[4] / n, s[5] / n, s[6] / n, s[7] / n);
    }
    println!("grounded (what the app shows now):");
    for (k, g) in &gstats {
        let n = g[0];
        println!("{k}: n={n} shown_f1={:.3} shown_exact={:.3} model_shown={:.3} model_shown_correct={:.3} model_shown_wrong={:.3} documented={:.3} facts={:.3} unknown={:.3}",
                 g[1] / n, g[2] / n, g[3] / n, g[4] / n, g[5] / n, g[6] / n, g[7] / n, g[8] / n);
    }
    println!("~{:.0} answer tokens/s on this CPU (rough: 4 chars per token)", tokens as f64 / gen_time.max(1e-9));
}
