# RED Footage Quick Look

Modern macOS Quick Look support for RED **`.r3d`** (REDCODE RAW) footage —
press Space on a clip in Finder and get a useful preview instead of a blank
icon.

Built for **macOS 26 Tahoe and later** using the current extension
architecture (the old `.qlgenerator` plug-in API is long gone):

- **Thumbnail extension** (`QLThumbnailProvider`) — Finder and Quick Look
  thumbnails: a film-strip card with the clip identity (`A001 · C002`),
  resolution, frame rate, and container version.
- **Preview extension** (data-based `QLPreviewProvider`) — a dark,
  RED-accented metadata panel: clip / reel / camera / shoot date, resolution,
  frame rate, frame count, duration, audio, file size, and an atom census of
  the container.
- **Host app** — one-time setup instructions plus a drag-and-drop clip
  inspector that shows exactly what the extensions will display.

## Install

1. Open `RED Footage QuickLook.xcodeproj` in Xcode 26 or later and build/run
   the *RED Footage QuickLook* scheme (signing defaults to *Sign to Run
   Locally*, so no team is required).
2. Launch the app once so macOS registers the extensions.
3. Enable both extensions in **System Settings → General → Login Items &
   Extensions → Quick Look** (the app has a button that takes you there).
4. Select any `.r3d` file in Finder and press Space. If Finder shows a stale
   icon, `qlmanage -r && qlmanage -r cache` forces a refresh.

Or from the command line:

```sh
xcodebuild -scheme "RED Footage QuickLook" -configuration Release build
```

## What it reads (and how)

RED's REDCODE codec is proprietary, and the official **R3D SDK** cannot be
redistributed in an open-source repo. So this project parses what the file
itself gives away, with no RED code involved:

- **Container atoms** — R3D files are a sequence of QuickTime-style atoms
  (big-endian 32-bit size + four-character tag). The first atom is `RED1`
  (RED ONE era) or `RED2` (DSMC2 / KOMODO / V-RAPTOR era). The parser walks
  the atom tree, counts `REDV` video frames and `REDA` audio blocks, and
  reads the `RDVO` frame-offset index for an exact frame count when present.
- **`RED1` header** — resolution, frame rate, audio channel count, and the
  original recorded file name live at known offsets (layout per FFmpeg's
  `r3d` demuxer). `RED2` is undocumented, so those fields come from
  best-effort string scanning instead.
- **Naming convention** — `A001_C002_0502A6_001.R3D` decodes to camera A,
  reel 001, clip 002, shot May 2, clip ID A6, segment 001.

### Real frame decodes (optional, bring your own SDK)

Decoding actual REDCODE frames requires the [RED R3D SDK](https://www.red.com/download/r3d-sdk)
(free, but license-gated). The rendering seam is a single function —
`R3DThumbnailRenderer.draw(in:size:info:fileName:)` — so wiring the SDK in
means: wrap `R3DSDK::Clip` + `DecodeVideoFrame` in a small Objective-C++
shim, decode frame 0 to a bitmap, and draw that instead of the slate card.
Everything else (metadata panel, thumbnails, project structure) stays as-is.

## Project layout

```
Sources/
  App/                 SwiftUI host app (setup + clip inspector)
  PreviewExtension/    Quick Look preview (HTML metadata panel)
  ThumbnailExtension/  Finder thumbnails
  Shared/              R3D container parser, renderer, HTML builder
Config/                Info.plists and entitlements
```

The project uses Xcode's file-system-synchronized groups, so files added to
these folders join the right targets automatically.

## Notes

- The `.r3d` type is declared as an imported UTI (`com.red.r3d`) conforming
  to `public.movie`. If REDCINE-X Pro is installed it may own the type and
  provide its own preview; macOS picks one provider per type.
- Multi-segment clips (`_001`, `_002`, …) each get their own preview; the
  segment number is shown in the panel.
- RED, REDCODE, and R3D are trademarks of RED Digital Cinema. This project
  is unaffiliated and ships none of RED's code.

## License

MIT — see [LICENSE](LICENSE).
