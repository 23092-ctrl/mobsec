//! C ABI for the Flutter app (dart:ffi), same style as MobCode's core: strings in, a JSON
//! envelope out (`{"ok":true,"value":…}` or `{"ok":false,"error":"…"}`), freed with
//! `ms_string_free`.
//!
//! A coach turn has two calls, so that the app (not the model) runs any function:
//! `ms_coach_begin` returns either the answer or the function to run; the app runs it and
//! passes its `key=value` result to `ms_coach_finish`.

use slm_runtime::coach::{self, Begin, Reply, Turn};
use slm_runtime::grounding::{Evidence, Verdict, decide};
use slm_runtime::retrieve::{Doc, Index, fill_error};
use slm_runtime::trainer::{Answer, Ctx, Knowledge, respond};
use slm_runtime::{Model, State};
use std::ffi::{CStr, CString, c_char};
use std::sync::Mutex;

struct Coach {
    model: Model,
    state: State,
    kb: Vec<(String, Index, Vec<(String, String)>)>, // lang, index, (id, error template)
    pending: Option<(String, String, Vec<u32>, Vec<Evidence>, String, String)>, // name, arg, ids, docs, lang, user
    /// Tool and package names of the catalogue (tools.tsv) and the knowledge base's titles:
    /// the only names an answer may tell the user to install.
    known: std::collections::HashSet<String>,
    /// The trainer's knowledge (Batch 9): reference documents, lessons (given by the app), catalogue.
    knowledge: Knowledge,
}

static COACH: Mutex<Option<Coach>> = Mutex::new(None);

/// Documents shown to the model must score at least this (Index::relevant), as in training.
const MIN_SCORE: f32 = 3.0;

