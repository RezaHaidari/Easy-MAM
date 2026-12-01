# Screen parity: web vs app

Compares the web app (Next.js, Modern skin) with this app screen by screen, pixel by pixel.
Both sides sign in to the same mock MAM API, shoot the same routes at the same sizes and themes,
and `diff.mjs` puts web | app | diff side by side in `parity/report.html`, worst screen first.

## Run it

```bash
tool/parity/run.sh
```

From `app/`. It starts the web app and the mock API (Cloud mode) from the web checkout, runs the
web shoot (Playwright), the app shoot (`integration_test` on macOS), then the diff. A full run
(25 routes × 4 viewports × 2 themes) takes about 20–30 minutes; most of it is the web shoot.

```bash
tool/parity/run.sh --web      # web shoot only, then diff
tool/parity/run.sh --app      # app shoot only, then diff (e.g. after an app change)
tool/parity/run.sh --diff     # diff what is there
PARITY_ONLY=search,asset PARITY_VIEWPORTS=1280x800 PARITY_THEMES=dark tool/parity/run.sh --app
```

A filtered run replaces only its own pictures; a full run starts clean. `PARITY_OPEN=1` opens
the report when done.

| Variable | Default | |
|---|---|---|
| `WEB_DIR` | `~/projects/easy-mam-web-interface-2/.claude/worktrees/v4-ui-new-api` | Web checkout with `tests/visual/parity.spec.ts` and `node_modules` |
| `PARITY_WEB_PORT` / `PARITY_MOCK_PORT` | `5185` / `5186` | Kept off a `npm run dev:mock` on 5175 / 5176; already running servers on these ports are reused |
| `PARITY_ONLY` / `PARITY_VIEWPORTS` / `PARITY_THEMES` | all | Comma-separated route names, viewport names, themes |

Needs: Node, Google Chrome (Playwright's `chrome` channel), Flutter with macOS desktop, and the
native core built once (`scripts/build_core.sh macos`; a worktree without it borrows the main
checkout's dylibs).

## Pieces

- `parity/routes.json`: viewports (1024×768, 1280×800, 1440×900, 393×852@3x), themes, and
  routes. A route has a `name` (file name), a `path` used on both sides (`appPath` overrides it
  for the app) and optional `steps` run after the page settles (open filters, select, a dialog);
  `webSteps` / `appSteps` replace them on one side. The `$comment` there lists the step forms.
- `parity/masks.json`: regions blanked in both pictures before the diff (version number, video
  frames, clocks). CSS pixels, scaled by the viewport's dpr; negative x / y count from the
  right / bottom edge.
- Web: `tests/visual/parity.spec.ts` + `playwright.parity.config.ts` in the web repo (branch
  `parity-harness`). Theme through `mam-theme` / `mam-skin=apple` in localStorage before boot,
  fixed clock (`PARITY_NOW`, set by run.sh), reduced motion, animations and carets off, Next's dev
  badge hidden. Output `parity/web/<route>-<w>x<h>-<theme>.png`.
- App: `integration_test/parity_test.dart`. The test harness's providers (fake engine and
  player, in-memory settings), signs in through `CloudAccount.signIn()` with the sign-in sheet
  replaced by following the mock's redirect, sets the surface size and DPR (iOS look on the phone
  size, macOS otherwise), animations off, and navigates with `GoRouter.go`. Output
  `parity/app/<same name>.png`. Routes the app has no match for, error pages and steps it cannot
  follow are skipped and listed in `parity/app/_skipped.json` (shown in the report under
  “Not compared”); redirects are shot and noted.
- `diff.mjs`: pixelmatch, threshold 0.1. Pass under 0.5 % mismatch on desktop, 1 % on the phone.
  Pictures of different sizes are compared on the larger canvas, the uncovered part counting as
  different. Writes `parity/diff/`, `parity/report.html` and `parity/report.json`.

Run the app shoot by hand:

```bash
flutter test integration_test/parity_test.dart -d macos --dart-define=SERVER=http://localhost:5186 --dart-define=PARITY_DIR=$PWD/parity
```

## Notes

- The mock's state lives in memory: both shoots see the same data as long as the steps only look
  (no step should create, move or delete).
- The app's player is the test harness's fake (a black box): mask the video area of player
  screens in `masks.json`.
- The app follows the device clock; the web's is fixed at the run's start, so relative dates
  match within the run.
