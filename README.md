<p align="center">
  <img src="Resources/icon.png" width="128" height="128" alt="apple-musicanalysis-mcp icon: rounded vertical bars forming a waveform with a needle on the beat, teal to green">
</p>

# apple-musicanalysis-mcp

A local MCP server, written in Swift on Apple's Music Understanding framework, that lets Claude analyse an audio file: rhythm, key, loudness, pace, structure and instrument activity. It ships as a Claude extension, and each of its 3 tools is a permission switch in Claude.

*No network. No Apple events. Nothing leaves your Mac.* The analysis is Apple's: this server only validates arguments, bounds what a call returns and says which file refused. It computes nothing of its own.

Not affiliated with or endorsed by Apple Inc.

## Tools

| Tool | Effect | What it does |
|---|---|---|
| `musicanalysis_status` | read | Names the folders this server reaches and what it can do in each, the analysis types, the paging limits and the time limit of a call. It opens no folder, reads no file and starts no analysis. |
| `musicanalysis_analyze` | read | Analyses one audio file with `MusicUnderstandingSession.analyze(for:)`, running only the `analysisTypes` given. Every array comes back as Apple produced it, one page at a time, with every time in seconds. It writes nothing. |
| `musicanalysis_export` | create | Analyses one audio file and writes the whole `SessionResult`, as Apple encodes it, to one new JSON file in `~/Downloads`. It never overwrites a file. |

`analysisTypes` is required and is a non-empty subset of `rhythm`, `key`, `loudness`, `pace`, `structure` and `instrumentActivity`. A type not asked for is not computed and comes back `null`.

### What a result holds

- **rhythm**: `beats` and `bars` (start times) and `beatsPerMinute`, which may be `null`.
- **key**: `ranges`, each a time range with a `tonic` (17 spellings, `cSharp` and `dFlat` kept distinct) and a `mode` (`major` or `minor`).
- **loudness**: `integrated` and `peak`, each `{time, value}` (LUFS and dB); `momentary` (400 ms window) and `shortTerm` (3 s window), both in LUFS and advancing 100 ms.
- **pace**: `ranges` with a value in perceptual events per minute. It is not BPM.
- **structure**: `sections`, `segments` and `phrases`, all time ranges.
- **instrumentActivity**: for `vocal`, `drum`, `bass` and `other`, `ranges` (`null` when the framework gives none) and `activity`, values from 0.0 to 1.0.

### Paging

`musicanalysis_analyze` returns 20 entries of each array (`limit` 1 to 50, `offset` to skip). Nothing is averaged or reduced. When an array holds more, the first lines name it, say how many exist and give the `offset` of the next page. The result of the last analysis is kept in memory, keyed by file, modification date and types, so the next page does not run the analysis again. Five minutes of audio gives about 3,000 `momentary` and 3,000 `shortTerm` values and a JSON of about 4 MB: `musicanalysis_export` is the way to get a full curve.

### Time

Measured with a generated 60-minute file inside the sandboxed, signed binary, with all six types: 57 seconds, and a 48 MB export. A call is cancelled after 170 seconds with an error, and the framework's `cancel()` is called; at that speed a file longer than about two and a half hours needs fewer types or a shorter file. The first analysis by a newly built and signed binary is much slower (39 seconds for 30 seconds of audio; the same file took 1 second in a later process), so the first call after an install can be long.

## Install

### Requirements

- An Apple silicon Mac on macOS 27 or later
- Xcode 27.2 or later (Swift 6)
- A code-signing identity. Ad-hoc signing works too, but then macOS re-asks for folder permission on every rebuild. See what you have with `security find-identity -v -p codesigning`.

### Build and install

Run `./scripts/pack.sh` from the repository folder. It builds the release binary for Apple silicon, signs it and writes `dist/apple-musicanalysis-mcp.mcpb`. Set `MCPB_SIGN_IDENTITY` to a certificate's name or hash to keep permissions across rebuilds. Then open the file with Claude Desktop.

## What it can reach

The server runs inside the macOS App Sandbox, and the sandbox, not the server's own code, decides which files it can reach. It has no setting for folders.

- It can read `~/Desktop`, `~/Documents`, `~/Code`, `~/Downloads` and `~/Music`: audio to analyse. `~/Music` is open through the standard entitlement `com.apple.security.assets.music.read-only`, `~/Downloads` through `com.apple.security.files.downloads.read-write`, and Desktop, Documents and Code are read-only home-relative exceptions.
- It creates new files only in `~/Downloads`: the JSON of `musicanalysis_export`, written to a temporary `.partial` name and moved into place. It never overwrites or deletes anything, except the temporary file it made.
- It has no network entitlement and sends no Apple event.

