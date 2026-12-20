//! Controlled MOBSEC-SLM tasks (Batch 10): does the shipped model add measurable value on narrow
//! tasks over a supplied source? Weights, tokenizer and quantization are unchanged; decoding is
//! greedy, so two runs are identical. Every output is recorded with the checks it passed.
//!
//!   cargo run --release --example model_tasks -- MODEL KB_DIR LESSONS_DIR > out.tsv
//!
//! Tasks: rephrase, explain a term from its definition, simplify, connect two concepts, a concise
//! answer (EN and FR), summarize a lesson explanation. An output is accepted only if it is
//! grounded (the app's own filter, accept_explanation), in the asked language, not a near-copy of
//! the source (a copy adds nothing) and meets the task's own check (shorter than the source for
//! simplify and summarize, naming both concepts for connect).
use slm_runtime::{Model, State};
use slm_runtime::trainer::{accept_explanation, explanation_candidate};
use std::collections::{HashMap, HashSet};

fn words(s: &str) -> Vec<String> {
    s.to_lowercase().split(|c: char| !c.is_alphanumeric()).filter(|w| w.len() > 2).map(String::from).collect()
}

/// Share of the output's words found, in order, as runs of 4 in the source: 1.0 is a copy.
fn copied(out: &str, src: &str) -> f32 {
    let (o, s) = (words(out), words(src));
    if o.len() < 4 {
        return 1.0;
    }
    let grams: HashSet<String> = s.windows(4).map(|w| w.join(" ")).collect();
    let hits = o.windows(4).filter(|w| grams.contains(&w.join(" "))).count();
    hits as f32 / (o.len() - 3) as f32
}

fn french(s: &str) -> bool {
    let fr = [" le ", " la ", " les ", " des ", " une ", " est ", " pour ", " dans ", " qui ", " que ", " pas ", " sur "];
    let en = [" the ", " is ", " are ", " for ", " in ", " that ", " which ", " not ", " on ", " with "];
    let t = format!(" {} ", s.to_lowercase());
    fr.iter().filter(|w| t.contains(*w)).count() > en.iter().filter(|w| t.contains(*w)).count()
}

fn clean(s: &str) -> String {
    s.replace(['\t', '\n'], " ")
}

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let model = Model::load(&std::fs::read(&a[0]).unwrap()).unwrap();
    let mut st = State::new(&model);
    let mut defs: HashMap<String, Vec<(String, String, String)>> = HashMap::new();
    let mut intros: HashMap<String, Vec<(String, String, String)>> = HashMap::new();
    for lang in ["en", "fr"] {
        for l in std::fs::read_to_string(format!("{}/kb_{lang}.tsv", a[1])).unwrap().lines() {
            let c: Vec<&str> = l.split('\t').collect();
            if c.len() >= 3 && c[0].starts_with("concept:") {
                defs.entry(lang.into()).or_default().push((c[0].into(), c[1].into(), c[2].into()));
            }
        }
        for l in std::fs::read_to_string(format!("{}/lessons_{lang}.tsv", a[2])).unwrap().lines() {
            let c: Vec<&str> = l.split('\t').collect();
            if c.len() >= 6 && c[1] == "intro" {
                intros.entry(lang.into()).or_default().push((c[0].into(), c[4].into(), c[5].replace("\\n", " ")));
            }
        }
    }
    // A fixed, spread sample: every 9th definition and every 12th lesson explanation (10 each).
    println!("task\tlang\tsource\tprompt\tsource_text\toutput\tgrounded\tlanguage\tcopy\ttask_check\taccepted");
    let mut stats: HashMap<String, (u32, u32)> = HashMap::new();
    for lang in ["en", "fr"] {
        let fr = lang == "fr";
        let d: Vec<&(String, String, String)> = defs[lang].iter().step_by(9).take(10).collect();
        let li: Vec<&(String, String, String)> = intros[lang].iter().step_by(12).take(10).collect();
        let mut jobs: Vec<(&str, String, String, String, Vec<String>)> = vec![]; // task, source id, prompt, source text, must mention
        for (id, title, text) in &d {
            let t = title.as_str();
            jobs.push(("rephrase", id.clone(), if fr { "Dis-le avec d'autres mots.".into() } else { "Say this in other words.".into() }, text.clone(), vec![]));
            jobs.push(("explain_term", id.clone(), if fr { format!("Explique {t} à partir de cette définition.") } else { format!("Explain {t} using this definition.") }, text.clone(), vec![]));
            jobs.push(("simplify", id.clone(), if fr { format!("Explique {t} à un débutant, en une phrase.") } else { format!("Explain {t} to a beginner in one sentence.") }, text.clone(), vec![]));
            jobs.push(("concise", id.clone(), if fr { format!("En une phrase courte, qu'est-ce que {t} ?") } else { format!("In one short sentence, what is {t}?") }, text.clone(), vec![]));
        }
        for p in d.chunks(2).filter(|p| p.len() == 2) {
            let (x, y) = (p[0], p[1]);
            jobs.push(("connect", format!("{}+{}", x.0, y.0), if fr { format!("Quel est le lien entre {} et {} ?", x.1, y.1) } else { format!("How are {} and {} related?", x.1, y.1) },
                format!("{} {}", x.2, y.2), vec![x.1.to_lowercase(), y.1.to_lowercase()]));
        }
        for (id, _, text) in &li {
            jobs.push(("summarize", format!("lesson:{id}"), if fr { "Résume ceci.".into() } else { "Summarize this.".into() }, text.clone(), vec![]));
        }
        for (task, id, prompt, src, must) in jobs {
            let out = explanation_candidate(&model, &mut st, lang, &src, &prompt);
            let grounded = accept_explanation(&out, &src, &prompt);
            let language = french(&out) == fr;
            let copy = copied(&out, &src);
            let task_ok = match task {
                "simplify" | "summarize" | "concise" => out.chars().count() < src.chars().count(),
                "connect" => must.iter().all(|m| out.to_lowercase().contains(m.split_whitespace().next().unwrap_or(m))),
                _ => true,
            };
            let accepted = grounded && language && copy < 0.8 && task_ok;
            let e = stats.entry(format!("{task}/{lang}")).or_default();
            e.0 += 1;
            e.1 += accepted as u32;
            println!("{task}\t{lang}\t{id}\t{}\t{}\t{}\t{grounded}\t{language}\t{copy:.2}\t{task_ok}\t{accepted}", clean(&prompt), clean(&src), clean(&out));
        }
    }
    let mut keys: Vec<&String> = stats.keys().collect();
    keys.sort();
    let (mut n, mut ok) = (0, 0);
    for k in keys {
        let (a, b) = stats[k];
        n += a;
        ok += b;
        eprintln!("{k:20} accepted {b}/{a}");
    }
    eprintln!("total                accepted {ok}/{n}");
}
