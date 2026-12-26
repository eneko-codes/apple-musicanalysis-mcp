# CLAUDE.md

## Data rule

The server reads audio files in the five folders the sandbox opens and writes one JSON file per export in `~/Downloads`, never over an existing file.

**Tests run against fakes**: `FakeStore` and JSON invented for the test; `SystemStoreTests` also uses a throwaway folder in the temporary directory and analyses no audio. Never the owner's music, and never out of convenience.

**Debugging against a real file is the owner's call, not yours.** Ask in chat as an explicit choice they can pick, saying exactly which file you would analyse and what it would create. A yes covers that run only. Generated audio (a synthetic WAV made in a scratch folder and deleted afterwards) needs no question.

## What this is

A server over Apple's Music Understanding framework (`MusicUnderstandingSession`, `analyze(for:)`, `cancel()`, `SessionResult`). No network.

## Design

- Three tools: `musicanalysis_status`, `musicanalysis_analyze` (read) and `musicanalysis_export` (write). One switch, one kind of effect.
- The server has no analysis logic. It converts `CMTime` to seconds, pages each array as Apple returned it and never averages or downsamples.
- `analysisTypes` is required, because `analyze()` runs all six. `AnalysisType` and `Instrument` have no `init(rawValue:)` and no `allCases`: `AnalysisKind` maps the names by hand.
- A session can be analysed once and is not reusable after `cancel()`: `SystemMusicAnalysisStore` makes one per call and keeps the last `SessionResult` keyed by path, modification date, size and types.
- Time: `ToolCatalog.callTimeout` (170 s) abandons a call with an error; the task cancellation handler calls `session.cancel()`. A generated 60-minute file took 57 s inside the signed sandboxed binary with all six types; the first analysis of a newly signed binary adds about 35 s.
- Paging: `limit` 1 to 50, default 20, applied to every array; `ToolStandard.fitting` halves it for a page too wide, and the notices describe what was shown.
- Folders: the sandbox is the only limit on a path. `Folders` names the five folders and `FolderTests` holds them to the entitlements (`~/Music` through `com.apple.security.assets.music.read-only`, `~/Downloads` through `files.downloads.read-write`, three read-only home-relative exceptions). `PathScope` only canonicalises, opens a source to tell which refusal it was (`EPERM` is macOS, `EACCES` the file's own mode) and checks that an output does not exist. It follows Finder aliases with `FinderAlias` before the resolver sees the path: every alias of a source, and only those of the parent folders of an output. `musicanalysis_export` creates and removes an empty probe file in the output folder before it analyses, so a refused folder costs no analysis time, then writes to a temporary name and moves it into place, so it can never replace a file.
- The objects of a call are the `path` and `output_path` it names, by file name and path, found by `MusicAnalysisTools.files`; the log never holds an analysis.
- Errors: `MusicUnderstandingError` is reported by case name.

## Commands

```bash
swift build
swift test
./scripts/pack.sh
```

## Version

`extension/manifest.json`, `MusicAnalysisMCPServer.version` and `CFBundleShortVersionString` must agree; `VersionTests` checks them. The text the model reads is code: update the descriptions, the manifest and the README with the behaviour.

## Diagnostics

Logs go to stderr through `Diagnostics`. stdout is the JSON-RPC stream: never `print`. Log a fixed event, the tool name, the error's kind and a duration; never an argument, a path or a result.
