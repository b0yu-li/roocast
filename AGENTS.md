# AGENTS.md — Roocast

> A native macOS launcher. Fast by default. Light by design.

---

## Development Rules

### NO VIBE CHECKING

**When debugging, NEVER guess or assume. ALWAYS:**
1. Add logging to see what's actually happening
2. Read the code to understand the data flow
3. Test with concrete evidence, not assumptions
4. If something doesn't work, trace it from the source

**Never say "it should work" without proof. Show the logs.**

---

## Mission

Replace Raycast with a **native macOS app** that delivers instant responsiveness while consuming fewer resources than the apps it launches. Roocast exists because a launcher should never itself be the thing slowing you down.

---

## Core Philosophy

### 1. Native Means Native

- **Swift & SwiftUI only.** No Electron, no web views, no React Native, no "native-ish" wrappers.
- We use Apple's frameworks the way Apple intends: `NSPanel` for the launcher window, `AppKit` for window management, `SwiftUI` for the UI layer, `Combine` for reactive data flow.
- We do not fight the platform. We embrace macOS conventions, system fonts, system materials, and system behaviors.

### 2. Performance Is a Feature

- **Cold launch to interactive: < 200ms.** The window must appear before the user finishes their keystroke.
- **Hot launch (cached): < 50ms.** Instant. No perceptible delay.
- **Memory ceiling: 50 MB.** Hard limit. We profile, we measure, we optimize. Every allocation is justified.
- **Zero jank.** 120fps on ProMotion displays. No dropped frames during scroll, no stuttering during search.

### 3. Less Is More

- **Focused scope.** A launcher launches things, keeps a light clipboard history, and offers a few built-in window snaps. It does not manage your calendar, your CRM, or your soul.
- **No plugin marketplace.** Extensions are built-in or not supported. Complexity is the enemy of performance.
- **No network calls for core functionality.** Everything the launcher needs lives on-device. Extensions that need the network are opt-in and async.
- **No telemetry.** We don't track you. We don't phone home. Your keystrokes and clipboard are yours.

### 4. Resource Consciousness

- **Every byte matters.** We measure RSS, not just allocations. Instruments is a daily tool, not a debugging afterthought.
- **Lazy everything.** Load extensions on demand. Cache aggressively but with bounded memory. Evict proactively.
- **No background daemons.** One accessory process owns global hotkeys and clipboard monitoring — no menubar icon, no extra helpers, no wake-on-network.
- **Sleep-friendly.** When macOS sleeps, we sleep. No wake-on-network, no prevent-idle assertions.

### 5. macOS Citizenship

- **Follow the HIG.** System font, system colors, system spacing. If it looks like it belongs, it belongs.
- **Respect the user's Mac.** Don't fight Dark Mode. Don't fight accessibility settings. Don't fight window management.
- **Accessibility first.** VoiceOver, keyboard navigation, Dynamic Type — not afterthoughts, not "nice to haves."
- **Sandbox-friendly.** We aim for App Store compatibility. Sandboxing is a constraint we design for, not work around.

---

## Architecture Principles

### Layered Design

```
┌─────────────────────────────────┐
│         SwiftUI Views           │  ← Thin, declarative, no business logic
├─────────────────────────────────┤
│        ViewModels (Combine)     │  ← Reactive state, search, filtering
├─────────────────────────────────┤
│         Core Services           │  ← App discovery, clipboard, extensions
├─────────────────────────────────┤
│       System Integration        │  ← NSPanel, Accessibility, global hotkeys
└─────────────────────────────────┘
```

### Key Decisions

- **No singleton god objects.** Services are injected, testable, replaceable.
- **Value types over reference types** where possible. Structs are cheap to copy and impossible to retain accidentally.
- **Async/await over callbacks.** Modern Swift concurrency. No completion handler pyramids.
- **Protocol-oriented extensions.** Every extension point is a protocol. Implementations are swappable.
- **No global mutable state.** If two parts of the app need to share data, they do it through explicit channels.

---

## Performance Budget

