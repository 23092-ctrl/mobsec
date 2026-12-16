//! The Rust prompt must be token-for-token what training used (slm/train.py `sequence`).
//! Fixture: tests/fixtures/prompts.json, written by Python from the test splits; the model
//! file is a small export of the same tokenizer (slm/tokenizer.json).

use slm_runtime::Model;
use slm_runtime::coach::{Turn, prompt};

#[derive(Debug)]
struct Case {
    ctx: String,
    docs: Vec<String>,
    user: String,
    prompt: Vec<u32>,
}

fn cases() -> Vec<Case> {
    // A tiny JSON reader for this fixture's fixed shape (the crate has no dependencies).
    let text = std::fs::read_to_string(concat!(env!("CARGO_MANIFEST_DIR"), "/tests/fixtures/prompts.json")).unwrap();
    let v = json::parse(&text);
    v.into_iter()
        .map(|o| Case { ctx: o.0, docs: o.1, user: o.2, prompt: o.3 })
        .collect()
}

mod json {
    //! Just enough JSON: an array of {"ctx": str, "docs": [str], "user": str, "prompt": [int]}.
    pub fn parse(s: &str) -> Vec<(String, Vec<String>, String, Vec<u32>)> {
        let c: Vec<char> = s.chars().collect();
        let mut i = 0;
        let mut out = vec![];
        skip(&c, &mut i);
        expect(&c, &mut i, '[');
        loop {
            skip(&c, &mut i);
            if c[i] == ']' {
                break;
            }
            expect(&c, &mut i, '{');
            let (mut ctx, mut docs, mut user, mut prompt) = (String::new(), vec![], String::new(), vec![]);
            loop {
                skip(&c, &mut i);
                let key = string(&c, &mut i);
                skip(&c, &mut i);
                expect(&c, &mut i, ':');
                skip(&c, &mut i);
                match key.as_str() {
                    "ctx" => ctx = string(&c, &mut i),
                    "user" => user = string(&c, &mut i),
                    "docs" => docs = list(&c, &mut i, |c, i| string(c, i)),
                    "prompt" => prompt = list(&c, &mut i, |c, i| number(c, i)),
                    _ => panic!("key {key}"),
                }
                skip(&c, &mut i);
                if c[i] == ',' {
                    i += 1;
                    continue;
                }
                expect(&c, &mut i, '}');
                break;
            }
            out.push((ctx, docs, user, prompt));
            skip(&c, &mut i);
            if c[i] == ',' {
                i += 1;
            }
        }
        out
    }
    fn skip(c: &[char], i: &mut usize) {
        while c[*i].is_whitespace() {
            *i += 1;
        }
    }
    fn expect(c: &[char], i: &mut usize, ch: char) {
        assert_eq!(c[*i], ch, "at {i}");
        *i += 1;
    }
    fn string(c: &[char], i: &mut usize) -> String {
        expect(c, i, '"');
        let mut s = String::new();
        while c[*i] != '"' {
            if c[*i] == '\\' {
                *i += 1;
                match c[*i] {
                    'n' => s.push('\n'),
                    't' => s.push('\t'),
                    'u' => {
                        let h: String = c[*i + 1..*i + 5].iter().collect();
                        s.push(char::from_u32(u32::from_str_radix(&h, 16).unwrap()).unwrap());
                        *i += 4;
                    }
                    x => s.push(x),
                }
            } else {
                s.push(c[*i]);
            }
            *i += 1;
        }
        *i += 1;
        s
    }
    fn number(c: &[char], i: &mut usize) -> u32 {
        let st = *i;
        while c[*i].is_ascii_digit() {
            *i += 1;
        }
        c[st..*i].iter().collect::<String>().parse().unwrap()
    }
    fn list<T>(c: &[char], i: &mut usize, f: impl Fn(&[char], &mut usize) -> T) -> Vec<T> {
        expect(c, i, '[');
        let mut v = vec![];
        loop {
            skip(c, i);
            if c[*i] == ']' {
                *i += 1;
                return v;
            }
            v.push(f(c, i));
            skip(c, i);
            if c[*i] == ',' {
                *i += 1;
            }
        }
    }
}

#[test]
fn parity_rust_prompt_matches_training() {
    let path = std::env::var("MOBSEC_SLM").unwrap_or_else(|_| concat!(env!("CARGO_MANIFEST_DIR"), "/tests/fixtures/tiny.mbai").into());
    let m = Model::load(&std::fs::read(&path).expect("model file")).unwrap();
    let mut bad = 0;
    let all = cases();
    for (k, c) in all.iter().enumerate() {
        let got = prompt(&m, &Turn { ctx: &c.ctx, docs: &c.docs, user: &c.user });
        if got != c.prompt {
            bad += 1;
            if bad <= 3 {
                let first = got.iter().zip(&c.prompt).position(|(a, b)| a != b);
                eprintln!("case {k}: first difference at {first:?}: {:?}", c.user);
            }
        }
    }
    assert_eq!(bad, 0, "{bad} of {} prompts differ", all.len());
}
