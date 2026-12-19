/// `.mobcode/env` holds a project's environment variables, often tokens (GITHUB_TOKEN,
/// API keys): it must never be committed. Templates' `.gitignore` files only ignore `.env`, and
/// a cloned repository's `.gitignore` is not ours to edit, so every git command that stages
/// files is prefixed with this: it adds `.mobcode/env` to the repository's local exclude file
/// (`.git/info/exclude`, never committed) when it is not there yet. A file already tracked
/// before this stays tracked (git rm --cached removes it).
const excludeProjectEnv = '{ [ -d .git ] && { grep -qxF .mobcode/env .git/info/exclude 2>/dev/null '
    '|| { mkdir -p .git/info && echo .mobcode/env >> .git/info/exclude; }; }; true; } && ';
