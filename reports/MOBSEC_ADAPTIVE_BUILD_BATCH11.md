# MOBSEC Batch 11 — Adaptive Build Execution

Branch `feature/mobsec-evolution`. Evidence: `reports/adaptive-build-b11/`. Status words used
below: **implemented**, **unit tested**, **integration tested** (real processes on this machine),
**tested on a real SSH host**, **tested in the app on the emulator**, **not tested**.

## 1. Starting repository state

| Check | Result |
|---|---|
| Branch / tree | `feature/mobsec-evolution`, clean after committing the previous session's verified work as `1f04b5a` (offline Linux, lab Stop button, coach fixes, an interim IDE message for mobile builds; 1.1.0+31) |
| Batch 10 | `6fe30b1`, `0b4374b` |
| Model SHA-256 | `b48fd529…7b5845`, unchanged |
| QA branch | `b35392d`, not touched |

## 2. Existing build architecture (before)

- Tasks come from language/framework plugins (`assets/plugins_bundle.json`): data with a command and
  a target `auto | local | remote`. `TaskLauncher.placement` ran `remote` tasks on the project's
  linked SSH host (`Project.sshProfileId` + `remotePath`, set in ⋮ → Project & remote host).
- SSH (`run/ssh_profiles.dart`, dartssh2): profiles in SharedPreferences, password/key in the
  Android Keystore, host key pinned on first use (TOFU), mismatch refused.
- Local tasks run in the phone's Alpine through proot (`LinuxEnv.wrap`), with missing packages
  installed by `apk add` first.
- Artifacts: only APKs, detected in terminal output; from a remote run they were fetched by SFTP
  from `remotePath`.

## 3. Root cause of the mobile-toolchain restriction

`mobileToolchains` was added in the previous session (`1f04b5a`) as an interim message: Flutter,
Android, iOS, KMP and Capacitor tasks were declared remote-only by plugin id, without checking
anything. The underlying problems it papered over:

1. **No capability check.** Whether a task can run locally was inferred from the plugin, not from
   the toolchain: Flutter tasks have target `auto`, so they started in Alpine and failed
   (`flutter: not found`), while a Flutter *web* build or a JDK task was treated the same as an
   Android build.
2. **"Remote" meant "run in `remotePath`", with no transfer.** A phone project linked to a host was
   never copied there: a remote build compiled whatever was already on the host (or nothing).
3. **No result handling.** Only APK paths printed in the log were recognised; nothing verified a
   build actually produced its outputs.

The fix is not to delete the condition but to replace the decision: phone projects' build tasks go
through a planner fed by real probes, and remote builds carry the project and bring results back.
`mobileToolchains` is removed; `placement` is back to plugin targets only.

## 4. Actual local host environment

| Fact | Phone (MOBSEC Linux) | Emulator test image |
|---|---|---|
| OS / libc | Alpine Linux 3.24, **musl**, under proot (no root, no kernel features) | same |
| Arch | aarch64 (phones) | x86_64 |
| Flutter SDK | not available: Flutter ships glibc builds only; no Alpine package | not installed |
| Android SDK | not available: Google's build-tools (aapt2, d8) are glibc x86_64/arm64 Linux binaries; no musl build | not installed |
| JDK, Gradle | Alpine packages exist (openjdk21, gradle) | openjdk 21 installed in the test profile |
| Node/npm, gcc, cmake, Go, Rust | Alpine packages | node, npm, cc, cargo, go installed; cmake not |
| Xcode | impossible (macOS only) | — |

So on a phone: Android/Flutter builds **cannot** be done locally (no compatible SDK for musl);
Go, Rust, C/CMake and npm web builds **can**, once their packages are installed.

## 5. Toolchain capability detection

`lib/build/capability.dart`: one POSIX `sh` script, the same on the phone and over SSH, reports
OS, architecture, libc, distribution, free disk, an Android SDK (directory with `platforms/` and
`build-tools/`), and **executes** each tool the selected target needs (`flutter --version`,
`java -version`, …) with a 30 s limit, output captured through a file. Classification:
`ok | missing | wrongArch` (Exec format error) `| missingLibrary` (loader errors) `| notExecutable |
timeout | failing` (with the tool's first output line). Results are cached 10 minutes per host and
target tool set; Retry clears the cache. Only the target's tools are probed (a Flutter web build
does not look for the Android SDK). Remote probes run in the user's login environment
(`$SHELL -lic`, so ~/.zshrc PATH entries count) but execute with POSIX `/bin/sh`.

## 6. Local build improvements

`BuildRun` local path (phone's Linux): streams the build into the existing terminal, records exit
status, finds artifacts by the target's globs, and checks them (non-empty; APK/AAB are zips with
the required manifest/dex entries; folders non-empty). A build that exits 0 without its outputs is
reported as failed. **Bug found on the emulator and fixed:** a folder artifact (`go build -o bin/`)
was read as a file; covered by `test/local_build_test.dart`.

## 7. SSH integration

