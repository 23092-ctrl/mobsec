//! Prints the best retrieval score for each test question, with whether the reference used a
//! document, to choose the threshold of Index::relevant.
use slm_runtime::retrieve::{Doc, Index};
fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let load = |lang: &str| Index::new(std::fs::read_to_string(format!("{}/kb_{lang}.tsv", a[0])).unwrap().lines().map(|l| {
        let c: Vec<&str> = l.split('\t').collect();
        Doc { id: c[0].into(), title: c[1].into(), text: c[2].replace("\\n", "\n") }
    }).collect());
    let (en, fr) = (load("en"), load("fr"));
    for line in std::fs::read_to_string(&a[1]).unwrap().lines() {
        let c: Vec<&str> = line.split('\t').collect();
        let idx = if c[1] == "fr" { &fr } else { &en };
        let best = idx.search_scored(&c[3].replace("\\n", "\n"), 1).first().map(|x| x.0).unwrap_or(0.0);
        println!("{}\t{:.2}\t{}", c[7], best, c[3]);
    }
}
