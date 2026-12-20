//! Local document search for the coach: BM25 over the knowledge base (slm/kb/kb.json, flattened
//! by the app into one text per language), with a bonus when the question names a document's
//! title (a tool or command name). No network, no index file: it is built at startup.

use std::collections::HashMap;

pub struct Doc {
    pub id: String,
    pub title: String,
    pub text: String,
}

pub struct Index {
    docs: Vec<Doc>,
    tf: Vec<HashMap<String, f32>>,
    df: HashMap<String, f32>,
    len: Vec<f32>,
    avg: f32,
}

/// Words that say nothing about which document is meant (greetings, question words).
const STOP: [&str; 40] = [
    "hello", "hi", "hey", "salut", "bonjour", "how", "what", "why", "the", "is", "are", "do", "does", "can", "to", "of", "in",
    "and", "my", "me", "it", "this", "comment", "quoi", "est", "le", "la", "les", "de", "du", "des", "un", "une", "et", "je",
    "mon", "ma", "pour", "sur", "ce",
];

/// Lower-case words, without stop words; a final "s" is dropped so "labs" finds "lab".
fn terms(s: &str) -> Vec<String> {
    s.to_lowercase()
        .split(|c: char| !c.is_alphanumeric() && c != '_' && c != '-')
        .filter(|w| w.chars().count() > 1 && !STOP.contains(w))
        .map(|w| if w.chars().count() > 3 && w.ends_with('s') && !w.ends_with("ss") { w[..w.len() - 1].to_string() } else { w.to_string() })
        .collect()
}

impl Index {
    pub fn new(docs: Vec<Doc>) -> Index {
        let mut tf = Vec::with_capacity(docs.len());
        let mut df: HashMap<String, f32> = HashMap::new();
        let mut len = Vec::with_capacity(docs.len());
        for d in &docs {
            let mut m: HashMap<String, f32> = HashMap::new();
            let ts = terms(&format!("{} {}", d.title, d.text));
            for t in &ts {
                *m.entry(t.clone()).or_default() += 1.0;
            }
            for t in m.keys() {
                *df.entry(t.clone()).or_default() += 1.0;
            }
            len.push(ts.len() as f32);
            tf.push(m);
        }
        let avg = len.iter().sum::<f32>() / len.len().max(1) as f32;
        Index { docs, tf, df, len, avg }
    }

    /// The `k` best documents for a question, best first.
    /// How many documents contain `term` (as normalised by the index), and how many documents there are.
    pub fn docs(&self) -> &[Doc] {
        &self.docs
    }

    pub fn doc_freq(&self, term: &str) -> (f32, f32) {
        let t = terms(term).into_iter().next().unwrap_or_default();
        (self.df.get(&t).copied().unwrap_or(0.0), self.docs.len() as f32)
    }

    pub fn search(&self, query: &str, k: usize) -> Vec<&Doc> {
        self.search_scored(query, k).into_iter().map(|(_, d)| d).collect()
    }

    /// Documents worth showing the model: only strong matches (the question names the
    /// document's title, or BM25 at least `min`). Questions with no matching document ("what
    /// next?", "give me the flag") get none, as in training.
    pub fn relevant(&self, query: &str, k: usize, min: f32) -> Vec<&Doc> {
        self.search_scored(query, k).into_iter().filter(|(s, _)| *s >= min).map(|(_, d)| d).collect()
    }

