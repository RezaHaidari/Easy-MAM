# Easy MAM AI on iPhone and iPad

The iOS app is the same app as on the desktop: the same engine (FFmpeg, ONNX Runtime with Core ML,
llama.cpp with Metal, whisper.cpp, SAM 2.1), the same models and the same results. It adapts
to phones and tablets. iOS 26 or later; devices with 4 GB of memory or more.
Building: [building.md](building.md#ios-iphone-and-ipad).

## First start

The app sets itself up: a setup screen downloads the best models for the device (see
[Device tiers](#device-tiers)).
- It shows overall progress and the time left.
- The parts are named by what they do (visual search, scene understanding, speech, object outlines),
  never by model name.
- It waits for Wi-Fi unless the user taps "Use mobile data", and checks the free space first.
- "Continue" opens the app once visual search is ready. The rest keeps downloading (system background
  transfers), with a progress chip in the Library.
- Files added meanwhile are analysed when the downloads finish.

## Simple by default, developer options on request

Everyday use shows the Library, Search, Activity and Settings:
- **Activity:** each file with a time-lapse of what was done to it and how long each step took.
- **Settings:** the basics.

Typing **ems developer** into the settings search turns on developer options:
- the Models page
- the engine log and the full process details in Activity
- the advanced settings (proxy, memory, performance, indexing, results)

A switch in Settings → Developer turns them off again. Choosing models by hand there stops the
automatic setup from changing them.

## Layout

| Width | Navigation | Pages |
|---|---|---|
| Phone (compact) | Bottom bar; hidden on the video and image pages, which open full screen and swipe back | See below |
| iPad portrait, Split View (medium) | Rail | Stacked, like a narrow desktop window |
| iPad landscape (expanded) | Rail with labels | As on the desktop, with side panels |

**Video page on a phone:**
- The player spans the width, with its controls over it.
  - Tap to show or hide them.
  - Double-tap the left or right half to skip 10 seconds.
  - The controls include a scrubber, speed and full screen.
- Below it, a slim timeline (pinch to zoom, drag to scrub), then the Script / Search / Keywords panels.
- Turning the phone (or full screen) gives the player the whole screen; the panels slide in from the side.
- While the keyboard is up, the player steps aside.

**Image page on a phone:**
- The image fills the page.
- Details, keywords and objects are in a sheet that can be pulled up.
- Tap an object to select it; touch and hold adds another.
- Double-tap zooms. When not zoomed, swipe sideways for the next or previous image.
- Mask options (show all, outlines, opacity) are behind one button.

**Library:**
- **All** shows every item in one grid.
- **Folders** shows them by the folders they are in: the Photos library with its albums, watched
  folders, and the folders of files added one by one.

## Files stay where they are

Nothing is copied into the app; it keeps only what it makes (thumbnails, analysis).

- **Photos:** items stay in the library.
  - The app reads them through PhotoKit.
  - While an item is analysed or viewed, its current version (edits included) is written to a cache.
    HEIC and RAW are converted to JPEG for the engine.
  - The cache is trimmed to about 2 GB.
- **Files app:** picked files and folders (On My iPhone, iCloud Drive, other providers) are used in
  place.
  - The app keeps a security-scoped bookmark to each.
  - iCloud-only files are downloaded when needed.
  - Files that move are followed.
- **Other ways in:** drag and drop, "Open in…" and the share sheet.
  - Files from the Files app are opened in place.
  - What other apps or AirDrop hand over only as a copy is kept in `Documents/Received`, which is
    visible in Files.
- **Only photos and videos for now.**

## Watching (Settings → Library sources, all off by default)

- **All photos and videos:** the whole Photos library, kept in step. New photos and videos are added
  and analysed; deleted ones leave the library.
- **Watched folders:** folders from the Files app, with their subfolders.
- Removing an item from a watched place keeps it out of the library. Stopping a source removes its
  items (the files themselves are never touched).
- Files added one by one leave the library when they are deleted.

Changes are noticed in four ways:
- while the app runs (Photos change notifications);
- when it comes back to the foreground;
- at launch;
- when the system wakes the app:
  - **refresh:** now and then, to find new and deleted files and make their thumbnails;
  - **processing:** while charging, also preparing new videos for search on the CPU.

When the app was not running for a task, a headless Flutter engine runs it. Describing the new files
waits until the app is opened, because iOS gives no GPU to background tasks.

## Device tiers

The automatic setup picks models by the device's memory class (catalog `auto` table). Each choice must
also fit the memory the system lets the app use; if it doesn't, the setup takes the next smaller one.

| Device memory | Frame encoder | Speech | Vision-language model | Masks |
|---|---|---|---|---|
| 4 GB (iPhone 11, 12, SE 3) | SigLIP 2 Base | Whisper base | Qwen3.5 0.8B (short descriptions; safety flags from the frame encoder) | SAM 2.1 Tiny |
| 6–8 GB (iPhone 12 Pro – 16) | SigLIP 2 Base | Whisper large-v3 turbo | Qwen3-VL 2B | SAM 2.1 Small |
| More than 8 GB (iPhone 17 Pro, M-series iPads) | SigLIP 2 Base | Whisper large-v3 turbo | Qwen3-VL 4B (falls back to 2B within a smaller app limit) | SAM 2.1 Small |

On phones and tablets, only one large model is loaded at a time, and the 8-bit KV cache and fp16 text
encoder are on.

## Background, heat and battery

- While analysis runs, the screen stays on, and a system progress item shows it (iOS 26
  continued-processing task).
- **Leaving the app:**
  - If the system grants the GPU for background work (supported devices, paid-team entitlement),
    analysis continues.
  - Otherwise it pauses at a safe point and resumes when the app is opened again.
- When the device reaches its critical temperature, analysis pauses until it cools down, and the
  Library says so.

## Storage

| What | Where | Backed up to iCloud |
|---|---|---|
| Your photos and videos | where they are (Photos, Files) | as before |
| Copies handed over by other apps | `Documents/Received` (visible in Files) | yes |
| The library (`library.db`, SQLite: millions of items, read a page at a time, with the full-text search index of every analysis) | `Library/Application Support` | yes |
| Models, analysis cache, posters, written-out Photos items | `Library/Application Support` | no (excluded) |

Paths inside the app are stored relative to its folders, because iOS moves an app's container when
it is updated.

## Privacy

Everything runs on the device. The only network use is downloading models. Photos access is asked for
only when the user adds from Photos or turns on watching. ONNX Runtime's mobile package would send
usage telemetry to Microsoft; the engine turns this off.