pub fn esc(s: &str) -> String {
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

fn out(r: Result<String, String>) -> *mut c_char {
    let s = match r {
        Ok(v) => format!("{{\"ok\":true,\"value\":{v}}}"),
        Err(e) => format!("{{\"ok\":false,\"error\":{}}}", esc(&e)),
    };
    CString::new(s).unwrap_or_default().into_raw()
}

unsafe fn arg(p: *const c_char) -> String {
    if p.is_null() { String::new() } else { unsafe { CStr::from_ptr(p) }.to_string_lossy().into_owned() }
}

fn load_kb(dir: &str, lang: &str) -> Result<(Index, Vec<(String, String)>), String> {
    let text = std::fs::read_to_string(format!("{dir}/kb_{lang}.tsv")).map_err(|e| e.to_string())?;
    let mut docs = vec![];
    let mut tmpl = vec![];
    for line in text.lines() {
        let c: Vec<&str> = line.split('\t').collect();
        if c.len() < 3 {
            continue;
        }
        docs.push(Doc { id: c[0].into(), title: c[1].into(), text: c[2].replace("\\n", "\n") });
        tmpl.push((c[0].to_string(), c.get(3).map(|t| t.replace("\\n", "\n")).unwrap_or_default()));
    }
    Ok((Index::new(docs), tmpl))
}

/// The facts of a function result, written for the user, shown when the model's answer fails
/// the grounding check.
pub fn facts(result: &str, lang: &str) -> String {
    let kv = |k: &str| result.split_whitespace().find_map(|p| p.strip_prefix(k).and_then(|r| r.strip_prefix('='))).unwrap_or("");
    let fr = lang == "fr";
    if !kv("tool").is_empty() {
        let t = kv("tool");
        if kv("available") != "yes" {
            return if fr { format!("{t} n'est pas disponible dans Alpine 3.24 pour ton téléphone.") } else { format!("{t} is not available in Alpine 3.24 for your phone.") };
        }
        let inst = kv("installed") == "yes";
        return if fr {
            format!("{t} : paquet {}, version {}, {} Mo, {}.", kv("package"), kv("version"), kv("size_mb"), if inst { "déjà installé" } else { "pas encore installé" })
        } else {
            format!("{t}: package {}, version {}, {} MB, {}.", kv("package"), kv("version"), kv("size_mb"), if inst { "already installed" } else { "not installed yet" })
        };
    }
    if result == "help" {
        return if fr {
            "Je suis le coach de MOBSEC : j'aide pour Linux, les outils de sécurité, les erreurs du terminal, les notions de cybersécurité et tes labs. Pose-moi une question sur l'un de ces sujets.".into()
        } else {
            "I'm MOBSEC's coach: I help with Linux, security tools, terminal errors, cybersecurity concepts and your labs. Ask me about one of those.".into()
        };
    }
    if !kv("weakest").is_empty() {
        let (w, t, n) = (kv("weakest"), result.split("next_title=").nth(1).unwrap_or("").trim_matches('"'), kv("solved"));
        return if fr { format!("Défis résolus : {n}. Compétence la plus faible : {w}. Prochain lab conseillé : « {t} ».") }
               else { format!("Challenges solved: {n}. Weakest skill: {w}. Recommended next lab: \"{t}\".") };
    }
    if !kv("free_mb").is_empty() {
        let on = kv("online") == "yes";
        return if fr { format!("Alpine 3.24 sur {}, {}, {} Mo libres, {} outils installés.", kv("arch"), if on { "en ligne" } else { "hors ligne" }, kv("free_mb"), kv("tools_installed")) }
               else { format!("Alpine 3.24 on {}, {}, {} MB free, {} tools installed.", kv("arch"), if on { "online" } else { "offline" }, kv("free_mb"), kv("tools_installed")) };
    }
    if let Some(list) = result.strip_prefix("installed=") {
        return if list.is_empty() { if fr { "Aucun outil installé pour l'instant.".into() } else { "No tools installed yet.".into() } }
               else if fr { format!("Outils installés : {}.", list.replace(',', ", ")) } else { format!("Installed tools: {}.", list.replace(',', ", ")) };
    }
    if !kv("lab").is_empty() {
        return if kv("lab") == "none" { if fr { "Aucun lab en cours.".into() } else { "No lab is running.".into() } }
               else { format!("lab {} ({}), port {}, {}.", kv("lab"), kv("status"), kv("port"), kv("mode")) };
    }
    result.to_string()
}

/// The answer envelope. `source`: "model" (the model's answer passed every check),
/// "app" (facts from the function the app ran), "documented" (a verbatim excerpt of `doc_id`),
/// "none" (nothing reliable: the knowledge base has no document for this; `text` is empty).
fn reply_json(r: &Reply, docs: &[Evidence], user: &str, lang: &str, known: &std::collections::HashSet<String>) -> String {
    let verdict = decide(r, docs, user, &|n: &str| known.contains(&n.to_lowercase()), &|res: &str| facts(res, lang));
    let (text, source, doc_id) = match verdict {
        Verdict::Model(t) => (t, "model", None),
        Verdict::Facts(t) => (t, "app", None),
        Verdict::Documented { id, excerpt } => (excerpt, "documented", Some(id)),
        Verdict::Unknown => (String::new(), "none", None),
    };
    let doc_id = doc_id.map(|d| esc(&d)).unwrap_or_else(|| "null".into());
    let call = match &r.call {
        Some((n, a, res)) => format!("{{\"name\":{},\"arg\":{},\"result\":{}}}", esc(n), esc(a), esc(res)),
        None => "null".into(),
    };
    let propose = match (&r.propose, source) {
        (Some(p), "model") => esc(p),
        _ => "null".into(),
    };
    format!(
        "{{\"done\":true,\"text\":{},\"source\":\"{source}\",\"doc_id\":{doc_id},\"call\":{call},\"propose\":{propose},\"docs\":[{}]}}",
        esc(&text),
        docs.iter().map(|d| esc(&d.text)).collect::<Vec<_>>().join(",")
    )
}

/// Loads the model and the knowledge base (`kb_en.tsv`, `kb_fr.tsv` in `kb_dir`).
///
/// # Safety
/// Both arguments are NUL-terminated UTF-8 strings.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ms_init(model_path: *const c_char, kb_dir: *const c_char) -> *mut c_char {
    let (mp, dir) = unsafe { (arg(model_path), arg(kb_dir)) };
    out((|| {
        let bytes = std::fs::read(&mp).map_err(|e| format!("model: {e}"))?;
        let model = Model::load(&bytes).map_err(|e| format!("model: {e}"))?;
        let mut kb = vec![];
        let mut known = std::collections::HashSet::new();
        for lang in ["en", "fr"] {
            let (idx, t) = load_kb(&dir, lang)?;
            for line in std::fs::read_to_string(format!("{dir}/kb_{lang}.tsv")).unwrap_or_default().lines() {
                if let Some(title) = line.split('\t').nth(1) {
                    known.insert(title.to_lowercase());
                }
            }
            kb.push((lang.to_string(), idx, t));
        }
        // The tool catalogue; missing in old installs, where only the KB titles are known.
        for line in std::fs::read_to_string(format!("{dir}/tools.tsv")).unwrap_or_default().lines().skip(1) {
            for c in line.split('\t').take(2) {
                known.insert(c.to_lowercase());
            }
        }
        let mut knowledge = Knowledge::new();
        for lang in ["en", "fr"] {
            // The reference documents and the trainer's small authored reference (trainer_ref_<lang>.tsv).
            let kb = std::fs::read_to_string(format!("{dir}/kb_{lang}.tsv")).map_err(|e| e.to_string())?;
            let extra = std::fs::read_to_string(format!("{dir}/trainer_ref_{lang}.tsv")).unwrap_or_default();
            knowledge.add_kb(lang, &format!("{kb}\n{extra}"));
        }
        knowledge.add_tools(&std::fs::read_to_string(format!("{dir}/tools.tsv")).unwrap_or_default());
        let state = State::new(&model);
        let info = format!("{{\"layers\":{},\"d\":{},\"ctx\":{},\"vocab\":{}}}", model.cfg.layers, model.cfg.d, model.cfg.ctx, model.cfg.vocab);
        *COACH.lock().unwrap() = Some(Coach { model, state, kb, pending: None, known, knowledge });
        Ok(info)
    })())
}