`BuildRun` SSH path, reusing the existing SSH profiles, Keystore secrets and TOFU host pinning:
1. connect; one build per workspace (`~/.mobsec-builds/<project>-<hash>/`): a running session
   (pid file checked with `kill -0`) is reported, never duplicated;
2. scan the project (streaming SHA-256), apply the transfer policy (§11);
3. hash remote copies, upload only differing files (to `*.mobsec-part`, then rename), remove files
   MOBSEC uploaded earlier that no longer exist locally, re-hash every uploaded file on the host;
4. run the target command (no terminal: see §16, oh-my-zsh), recording session id, pid and exit
   code; logs stream into the existing IDE terminal, labelled `[SSH host user@host]`;
5. find artifacts, hash them remotely, download to `build-outputs/<target>/`, re-hash, check
   structure; success only then;
6. cancellation kills the remote process tree; a dropped connection reconnects (3 attempts) and
   resumes downloads from the partial file's size.

The planner (`lib/build/planner.dart`) chooses: local when every requirement is verified there
(unless the user prefers remote), else an eligible SSH host (reachable **and** probed capable; SSH
login alone is not enough), else a configured cloud provider, else guidance. A first upload to a
host, or automatic fallback turned off, asks for consent (file count, size, what is withheld,
"Trust this host for automatic builds"; trust is stored per host and revocable).

Flutter projects without a platform folder (the IDE's own template has only `lib/` and
`pubspec.yaml`) get it generated in the host's copy by `flutter create --platforms=<p> .`; the
phone project is not changed.

## 8. Cloud provider abstraction

`CloudBuildProvider` (`lib/build/build_service.dart`): availability, authentication, supported
targets, metered flag, quota, submit → a `RunningProcess` (logs, cancel, artifacts). The planner
uses a provider only if configured, signed in, supporting the target and within quota, and always
with consent (and a cost warning when metered). **No provider is registered**: none was configured
or authorised for this batch, and none was introduced on spec. With no provider, the plan says so
("internet access alone does not provide a build machine") and never claims a cloud build.

## 9. Provider actually implemented and tested

SSH only. Cloud: abstraction and planner rules unit tested; **no real cloud execution**.

## 10. Network recovery behaviour

`network` platform method (ConnectivityManager): connected, **validated** (Android's own internet
check), Wi-Fi/mobile/ethernet. A failed SSH connection is classified: no network, network without
internet, host unreachable, authentication failed, host key changed, or connected-but-probe-failed
(with the error). A host on the local network is always tried, even without internet. With no
eligible environment, the dialog gives the reasons and actions: **Network settings** (Android's
Internet connectivity panel; apps cannot switch networks on), **Remote host**, **Retry** (clears
cached probes). Nothing is uploaded automatically when the network returns. Retry checks the remote
session state first (§7.1).

## 11. Project transfer and secret-handling rules

`lib/build/transfer_policy.dart`. Never uploaded: generated/cache folders (build, .dart_tool,
.gradle, node_modules, .git, target, dist, Pods…), `build-outputs/`, `.mobcode/`, `.env*`,
`key.properties`, `local.properties`, `google-services.json`, SSH keys, `.npmrc/.pypirc/.netrc`,
keystores, keys and certificates (`.jks .keystore .p12 .pfx .pem .key .p8 .cer .der .mobileprovision`),
build outputs (`.apk .aab .ipa`), symbolic links, unsafe names. Text files ≤ 1 MB whose content
matches a private-key block, cloud key id, GitHub/Google/Slack token, or a password/secret/api-key
value (quoted literal or whole properties/YAML value — not code like
`password = TextEditingController()`) are withheld and listed. **This is a heuristic**: the consent
dialog says so. Signing: keystores are never sent, so remote release builds are unsigned or use the
host's own configuration; MOBSEC does not claim a release artifact is signed.

## 12. Artifact retrieval

Artifacts are found by the target's globs on the host, hashed there, downloaded through a `.part`
file, re-hashed, then checked (APK: zip with `AndroidManifest.xml` and `classes*.dex`; AAB: zip with
`base/manifest/AndroidManifest.xml`; ELF magic; folders non-empty). Paths must be relative and stay
inside `build-outputs/<target>/` (no `..`, absolute paths, control characters). The IDE's existing
"APK ready → Install" offer then reads the local copy.

## 13. Security controls

Encrypted SSH with pinned host keys (existing TOFU; mismatch refused); secrets never leave the
Keystore; every shell word derived from project data is single-quoted (`shq`); file lists go over
stdin (NUL-separated for `xargs -0`), never interpolated; uploads and downloads verified by SHA-256;
consent before first upload, revocable trust; remote builds never touch lab state, flags or the
checker (no shared code path). Not claimed: isolation on the build host — a build there runs as the
user's account with their permissions (it is their computer); MOBSEC adds no sandbox.

## 14. Test results

