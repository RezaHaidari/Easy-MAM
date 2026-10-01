# Easy MAM AI on iPhone and iPad

The iOS app is the same app as on the desktop: the same engine (FFmpeg, ONNX Runtime with Core ML,
llama.cpp with Metal, whisper.cpp, SAM 2.1), the same models and the same results. It adapts
to phones and tablets. iOS 26 or later; devices with 4 GB of memory or more.
Building: [building.md](building.md#ios-iphone-and-ipad).

## Layout

| Width | Navigation | Pages |
|---|---|---|
| Phone (compact) | Bottom bar; hidden on the video and image pages, which open full screen and swipe back | One column; the video page stacks player, timeline and a Script / Search / Keywords panel, and turning the phone gives the player the whole screen |
| iPad portrait, Split View (medium) | Rail | Stacked, like a narrow desktop window |
| iPad landscape (expanded) | Rail with labels | As on the desktop, with side panels |

- **Touch:** touch and hold opens the context menus, the same ones as right-click on the desktop.
  On an image, tap an object to select it; touch and hold adds another one to the selection.
- **iPad keyboards:** ⌘O imports, and the video and image shortcuts work.

## Importing

- **Add** offers two sources:
  - **Photos:** originals, without transcoding. HEIC and RAW photos are converted to high-quality JPEG, keeping their metadata.
  - **Files:** files and whole folders, including iCloud Drive; iCloud-only files are downloaded first.
- **Other ways in:** drag and drop from other apps (iPad and iPhone), "Open in…", Share and AirDrop.
- Everything is **copied into the app**, to `Documents/Imported`. The Files app shows it under "Easy MAM AI".
  Removing an item from the library deletes the copy.
- Every import is analysed automatically. Analysis that was interrupted (the app was closed or
  stopped by the system) continues the next time the app starts.

## Device tiers

iOS gives each app a memory limit well below the installed memory. The engine reads the actual limit
(`os_proc_available_memory`) and plans with it. The Models page marks what fits ("Runs on this device")
and recommends models per device:

| Device memory | Frame encoder | Speech | Vision-language model | Masks |
|---|---|---|---|---|
| 3 GB (iPhone SE 2nd gen; below the supported minimum) | SigLIP 2 Base | Whisper | Qwen3.5 0.8B (lite: short descriptions; safety flags from the frame encoder) | SAM 2.1 Tiny |
| 4 GB (iPhone 11, 12, SE 3) | SigLIP 2 Base | Whisper | Qwen3-VL 2B (Qwen3.5 0.8B for speed) | SAM 2.1 Tiny |
| 6 GB (iPhone 12 Pro – 14 Pro, 15) | SigLIP 2 Base | Whisper large-v3 turbo | Qwen3-VL 2B | SAM 2.1 |
| 8 GB+ (iPhone 15 Pro, 16, 17, M-series iPads) | SigLIP 2 Base | Whisper large-v3 turbo | Qwen3-VL 4B with the increased-memory entitlement, else 2B | SAM 2.1 |

On phones and tablets, only one large model is loaded at a time, and the 8-bit KV cache and fp16 text
encoder are on.

## Background, heat and battery

- While analysis runs, the screen stays on, and a system progress item shows it (iOS 26
  continued-processing task).
- **Leaving the app:**
  - If the system grants the GPU for background work (supported devices, paid-team entitlement),
    analysis continues.
  - Otherwise it pauses at a safe point and resumes when the app is opened again. iOS does not let
    apps use the GPU in the background.
- When the device reaches its critical temperature, analysis pauses until it cools down, and the
  Library says so.
- Model downloads use system background transfers, so they finish even if the app is closed. They
  use Wi-Fi only unless "Download models over mobile data" is on (Settings). Before downloading,
  the app checks the free space.

## Storage

| What | Where | Backed up to iCloud |
|---|---|---|
| Imported media | `Documents/Imported` (visible in Files) | yes |
| Models, analysis cache, posters | `Library/Application Support` | no (excluded) |

Paths are stored relative to the app's folders, because iOS moves an app's container when it is
updated.

## Privacy

Everything runs on the device. The only network use is downloading models. ONNX Runtime's mobile
package would send usage telemetry to Microsoft; the engine turns this off.