/// First half of a turn. Returns `{"done":true,…answer…}` or `{"done":false,"call":{"name","arg"}}`.
///
/// # Safety
/// All arguments are NUL-terminated UTF-8 strings.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ms_coach_begin(lang: *const c_char, ctx: *const c_char, user: *const c_char) -> *mut c_char {
    let (lang, ctx, user) = unsafe { (arg(lang), arg(ctx), arg(user)) };
    let mut g = COACH.lock().unwrap();
    out((|| {
        let c = g.as_mut().ok_or("coach not initialised")?;
        let (_, idx, tmpl) = c.kb.iter().find(|k| k.0 == lang).or(c.kb.first()).ok_or("no knowledge base")?;
        let docs: Vec<Evidence> = idx
            .relevant(&user, 2, MIN_SCORE)
            .iter()
            .map(|d| {
                let t = tmpl.iter().find(|t| t.0 == d.id).map(|t| t.1.as_str()).unwrap_or("");
                let text = if t.is_empty() { d.text.clone() } else { fill_error(t, &d.text, &user) };
                Evidence { id: d.id.clone(), title: d.title.clone(), text }
            })
            .collect();
        let texts: Vec<String> = docs.iter().map(|d| d.text.clone()).collect();
        let turn = Turn { ctx: &ctx, docs: &texts, user: &user };
        match coach::begin(&c.model, &mut c.state, &turn) {
            Begin::Answer(r) => Ok(reply_json(&r, &docs, &user, &lang, &c.known)),
            Begin::Call { name, arg, pending } => {
                let j = format!("{{\"done\":false,\"call\":{{\"name\":{},\"arg\":{}}}}}", esc(&name), esc(&arg));
                c.pending = Some((name, arg, pending, docs, lang.clone(), user.clone()));
                Ok(j)
            }
        }
    })())
}

/// Second half: the app's `key=value` result of the function `ms_coach_begin` asked for.
///
/// # Safety
/// `result` is a NUL-terminated UTF-8 string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ms_coach_finish(result: *const c_char) -> *mut c_char {
    let result = unsafe { arg(result) };
    let mut g = COACH.lock().unwrap();
    out((|| {
        let c = g.as_mut().ok_or("coach not initialised")?;
        let (name, a, ids, docs, lang, user) = c.pending.take().ok_or("no pending call")?;
        let r = coach::finish(&c.model, &mut c.state, &name, &a, ids, &result);
        Ok(reply_json(&r, &docs, &user, &lang, &c.known))
    })())
}

