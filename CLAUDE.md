# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

A macOS Quick Look plugin for RED R3D video files. Quick Look is the macOS framework that generates thumbnails and previews shown in Finder, Spotlight, and the Quick Look panel (spacebar preview).

## Current state

The repository is in a pre-implementation state: only `README.md`, `LICENSE` (MIT), and a Swift/Xcode `.gitignore` are committed. No Xcode project, source files, or build configuration exist yet. When adding the initial scaffold, prefer the modern Quick Look extension model (`QLPreviewExtension` / `QLThumbnailExtension` app extensions inside a host app) over the deprecated `.qlgenerator` plugin bundle, unless there is a specific reason to target the legacy API.

## Domain notes for working in this repo

- **R3D** is RED Digital Cinema's proprietary raw video container. Decoding requires RED's **REDline** tools or the **R3D SDK** (closed-source, requires registration with RED). Neither can be vendored into the repository — any integration must download/link them at build time and document the manual setup step.
- Thumbnail/preview generators run inside a sandboxed XPC process with tight CPU/memory/time budgets. Decoding a full-resolution R3D frame is expensive; generators should request a low-resolution proxy frame (e.g. 1/8 or 1/16 scale) and bail out quickly on large files.
- File UTIs to claim: `com.red.r3d` (and historically the `.r3d` extension). Sidecar files (`.rmd`) may need to be considered when generating previews.

## Conventions

- The committed `.gitignore` is the standard Swift/Xcode template — keep `xcuserdata/`, `*.dSYM`, and `.build/` ignored. Do not check in `Package.resolved` unless the project adopts SwiftPM as its primary dependency manager.
- No build, lint, or test commands are defined yet. When the Xcode project is added, document the `xcodebuild` invocations (scheme, configuration, destination) here so future sessions don't have to rediscover them.
