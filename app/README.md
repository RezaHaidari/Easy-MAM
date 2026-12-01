# Easy MAM AI — desktop app

Flutter desktop UI (Windows, macOS, Linux) for the Easy MAM AI engine.

```
lib/
  main.dart            bootstrap: data folder, engine, providers
  app/                 app shell: theme, router, DI providers, engine config builder
  core/                small shared helpers (JSON store, paths, formatting)
  domain/              entities + interfaces (AnalysisEngine, MediaPlayer, repositories)
  data/                implementations: native/fake engine, file repositories,
                       model downloader, exporters, media_kit player
  features/            library, workspace (player + timeline + search), models, settings
  shared/widgets/      reusable UI pieces
  l10n/                strings: edit the fragments in l10n/src/*.arb, then
                       `dart run tool/merge_arb.dart && flutter gen-l10n`
```

Run:

```sh
flutter run -d linux                               # real engine (builds the C++ core)
EMAI_FAKE_ENGINE=true flutter run -d linux         # simulated engine, no models needed
EMAI_DATA_DIR=/tmp/emai flutter run -d linux       # keep data in another folder
```

Tests: `flutter test` (unit + widget tests with the fake engine and in-memory
repositories). After editing `../config/`, run `../scripts/sync_assets.sh`.

See [`../docs/building.md`](../docs/building.md) for platform prerequisites.