/// Search the knowledge base: `[{"id","title","text"}]`, best first.
///
/// # Safety
/// All arguments are NUL-terminated UTF-8 strings.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ms_search(lang: *const c_char, query: *const c_char, k: u32) -> *mut c_char {
    let (lang, query) = unsafe { (arg(lang), arg(query)) };
    let g = COACH.lock().unwrap();
    out((|| {
        let c = g.as_ref().ok_or("coach not initialised")?;
        let (_, idx, _) = c.kb.iter().find(|x| x.0 == lang).or(c.kb.first()).ok_or("no knowledge base")?;
        let items: Vec<String> = idx
            .search(&query, k as usize)
            .iter()
            .map(|d| format!("{{\"id\":{},\"title\":{},\"text\":{}}}", esc(&d.id), esc(&d.title), esc(&d.text)))
            .collect();
        Ok(format!("[{}]", items.join(",")))
    })())
}

/// # Safety
/// `p` was returned by one of the functions above.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ms_string_free(p: *mut c_char) {
    if !p.is_null() {
        drop(unsafe { CString::from_raw(p) });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ffi_facts_sentence() {
        let r = "tool=exiftool available=yes package=exiftool version=13.38-r0 size_mb=8.1 installed=no arch=aarch64";
        assert_eq!(facts(r, "en"), "exiftool: package exiftool, version 13.38-r0, 8.1 MB, not installed yet.");
        assert!(facts("tool=binwalk available=no", "fr").contains("n'est pas disponible"));
    }

    #[test]
    fn ffi_roundtrip_with_a_model() {
        // Uses the small model fixture of slm-runtime and the real knowledge base.
        let model = concat!(env!("CARGO_MANIFEST_DIR"), "/../slm-runtime/tests/fixtures/tiny.mbai\0");
        let kb = concat!(env!("CARGO_MANIFEST_DIR"), "/../../slm/kb\0");
        let s = unsafe { CStr::from_ptr(ms_init(model.as_ptr().cast(), kb.as_ptr().cast())) }.to_string_lossy().into_owned();
        assert!(s.starts_with("{\"ok\":true"), "{s}");
        let r = unsafe { CStr::from_ptr(ms_coach_begin(c"en".as_ptr(), c"screen=home lang=en online=yes lab=none".as_ptr(), c"what is nmap?".as_ptr())) }
            .to_string_lossy()
            .into_owned();
        assert!(r.starts_with("{\"ok\":true"), "{r}");
        let found = unsafe { CStr::from_ptr(ms_search(c"en".as_ptr(), c"nmap".as_ptr(), 1)) }.to_string_lossy().into_owned();
        assert!(found.contains("tool:nmap"), "{found}");
        // The tiny fixture model writes nonsense: the envelope must never present it as the
        // model's answer; a question about a documented command gets that command's excerpt.
        let r = unsafe { CStr::from_ptr(ms_coach_begin(c"fr".as_ptr(), c"screen=coach lang=fr online=no lab=none".as_ptr(), c"que fait cat ?".as_ptr())) }
            .to_string_lossy()
            .into_owned();
        let r = if r.contains("\"done\":false") {
            unsafe { CStr::from_ptr(ms_coach_finish(c"error=unexpected_call".as_ptr())) }.to_string_lossy().into_owned()
        } else {
            r
        };
        assert!(r.contains("\"source\":\"documented\"") && r.contains("\"doc_id\":\"cmd:cat\""), "{r}");
        assert!(r.contains("cat affiche le contenu de fichiers"), "{r}");
    }
}