| Level | What | Result |
|---|---|---|
| Unit tested | `test/build_planner_test.dart`: targets, probe classification (missing, wrong arch, missing library, not executable, timeout, failing), host facts, planner (local / SSH / cloud / none, consent, preferences, OS requirements, network guidance), transfer policy (exclusions, secret heuristics incl. false positives in code, path safety, quoting), artifact structure | 14/14 pass |
| Integration tested | `test/local_build_test.dart`: the local build path with real processes (folder artifact, bad APK structure, failing command, missing output) | 2/2 pass |
| Tested on a real SSH host | `test/remote_build_ssh_test.dart` against OpenSSH 10.6 on an x86_64 glibc Linux computer (loopback, key login): capability probe; CMake build + verified artifacts + incremental upload (0 then 1 file) + secrets withheld; failing build reported as failed; cancellation kills the remote tree and a duplicate build is refused; connection cut mid-download resumed (1 reconnect, 40 MB verified); Flutter project without platform folders → APK; Flutter web + debug APK with APK structure check | see `ssh_host_tests.log` |
| Tested in the app (emulator) | adaptive plan → SSH host, consent dialog, remote Flutter APK build streamed to the IDE terminal, download cut by a network switch then **resumed**, 142,584 KB verified, APK SHA-256 identical to the host's, phone project unchanged; failure reported (template before the platform-folder fix); offline: guidance + Network settings (Android's Internet panel opened) + Retry finding the host after reconnecting; local Go build in airplane mode | screenshots in `adaptive-build-b11/` |
| Full Flutter suite | 232 passed, 10 skipped, 1 failed (`debug_e2e_test.dart`, Node.js debugger, pre-existing since the import commit, unrelated) | two runs identical |
| Not tested | cloud provider (none configured), macOS / Windows hosts, iOS, native (non-Flutter) Android Gradle project, Flutter Linux desktop, npm web build, host-key mismatch and auth failure in the app (existing TOFU code, unchanged), physical phone | — |

Bugs found by these tests and fixed in this batch: probe killed by zsh glob semantics (POSIX sh
now runs it); `exec` swallowing the build wrapper's exit code; a remote build hung 22 minutes by
oh-my-zsh's update prompt under a pty (builds now run without a terminal, `DISABLE_AUTO_UPDATE`);
incomplete cancellation under zsh job control (whole tree killed); secret heuristic flagging code;
IDE Flutter template lacking platform folders; folder artifacts treated as files in local builds;
empty probe output read as "nothing installed" (now a probe failure with its output).

## 15. Emulator measurements

x86_64 emulator, Android 14, 2.5 GB RAM; build host = the test computer via 10.0.2.2.

| Measure | Value |
|---|---|
| Plan, cold, phone + host in parallel (Flutter APK) | 6.3 s (phone probe 1.9 s, SSH connect 3.3 s, host probe 3.0 s); 2.4 s after reconnecting |
| Plan, local Go target, probing only `go` | 2.3–3.2 s; first check after installing the app 24.9 s (cause not isolated; earlier all-tools probes after installs: 21.9–157 s) — bounded at 60 s, then reported |
| Plan offline | 1.4 s → "no place to build" with network guidance |
| Remote Flutter debug APK (in the app) | Gradle 26 s on the host; 146 MB download with one resume |
| SFTP throughput | ≈0.82 MB/s on the test computer (JIT test VM), the same for 16–255 KB chunks and for a raw exec stream: CPU-bound pure-Dart SSH crypto. In the release app the download rate was not isolated from the run |
| App memory (PSS) | 123–133 MB during planning and idle; **during an SSH download: not measured** (two attempts lost to the emulator's own system_server ANR / framework restart) |
| Temporary storage | one `.part` file per artifact being downloaded; remote workspace kept per project for incremental builds |

## 16. Remaining limitations

- No cloud provider: the abstraction exists, none is configured or tested.
- Only SSH hosts that run a POSIX shell are supported (Linux, macOS); Windows hosts need a POSIX
  layer (WSL, MSYS) — untested.
- SSH transfer is slow (pure-Dart crypto, ≈0.8 MB/s measured on the laptop): a 146 MB debug APK
  takes minutes; release builds (≈20 MB) are far smaller. Compression of folder artifacts is not
  implemented.
- The phone's first capability check after an install can take 25 s or more (bounded at 60 s);
  the cause is not isolated.
- Release signing is the host's responsibility; MOBSEC never sends keystores and does not verify
  signatures.
- The remote build runs with the host user's full permissions: no sandbox is claimed.
- Remote workspaces (`~/.mobsec-builds/<project>-<hash>`) are kept for incremental builds; no
  automatic cleanup policy beyond removing files deleted locally.
- The SSH profile screen's Test button saves the profile each time (pre-existing; duplicates seen).

## 17. Unverified environments

Physical phones (arm64) for the build feature; macOS (iOS/macOS targets), Windows hosts; real
cloud providers; native Android Gradle and Flutter Linux desktop targets; npm web builds; networks
other than the emulator's NAT. Screenshots show the test host's login name; text evidence uses
`<user>`.
