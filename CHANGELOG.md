# Changelog

All notable changes to Dictidy. Format: [Keep a Changelog](https://keepachangelog.com/);
versioning: [SemVer](https://semver.org/).

**Release flow:** the section for a version below is published verbatim as that version's GitHub
Release notes and shown in the app's "Update available" screen. To cut a release: move items from
**Unreleased** into a new `## [X.Y.Z] - YYYY-MM-DD` section, commit, then push tag `vX.Y.Z`.

## [Unreleased]

## [2.8.3] - 2026-12-10

### Fixed
- **The listening icon reacts to your voice again.** In 2.8.2 an ordinary speaking voice pinned it at
  full, so it looked like the old loop. It now fits itself to your microphone and your voice: the
  bars drop in pauses and reach the top on your loudest syllables, on any mic.

## [2.8.2] - 2026-12-09

### Changed
- **A silky listening icon that reaches full height.** The waveform now moves at 60 frames a second
  with eased motion and no pixel stepping, and an ordinary speaking voice takes it all the way to the
  top.

### Fixed
- **No more flicker on Bluetooth mics.** The listening icon could dip between audio updates on
  headsets like AirPods.

## [2.8.1] - 2026-12-09

### Changed
- **A smoother, livelier listening icon.** The waveform now glides instead of jumping, and it is about
  twice as sensitive, so an ordinary speaking voice plays the full animation.

## [2.8.0] - 2026-12-09

### Changed
- **The listening icon moves with your voice.** The menu bar waveform now rises and falls with how
  loud the microphone hears you, instead of looping on its own. If the bars stay flat while you talk,
  your mic is not picking you up.

## [2.7.0] - 2026-12-04

### Changed
- **Corrections have their own tab.** Find them under Settings → Corrections, with the whole list in
  view instead of a short scrolling box tucked inside Instructions. Search to check whether a name is
  already there, and see at a glance how many you have.
- **Adding a correction puts you right in it.** Click + and the new row appears in view with the
  cursor ready. Press Return after "Write as" to start the next one.
- **Import List replaces Paste a List.** It now says what to paste, and tells you how many corrections
  it recognized and which lines it skipped before you confirm.
- **Repeated words are flagged.** A warning marks a word that is in your list twice.

## [2.6.1] - 2026-12-04

### Changed
- **Greetings stay on the opening line.** Say "Hey Rose, my apologies for the delay" and that is how
  it comes out, instead of "Hey Rose," set apart as its own paragraph like a formal letter. A greeting
  you already typed on its own line stays there. If you have edited the shared writing rules under
  Settings → Instructions, yours are left as they are.

## [2.6.0] - 2026-11-24

### Added
- **Corrections for names and words dictation gets wrong.** Keep your list under Settings →
  Instructions → Corrections, or paste one in, like Scott → Scot. Dictidy suggests the right spellings
  while transcribing, fixes them in every dictation, including plain Dictate, and applies them to every
  rewrite. Move any list you kept inside an instruction's prompt here.

## [2.5.1] - 2026-11-18

### Changed
- **A tidier last-text menu.** Your latest rewrite or dictation now heads its own group, with
  **Paste** and **Copy** right under it. Hover the text itself to read all of it.

## [2.5.0] - 2026-11-18

### Added
- **Hear when your dictation is pasted.** A pop now plays the moment your dictated text lands, which
  is most useful when Dictate + Clean takes a few seconds. No pop means nothing was pasted.

### Changed
- **A softer sound when you stop dictating.** Stopping now plays a quiet purr, so the pop that
  follows stands out as "done". The setting is now called Play dictation sounds and covers all three.

## [2.4.0] - 2026-11-18

### Added
- **Read the whole last text on hover.** Rest the pointer on Copy Last Text, Paste Last Text, or the
  preview line to see the full text in a tooltip. Very long text is shortened, with a note of how much
  more there is.

### Fixed
- **The dictation start tick is audible on AirPods.** The tick now waits until the microphone is
  actually picking up sound, after your headset finishes switching to its microphone mode.

## [2.3.0] - 2026-11-18

### Added
- **See your last text in the menu.** A short preview of the latest rewrite or dictation appears under
  Copy Last Text and Paste Last Text, so you know what you are about to copy or paste.

### Fixed
- **Hear the tick when dictation starts.** The start sound now plays once the microphone is actually
  listening, so it is no longer lost on AirPods and other Bluetooth headsets.

## [2.2.1] - 2026-11-13

### Fixed
- **Dictation keeps working when your microphone changes.** Switching inputs, or a headset such as
  AirPods moving between call and listening mode, no longer leaves the dictation shortcuts doing
  nothing until you quit and reopen Dictidy. A switch during a dictation continues on the new
  microphone and keeps what you already said.
- **Clear message when no microphone is available.** Dictidy now explains what to check instead of
  silently not recording.

## [2.2.0] - 2026-10-22

### Added
- **Copy Last Text.** Copy the latest rewrite or dictation to your clipboard from the top of the
  menu, above Paste Last Text. Use it with or without saved history, without generating again.

## [2.1.1] - 2026-10-22

### Changed
- **Paste Last Text comes first.** Recover the latest output from the top of the menu-bar menu.
- **Setup is in Settings.** Find Run Setup Again under Settings → General.
- **Simpler History label.** Open History directly from the menu without an ellipsis. Settings retains
  the standard macOS ellipsis.

## [2.1.0] - 2026-10-21

### Added
- **Choose a model per instruction.** Follow the default model from Rewrite settings or override it
  with a configured Anthropic or OpenAI model. The choice applies to menu actions, shortcuts,
  Dictate + Clean, and History's Rewrite again. Unavailable overrides stay saved and show a clear error
  instead of silently switching models.

### Fixed
- **Recover dictation when cleanup fails.** Validate the cleanup instruction's model before recording.
  If cleanup fails after transcription, recover the raw transcript through Paste Last Text and History
  when enabled. Cancelled work is still discarded.

## [2.0.0] - 2026-10-20

### Added
- **Paste Last Text.** Click in a text box, then choose Paste Last Text from the menu bar to retry
  the latest rewrite or dictation without opening History or generating again. The latest output
  stays available for the current session even with history off. Clipboard restoration still follows
  your setting.
- **OpenAI rewriting.** Save an OpenAI API key, an Anthropic API key, or both, then choose from one
  model menu. Refresh each provider's available models independently. Keys stay in separate macOS
  Keychain entries, and existing Anthropic model selections are preserved.

### Changed
- **Writing defaults.** Use Auto Clean to tidy dictated speech while keeping your voice, or Rewrite
  to compose a clearer professional message with more freedom over wording and flow. Upgrading
  retires untouched Formal, Friendly, and Translate to English presets. Custom instructions and
  existing Rewrite prompts are preserved.
- **Shared writing rules.** Preserve facts, uncertainty, greetings, signatures, and email paragraph
  breaks while letting each style control how much to change the wording. Keep ordinary hyphens and
  literal technical text; avoid em and en dashes in prose. Custom base instructions remain intact.

### Fixed
- **Settings access.** Reopen an already-running Dictidy app from Finder to show Settings, including
  when all of its windows are closed.
- **Permission recovery.** Find the permission controls on launch if macOS stops recognizing
  Dictidy's Accessibility or Microphone access after an app replacement. Use the menu's Microphone
  action to request fresh access when needed.

### Removed
- **Local rewriting and automatic provider fallback.** Configure an Anthropic or OpenAI API key for
  rewriting, including Dictate + Clean. On-device rewrite models and their downloads are no longer
  available. Whisper voice transcription and raw Dictate continue to run on your Mac without an API key.

## [1.2.1] - 2026-09-23

### Fixed
- **Paste works in remote desktop windows.** Dictating or rewriting inside Screen Sharing, Windows App
  (Microsoft Remote Desktop), and similar remote desktop apps now pastes your text instead of a single
  letter "v". Dictidy also waits for the clipboard to sync to the remote machine before pasting and
  before restoring your previous clipboard.

## [1.2.0] - 2026-07-22

### Added
- **Cancel dictation and rewrites with Escape.** Press Escape while recording, transcribing, or
  rewriting to discard the in-flight text. The menu-bar icon briefly flashes an X to confirm the
  cancellation was registered.

## [1.1.2] - 2026-07-06

### Fixed
- **Fixed the shortcut recorder crash in signed app bundles.** Opening Settings → Instructions or
  dictation shortcut setup no longer traps in the packaged app; shortcut recording now works from the
  signed release bundle.

## [1.1.1] - 2026-07-06

### Fixed
- **Fixed a crash when setting dictation shortcuts.** Opening the shortcut recorder (Reconfigure in
  Settings, Dictation, and the per-instruction shortcut fields) crashed the app because a bundled
  resource was missing from the packaged app. The app now includes it, so recording shortcuts works.

### Changed
- **Default dictation shortcuts.** When you set up dictation, Dictate + Clean is now bound to
  Control-Space and raw Dictate to Option-Space by default. You can change both in Settings, Dictation.

## [1.1.0] - 2026-07-05

### Added
- **App icon.** Dictidy now has a proper icon (the equalizer logo) in Finder, the app switcher, and
  when you drag it to Applications, in place of the generic blank icon.

### Changed
- **Reworked onboarding.** Dictation and rewriting are now set up as equal, first-class features. Each
  has its own step (Dictation, then Rewrite), followed by a single Permissions step. Nothing is labelled
  "optional": you turn a feature on, download its model right there, and continue once it is ready.
- **Editable base instructions, style-only modes.** A new base prompt holds the shared rules that every
  rewrite follows (return only the rewritten text, never use dashes, keep the meaning and language), so
  each instruction is now just its style. Auto Clean, Formal, Friendly, and Translate to English are
  rewritten as detailed, style-only prompts, with Formal, Friendly, and Translate now as thorough as
  Auto Clean. Edit the base under Settings, Instructions. Instructions you have customized are left
  untouched; unedited built-in ones update automatically.

## [1.0.0] - 2026-07-04

Initial release.

### Added
- **Rewrite anywhere** — select text in any app, press a global hotkey, and Claude (or an on-device
  model) rewrites it in place per your chosen instruction.
- **On-device voice dictation** — local Whisper (`large-v3-turbo`): **Dictate** (raw transcript) and
  **Dictate + Clean** (transcript tidied into clean text), pasted at your cursor. Audio never leaves your Mac.
- **Local on-device rewriting** — Qwen3-4B-Instruct via llama.cpp, as an offline / no-API-key
  alternative to the Claude API, with automatic fallback when the primary provider is unavailable.
- **Unlimited custom instructions** — each with its own name, system prompt, and global shortcut; seeded
  with Auto Clean (⇧⌘R), Formal, Friendly, and Translate to English.
- **History** with a word-level before/after diff and "Rewrite again".
- **First-run onboarding wizard** that verifies each setup step live.
- **Animated Equalizer menu-bar icon** (idle / listening / working / setup / error).
- **In-app updates** — Check for Updates… downloads and installs new signed releases, showing these
  notes first.
