# MOBSEC coach protocol

MOBSEC-SLM never runs anything. It reads a prompt, and either answers or asks the app to call
one **read-only** function. The app runs the function, appends the result, and the model
continues. The only action that changes anything, installing a tool, is a **proposal**: the
app shows a confirmation button and runs the real package manager only if the user taps it.

## Sequence

```
<ctx>screen=toolbox lang=en online=yes lab=none</ctx>
<doc>…retrieved document…</doc><doc>…</doc>
<user>how do I install nmap?</user><sep>
<call>check_tool_compatibility nmap</call>          ← model output, decoding stops at </call>
<result>tool=nmap available=yes package=nmap version=7.99-r0 size_mb=13.8 installed=no arch=aarch64</result>   ← app
nmap is available for your phone … <propose>install nmap</propose><eos>   ← model output
```

`<doc>` blocks come from the app's local retrieval (BM25 over `kb.json`), not from the model.

### Before the model (1.1.0)

`coach_service.dart` calls `ms_guard(lang, question)` first: `refuse` → fixed refusal
(source `guard`), `progress` → the learning path's next step (source `path`). Otherwise, when a
lab is running, `ms_tutor(lang, question, hints, solution, objective, first_step, used, solved)`
classifies the request (hint / solution / flag / none) and returns the next written hint, the
method with flags masked (`mask_flags`) until the lab is solved, or a refusal for the flag
(source `tutor`). Only `none` reaches the model and grounding below. All of it is deterministic
Rust; nothing leaves the device.

## Functions

| Function | Argument | Result (key=value) |
|---|---|---|
| `check_tool_compatibility` | tool | `tool available package version size_mb installed arch` (`available=no` adds nothing else) |
| `get_environment_status` | — | `distro arch online free_mb tools_installed` |
| `list_installed_tools` | — | `installed=a,b,c` |
| `get_current_lab` | — | `lab title status port mode`, or `lab=none` |
| `get_learning_progress` | — | `solved weakest next next_title` |
| `search_documentation` | words | `tool package` of the best toolbox match |

## Rules the app enforces (not left to the model)

- Only these functions exist. Any other text inside `<call>` is ignored.
- A `<propose>install X</propose>` is executed only after the user confirms, and only if X is a
  package that `check_tool_compatibility` reported as available.
- After installing, the app checks that the command now exists, and the coach reports what the
  check found.
- Flags are never in any document or result the model sees.