The permission macOS asks for is the Files & Folders one, the first time a call reaches `~/Desktop`, `~/Documents` or `~/Downloads`. `~/Code` and `~/Music` are not behind that permission and ask for nothing. If the answer was no, turn the folder on under System Settings → Privacy & Security → Files & Folders → `apple-musicanalysis-mcp` (add the server with + first if it is not listed); it takes effect at once. Before macOS 27.3 that list cannot be edited, and the only way is Full Disk Access, which is the whole disk.

An error says which of two things refused a path. A refusal by macOS (the sandbox or the privacy permission) names the folders above and says what to do. An ordinary permission error (the file's own mode) says so, and System Settings is not the fix. `musicanalysis_export` checks that it can create a file in the output folder before it starts the analysis, so a refused folder costs no analysis time. `musicanalysis_status` opens no folder, so it never shows a permission dialog, and the server shows none at launch either.

## Log

Every call is logged to `~/Library/Logs/codes.eneko.mcp/apple-musicanalysis-mcp-<date>.jsonl`, one JSON object a line, readable by your account only and kept for 90 days. A line holds the time, the server and its version, the tool, its effect, the kind of object, the file name and path of the audio file and of the output file the call names (names cut to 60 characters), how many there were, the outcome, the kind of error and the duration. It never holds an analysis or any other argument.

## Install

### Requirements

- An Apple silicon Mac on macOS 27 or later
- Xcode 27.2 or later (Swift 6)
- A code-signing identity. Ad-hoc signing works too, but then macOS re-asks for folder permission on every rebuild. See what you have with `security find-identity -v -p codesigning`.

### Build and install

Run `./scripts/pack.sh` from the repository folder. It builds the release binary for Apple silicon, signs it with the entitlements in `Resources/entitlements.plist`, checks the sandbox and the tools, copies the icon and writes `dist/apple-musicanalysis-mcp.mcpb`. Set `MCPB_SIGN_IDENTITY` to a certificate's name or hash to keep permissions across rebuilds. Then open the file with Claude Desktop. The icon in `Resources/icon.icon` is drawn for this server with Icon Composer, and `Resources/icon.png` is its render.

## Known limits

- **Local files only.** The framework does not support HTTP live streams, and refuses audio protected by DRM (`hasProtectedContent`). A file it cannot read is reported as `invalidAsset`.
- **Fixed set of results.** The framework reports no verse or chorus labels, confidence values, chords, melody, time signature, genre, or instruments beyond the four above.
- **Not exposed:** `init(audioProvider:)`, which needs live audio buffers, and `loudnessResults`, which streams measurements the full result already holds. There is no progress property, so a call returns only when the analysis is done or cancelled.
- **Silence has no finite loudness.** The framework reports minus infinity for it: `musicanalysis_analyze` shows `null`, and the export file holds the text `-Infinity`.
- **The export is Apple's encoding.** A time is a `CMTime` (`value`, `timescale`, `flags`, `epoch`), and the file may hold members the framework adds, such as `structurePredictions`.
- **Not exercised:** audio longer than the 60-minute generated file; real recordings (every trial used generated audio); a file with DRM; a network volume or removable disk.
- **Run against the packed, signed and sandboxed server, with invented data:** `initialize`, `tools/list`, a wrong argument, a missing argument, `musicanalysis_status`, and a file outside the five folders (refused by macOS, naming the folders). The refusal of an export whose output folder cannot be written, before any analysis, is covered by a test on a read-only temporary folder, not by the packed server.
- **Not run:** a read or a write in `~/Desktop`, `~/Documents`, `~/Downloads` or `~/Music` through the packed server, so the macOS permission dialog, `com.apple.security.assets.music.read-only` and `com.apple.security.files.downloads.read-write` were not seen working, and no analysis ran in this package. The sandboxed analysis times above were measured on a generated file by a signed build of the same analysis code.

## Development

```bash
swift build
swift test
```

The tests run against an in-memory store and never analyse audio. `ConversionTests` and `SystemStoreTests` decode invented `SessionResult` JSON through Apple's own `Codable`, and `SystemStoreTests` runs the path, probe and file-writing code on a throwaway folder in the temporary directory that each test deletes. `FolderTests` holds the entitlements, the usage descriptions and the manifest to what this README says, and checks that a log line holds no analysis. CI also runs `scripts/pack.sh`, which checks that the embedded `Info.plist` survives linking and signing and that the binary is arm64 alone and sandboxed, and a step that checks the version agrees across `manifest.json`, `Info.plist` and `Server.swift`.

`PathScope` turns a string into a `ScopedPath` (read) or a `WriteScopedPath` (write), or refuses; nothing else can create either, so a read path cannot be used where a write destination is required. It canonicalises the path and opens a source to tell which refusal it was (`EPERM` is macOS, `EACCES` the file's own mode); it limits no folder, because the sandbox does.

## Licence

MIT. Not affiliated with or endorsed by Apple Inc.