/// Challenge help (see `slm_runtime::tutor`): `{"intent":"none|hint|solution|flag", …reply}`.
/// `hints` are the lab's hints joined by U+001F; empty `solution`/`first_step` mean none.
/// No model call: hints and explanations are the lab's own text.
///
/// # Safety
/// The string arguments are NUL-terminated UTF-8.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ms_tutor(
    lang: *const c_char,
    user: *const c_char,
    hints: *const c_char,
    solution: *const c_char,
    objective: *const c_char,
    first_step: *const c_char,
    used: u32,
    solved: u32,
) -> *mut c_char {
    use slm_runtime::tutor::{Help, help_intent, tutor};
    let (lang, user, hints, solution, objective, first_step) =
        unsafe { (arg(lang), arg(user), arg(hints), arg(solution), arg(objective), arg(first_step)) };
    let help = help_intent(&user);
    let intent = match help {
        Help::None => "none",
        Help::Hint => "hint",
        Help::Solution => "solution",
        Help::Flag => "flag",
    };
    let hints: Vec<String> = if hints.is_empty() { vec![] } else { hints.split('\u{1f}').map(String::from).collect() };
    let r = tutor(&lang, help, &hints, (!solution.is_empty()).then_some(solution.as_str()), &objective,
                  (!first_step.is_empty()).then_some(first_step.as_str()), used as usize, solved != 0);
    out(Ok(match r {
        None => format!("{{\"intent\":\"{intent}\"}}"),
        Some(t) => format!(
            "{{\"intent\":\"{intent}\",\"kind\":\"{}\",\"level\":{},\"total\":{},\"used\":{},\"text\":{}}}",
            t.kind, t.level, t.total, t.used, esc(&t.text)
        ),
    }))
}

/// Decided before the model on any screen (see `slm_runtime::tutor::guard`):
/// `{"guard":"none"}`, `{"guard":"progress"}` or `{"guard":"refuse","text":…}`.
///
/// # Safety
/// The string arguments are NUL-terminated UTF-8.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ms_guard(lang: *const c_char, user: *const c_char) -> *mut c_char {
    use slm_runtime::tutor::{Guard, guard, refusal};
    let (lang, user) = unsafe { (arg(lang), arg(user)) };
    out(Ok(match guard(&user) {
        Guard::None => "{\"guard\":\"none\"}".to_string(),
        Guard::Progress => "{\"guard\":\"progress\"}".to_string(),
        Guard::Refuse => format!("{{\"guard\":\"refuse\",\"text\":{}}}", esc(refusal(&lang))),
    }))
}

/// The lessons, one section per line (`id<TAB>section<TAB>level<TAB>builds<TAB>title<TAB>text`),
/// built by the app from its own lesson list. Returns the number of lessons indexed.
///
/// # Safety
/// The arguments are NUL-terminated UTF-8.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ms_lessons(lang: *const c_char, tsv: *const c_char) -> *mut c_char {
    let (lang, tsv) = unsafe { (arg(lang), arg(tsv)) };
    let mut g = COACH.lock().unwrap();
    out((|| {
        let c = g.as_mut().ok_or("coach not initialised")?;
        c.knowledge.add_lessons(&lang, &tsv);
        Ok(c.knowledge.lesson_count(&lang).to_string())
    })())
}

pub fn answer_json(a: &Answer) -> String {
    let opt = |o: &Option<String>| o.as_ref().map(|s| esc(s)).unwrap_or_else(|| "null".into());
    let refs = a.refs.iter().map(|(id, title, sec)| format!("{{\"id\":{},\"title\":{},\"section\":{}}}", esc(id), esc(title), esc(sec))).collect::<Vec<_>>().join(",");
    format!(
        "{{\"kind\":{},\"detail\":{},\"text\":{},\"notice\":{},\"explanation\":{},\"refs\":[{refs}],\"hint_used\":{},\"hint_level\":{},\"hint_total\":{},\"propose\":{}}}",
        esc(&a.kind), esc(&a.detail), esc(&a.text), opt(&a.notice), opt(&a.explanation), a.hint_used, a.hint_level, a.hint_total, opt(&a.propose)
    )
}

/// One learner message through the trainer pipeline (slm_runtime::trainer::respond). `ctx` holds
/// the facts the app recorded, as `key=value` lines.
///
/// # Safety
/// The arguments are NUL-terminated UTF-8.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ms_trainer(lang: *const c_char, ctx: *const c_char, user: *const c_char) -> *mut c_char {
    let (lang, ctx, user) = unsafe { (arg(lang), arg(ctx), arg(user)) };
    let mut g = COACH.lock().unwrap();
    out((|| {
        let c = g.as_mut().ok_or("coach not initialised")?;
        let Coach { model, state, knowledge, .. } = c;
        let a = respond(Some((model, state)), knowledge, &Ctx::parse(&ctx), &lang, &user);
        Ok(answer_json(&a))
    })())
}