    /// Like [`Index::search`], with scores.
    pub fn search_scored(&self, query: &str, k: usize) -> Vec<(f32, &Doc)> {
        let q = terms(query);
        let n = self.docs.len() as f32;
        let (k1, b) = (1.2f32, 0.75f32);
        let mut scored: Vec<(f32, usize)> = (0..self.docs.len())
            .map(|i| {
                let mut s = 0.0;
                for t in &q {
                    if let Some(&f) = self.tf[i].get(t) {
                        let df = self.df[t];
                        let idf = ((n - df + 0.5) / (df + 0.5) + 1.0).ln();
                        s += idf * f * (k1 + 1.0) / (f + k1 * (1.0 - b + b * self.len[i] / self.avg));
                    }
                }
                // A question that names the document's title (nmap, chmod, SSH) is about it.
                let title = terms(&self.docs[i].title);
                if !title.is_empty() && title.iter().all(|t| q.contains(t)) {
                    s += 6.0 + title.len() as f32;
                }
                (s, i)
            })
            .filter(|(s, _)| *s > 0.0)
            .collect();
        scored.sort_by(|a, b| b.0.total_cmp(&a.0));
        scored.into_iter().take(k).map(|(s, i)| (s, &self.docs[i])).collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn idx() -> Index {
        let d = |id: &str, title: &str, text: &str| Doc { id: id.into(), title: title.into(), text: text.into() };
        Index::new(vec![
            d("tool:nmap", "nmap", "nmap scans hosts to find open ports and the services behind them."),
            d("cmd:cut", "cut", "cut keeps some columns of each line."),
            d("concept:dns", "DNS", "DNS turns names like example.com into IP addresses."),
            d("cmd:chmod", "chmod", "chmod changes the permissions of a file."),
        ])
    }

    #[test]
    fn retrieve_by_title_and_words() {
        let i = idx();
        assert_eq!(i.search("meaning of the cut command", 1)[0].id, "cmd:cut");
        assert_eq!(i.search("how do I install nmap?", 1)[0].id, "tool:nmap");
        assert_eq!(i.search("how does a name become an IP address", 1)[0].id, "concept:dns");
        assert_eq!(i.search("change permissions of a file", 1)[0].id, "cmd:chmod");
        assert!(i.search("hello", 1).is_empty());
    }
}

/// Fills an error document's placeholders ({file}, {port}, {tool}…) from the message the user
/// pasted, by matching the error's template around them: `sh: {tool}: not found` against
/// "I get sh: nmap: not found" gives tool=nmap.
pub fn fill_error(template: &str, doc: &str, message: &str) -> String {
    let template = template.replace("\\n", "\n");
    let mut parts: Vec<(bool, String)> = vec![]; // (is placeholder, text)
    let mut rest = template.as_str();
    while let Some(i) = rest.find('{') {
        if rest[i..].starts_with("{{") {
            parts.push((false, rest[..i + 1].to_string()));
            rest = &rest[i + 2..];
            continue;
        }
        let Some(j) = rest[i..].find('}') else { break };
        parts.push((false, rest[..i].to_string()));
        parts.push((true, rest[i + 1..i + j].to_string()));
        rest = &rest[i + j + 1..];
    }
    parts.push((false, rest.to_string()));
    let lits: Vec<&(bool, String)> = parts.iter().filter(|p| !p.0 && !p.1.is_empty()).collect();
    let Some(first) = lits.first() else { return doc.to_string() };
    let Some(mut pos) = message.find(first.1.as_str()) else { return doc.to_string() };
    let mut out = doc.to_string();
    let mut i = 0;
    while i < parts.len() {
        let (is_var, text) = &parts[i];
        if !is_var {
            if !text.is_empty() {
                match message[pos..].find(text.as_str()) {
                    Some(k) => pos += k + text.len(),
                    None => return out,
                }
            }
        } else {
            let next = parts[i + 1..].iter().find(|p| !p.0 && !p.1.is_empty()).map(|p| p.1.as_str());
            let end = match next.and_then(|n| message[pos..].find(n)) {
                Some(k) => pos + k,
                None => pos + message[pos..].find(char::is_whitespace).unwrap_or(message.len() - pos),
            };
            let value = message[pos..end].trim();
            out = out.replace(&format!("{{{text}}}"), value);
            pos = end;
        }
        i += 1;
    }
    out.replace("{{", "{").replace("}}", "}")
}

#[cfg(test)]
mod fill {
    #[test]
    fn retrieve_fill_error_placeholders() {
        let doc = "Error \"sh: {tool}: not found\": The command {tool} is not installed.";
        assert_eq!(super::fill_error("sh: {tool}: not found", doc, "help: sh: nmap: not found"),
                   "Error \"sh: nmap: not found\": The command nmap is not installed.");
        let doc2 = "Error \"curl: (7) Failed to connect to 127.0.0.1 port {port} after 0 ms\": Nothing listens on port {port}.";
        assert_eq!(super::fill_error("curl: (7) Failed to connect to 127.0.0.1 port {port} after 0 ms: Couldn't connect to server", doc2,
                   "curl: (7) Failed to connect to 127.0.0.1 port 8080 after 0 ms: Couldn't connect to server"),
                   "Error \"curl: (7) Failed to connect to 127.0.0.1 port 8080 after 0 ms\": Nothing listens on port 8080.");
    }
}
