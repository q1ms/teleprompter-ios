# Teleprompter for Video — iOS clone (premium unlocked)

A SwiftUI clone of the Play Store app **Teleprompter for Video** (Teleprompter for Video Ltd), built to be
compiled in the cloud on GitHub Actions and sideloaded from Windows with Sideloadly.
**Everything premium is unlocked** — there is no paywall.

## Features

| Area | What's in the app |
|---|---|
| Prompter | Camera preview (front/back), scrolling script panel, current paragraph highlighted green, rich-text formatting (bold / italic / underline / colours), mirror mode, adjustable font size, +/− speed, speed slider, play/pause, countdown (3/5/10 s), auto-stop at end, 3×3 grid, recording timer |
| Recording | AVCaptureSession → `.mov` saved in the app's Recordings folder (with audio), live recording indicator |
| Scripts | Unlimited scripts, unlimited length (the real free tier stops at 750 chars), rich-text editor, import `.txt` / `.rtf`, duplicate, delete, word/char count, read-time estimate |
| Editing (after recording) | Trim start/end, resize to portrait 9:16 / landscape 16:9 / square 1:1 / original, logo overlay from Photos (corner, size, opacity), text overlay (top/bottom), timed captions burned in, `.srt` export, background music (Ambient / Upbeat / Corporate) with volume, export to MP4, share sheet, save to Photos |
| Premium extras | **Eric AI script writer** (offline, template-based, 5 tones × 3 lengths), **Floating mode** (Picture in Picture teleprompter over other apps via `AVSampleBufferDisplayLayer`), captions, logo, music, unlimited scripts |

## Layout

- `Sources/` — all Swift code (`PrompterView`, `CameraController`, `ScriptText`, `ScriptsView`, `RecordingsView`, `VideoExporter`, `FloatingModeView`, `AIScriptWriter`, `SettingsView`, `Models`, `Store`, `TeleprompterApp`)
- `Resources/Music/` — three generated royalty-free WAV loops used for background music
- `Assets.xcassets/AppIcon.appiconset` — procedural app icon
- `project.yml` — XcodeGen spec (Info.plist generated from here)
- `.github/workflows/build-ipa.yml` — unsigned IPA build on `macos-15-intel`

## Build

Every push triggers the workflow; the unsigned IPA appears as the **Teleprompter-unsigned-ipa** artifact.

## Approximations vs the real app

- Captions are timed proportionally from the script and recording length (no speech recognition server).
- The AI writer is offline templates ("Eric"), no network / API key.
- Floating mode uses Picture in Picture with a rendered script, not an Android-style overlay.
- Camera resolution/frame-rate pickers, AE/AF lock, pinch-zoom and Bluetooth remote control are not implemented.

## Sideload

1. Open Sideloadly on the PC, drag `Teleprompter-unsigned.ipa`, enter Apple ID, Start, type the 2FA code.
2. First install: on the iPhone enable **Settings → Privacy & Security → Developer Mode**, restart, then trust
   **Settings → General → VPN & Device Management → Apple Development: your@email**.
3. Free Apple ID: 3 apps at once, 7-day signature. Bundle ID `com.q1ms.teleprompter` (different from HelloTest, so both can be installed).