| Metric                  | Budget    | Measurement Method        |
| ----------------------- | --------- | ------------------------- |
| Cold launch             | < 200ms   | `DYLD_PRINT_STATISTICS`   |
| Hot launch              | < 50ms    | Instruments (App Launch)  |
| Memory (idle)           | < 20 MB   | Instruments (Allocations) |
| Memory (active search)  | < 50 MB   | Instruments (Allocations) |
| Search latency (p50)    | < 5ms     | Custom signposts          |
| Search latency (p99)    | < 20ms    | Custom signposts          |
| Scroll FPS              | 120fps    | Core Animation instrument |
| Binary size             | < 10 MB   | `size` command            |

---

## Development Rules

### For AI Agents and Humans Alike

1. **Measure before you optimize.** Instruments first, opinions second.
2. **Every PR includes a memory check.** If it regresses memory by > 2MB, it needs justification.
3. **No force-unwraps in production code.** `guard let` or `??` with a sensible default.
4. **Tests are not optional.** Core services have unit tests. UI has snapshot tests. Full strategy: [`docs/TESTING.md`](docs/TESTING.md).
5. **Commit messages explain why, not what.** The diff shows what.
6. **If you add a dependency, justify it.** Every SPM package is a liability. Prefer the standard library.
7. **Profile on real hardware.** Simulators lie. Test on the oldest supported Mac.
8. **Dark Mode and Light Mode are both first-class.** Test both. Always.
9. **Keyboard-first design.** Every action reachable without a mouse. This is a launcher, after all.
10. **When in doubt, do less.** Remove features before adding optimizations.
11. **No shipping identity in committed source.** Bundle id, Apple Team ID, product-site hostnames, update Ed25519 public/private keys, and similar packaging secrets belong in gitignored `Scripts/identity.env` and maintainer-local notes outside this public tree. They are stamped into Info.plist at package time (`release.sh` / `dev-install.sh`). Do **not** hardcode them in Swift, committed scripts, tests (use `example.com` / ephemeral keys), or public docs. Agents must not reintroduce scrubbed values into the public tree.
12. **Concrete ACs before code; TDD for the behavior.** For non-trivial UX/behavior work: (a) write explicit acceptance criteria and lock them with the user when ambiguous; (b) extract pure, testable rules (layout math, parse, scoring, drag geometry) and write failing tests that encode those ACs; (c) implement until green; (d) only then wire AppKit/SwiftUI. Do **not** jump straight to panel/view tweaks when the rule can live in a pure module. If ACs are missing, ask — do not invent and ship silently. Details and pyramid: [`docs/TESTING.md`](docs/TESTING.md).

---

## What Roocast Is

- **Launcher** — ⌘Space or ⌥Space summons app/folder search (global hotkey; setup can give ⌘Space to Roocast and turn Spotlight’s shortcut off). Optional open at login. Settings: ⌘, while the launcher or clipboard panel is key. `reset launcher position` puts the panel back on its default centered, near-top origin. On-device frecent + recent query terms steer ranking (Smart Ranking); still no phone-home telemetry.
- **Clipboard history** — ⌘Esc summons recent pasteboard items (global hotkey, same process). Text + images (Finder image files as path pointers — not copied into Application Support; inline PNG/TIFF → owned PNG blobs; paste publishes fileURL, not image bytes); list + preview split pane; no OCR / non-image file gallery yet.
- **Calculator (math)** — type an expression (`2+2`, `sqrt(9)`, `10% of 50`); a lead result row appears; Enter copies the plain answer. Footer and ⌘K say Copy on that row. Tinycast-inspired, math-only (no units/currency/history yet).
- **Countdown (ad-hoc)** — type `tim` + Tab to lock `timer` (or `countdown`), then a duration (`2h`); Enter starts a compact floating pill (draggable; overlay × on hover at the top-left corner). One active countdown; Esc does not cancel; sound when done.
- **Zoxide jump** — type `z <keywords>` (e.g. `z downloads`); best frecent match via the `zoxide` CLI opens in Finder on Enter. Requires `zoxide` on the Mac (Homebrew path resolved explicitly for GUI apps).
- **Window snap (minimal)** — built-in commands for left / right / top / bottom half, first third / last two thirds, move to top / bottom / left / right (keep size, flush to edge), center (keep size, place on the display midpoint), maximize (fill visible frame in the current Space — not macOS fullscreen) / reasonable size (~60% centered, Tinycast-style). Accessibility. Grow only with deliberate, small additions.
- **Text expander (PoC)** — system-wide `$time` (Tinycast-style CGEvent tap). Settings toggle, on by default. Formats: `yyyy-MM-dd HH:mm`, `yyyy-MM-dd`, or `HH:mm`. Off tears down the listener. Accessibility. No snippet UI / marketplace yet.
- **App toggle (hyper-like)** — Left Control + key chords from `~/.config/roocast/bindings.toml` show/hide a few apps (e.g. Left Control+T → Ghostty). Swallows the chord. Accessibility. Not a full Hyper key remapper.
- **Appearance** — type `dark` / `light` / `toggle appearance` to set or flip the system theme. SkyLight (`SLSSetAppearanceThemeNotifying`); no Automation prompt. Does not change the automatic appearance schedule.

