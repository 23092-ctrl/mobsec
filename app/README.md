# MOBSEC app (Flutter)

The Android app of MOBSEC. See the [project README](../README.md) for what it does, and
[docs/submission.md](../docs/submission.md) for how it is built.

```bash
flutter analyze
flutter test                                   # unit tests (the native tests skip without the library)
(cd ../core && cargo build --release -p mobsec-ffi)
LD_LIBRARY_PATH=../core/target/release flutter test test/mobsec_coach_test.dart   # real run 5 coach
flutter build apk --release --target-platform android-arm64
```

MOBSEC's own code is in `lib/mobsec/`. The rest of `lib/` (editor, terminal, Linux environment)
comes from MobCode, which is why the Dart package is still named `mobcode`: renaming it would
touch the imports of 38 files, the Android package `dev.mobcode.mobcode` and its platform
channel, for no change in behaviour. The installed app is `dev.mobsec.app`, labelled MOBSEC.