## What Roocast Is NOT

- Not a full window manager (no tiling layouts, grids, or multi-monitor choreography — use Rectangle or Magnet for that)
- Not a full calculator suite (math only — no unit/currency conversion or calc history UI yet; Tinycast does those)
- Not a full timer / Pomodoro suite (ad-hoc one-shot countdown island only — hover × to cancel; no Esc-cancel, history, presets marketplace, or multiple concurrent timers)
- Not a full snippet manager (PoC `$time` only — no editor, sync, or Raycast import yet)
- Not a zoxide UI / DB editor (CLI match only — no interactive picker, import, or score editing)
- Not a Hyper key / Karabiner replacement (a few Left-Control app toggles only — no caps-lock remap or system-wide layers)
- Not a workflow automator (use Shortcuts or Keyboard Maestro)
- Not a replacement for Spotlight's file search (use HoudahSpot or find)

Roocast is a **launcher with clipboard history, quick math, ad-hoc countdown island, zoxide jumps, light window snap, a system appearance toggle, a minimal text expander, and a few Left-Control app toggles**. It launches apps, finds files, runs commands, recalls what you copied, evaluates expressions, can start a one-shot countdown pill, jumps to frecent folders via `z`, can pin a window to a half / third / fill the Space / center it / reasonable size, can set or flip light/dark, expands `$time`, and can toggle Ghostty-class apps from a TOML config. That's it.

---

## Tech Stack

| Layer              | Technology                          |
| ------------------ | ----------------------------------- |
| Language           | Swift 6+ (strict concurrency)       |
| UI Framework       | SwiftUI + AppKit (NSPanel bridge)   |
| Min macOS Version  | macOS 14 Sonoma                     |
| Build System       | Xcode 16+ / Swift Package Manager   |
| Testing            | XCTest + Swift Testing              |
| CI                 | GitHub Actions                      |
| Distribution       | Open-source freeware (MIT) — notarized DMG + brew tap (`docs/DISTRIBUTION.md`) |

---

## Project Structure (Planned)

```
roocast/
├── AGENTS.md              ← You are here
├── Roocast.xcodeproj
├── Roocast/
│   ├── App/               ← App entry point, lifecycle
│   ├── UI/                ← SwiftUI views, materials, components
│   ├── Core/              ← Search engine, app discovery, clipboard store
│   ├── Extensions/        ← Extension protocol + built-in extensions
│   ├── Services/          ← Window management, hotkeys (⌘Space or ⌥Space / ⌘Esc), accessibility
│   └── Resources/         ← Assets, localization
├── RoocastTests/
├── RoocastUITests/
└── Packages/              ← Local SPM packages for modularity
```

---

## Getting Started

```bash
# Local day-to-day (Apple Development signing)
./dev-install.sh

# Or: swift build / open in Xcode if you maintain an xcodeproj
swift build -c release
```

Public install (end users):

```bash
brew tap b0yu-li/roocast && brew trust b0yu-li/roocast && brew install --cask roocast
```

### Shipping (agents)

Before changing distribution, read **`docs/DISTRIBUTION.md`**. This public repo covers the app build, leak audit, and `Scripts/release.sh`. A full publish (R2 upload, Homebrew tap bump, product-site deploy, proxy fallbacks) is a maintainer operator loop documented outside this tree. **Never** put product-site hostnames, proxy URLs, or shipping secrets in GitHub-facing docs or the Homebrew tap — site may link to GitHub, not the reverse. Never commit notary keys or account emails.

---

## License

**MIT** — see [`LICENSE`](LICENSE). Open-source freeware: source on GitHub; install via the Homebrew tap above.

---

*Roocast: Because your launcher shouldn't need a launcher.*
