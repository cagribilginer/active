# TTS Pipeline — Gemini 3.1 Flash TTS

End-to-end description of how A.C.T.I.V.E. turns a backend `tts_text` field
into audible speech on the mobile client. This is the **current** pipeline —
the legacy Google Cloud TTS gRPC implementation has been removed and must not
be reintroduced.

> Companion docs:
> - [`../README.md`](../README.md) — Flutter client overview
> - [`../active-backend/README.md`](../active-backend/README.md) — backend overview
> - [`../active-backend/CLAUDE.md`](../active-backend/CLAUDE.md) — whole-project rules

---

## Goals

1. **Low time-to-first-audio.** The user should start hearing the response while
   later parts are still being generated.
2. **Consistent prosody.** Every streamed segment of the same utterance shares
   the same speaker voice and the same "performance prompt" (tone instruction),
   and is synthesized as one Gemini call so emotion tags (`[laughs]`, `[sighs]`,
   …) render as audio cues rather than being read literally.
3. **Survives ARKit.** ARKit reconfigures the iOS shared audio graph
   aggressively; the player session must coexist with the camera/AR session
   without being seized or torn down.
4. **Mute without stop.** Toggling mute must not interrupt synthesis or
   playback — it should just drop the player volume to `0.0` so the response
   keeps progressing in the background.
5. **Optional.** A missing API key must never crash the app. TTS is a feature,
   not a dependency.

---

## End-to-end flow

```
Backend                                      Mobile (Flutter)
─────────────                                ──────────────────────────────────
StreamingTextSegmenter                       MainCompanionMessageController
  (active-backend/app/agent/runner.py)         • on AgentStreamStart:
  • buffers LLM deltas                              └─► tts.startQueuedSpeech()
  • commits whole sentence/phrase             • on each AgentStreamSegment:
    segments on  . ! ? , ; :                       └─► tts.enqueueSpeechSegment(event.ttsText)
  • REFUSES to emit while a `[`               • on AgentStreamDone:
    is still open  →  emotion tags                 └─► tts.finishQueuedSpeech()
    arrive whole                                    │
  • per-segment clean_for_tts                       ▼
SSE: event=segment, tts_text=<segment>      TtsNotifier (Riverpod StateNotifier)
                                                  • configure AudioSession (speech + mix/duck)
                                                  • apply mute → player volume
                                                       │
                                                       ▼
                                              GeminiTtsRepositoryImpl
                                                  startQueuedSpeech():
                                                    • stop player, reset queue + tail
                                                  enqueueSpeechSegment(segment):
                                                    • chain on _queuedAppendTail (order)
                                                    • ONE synthesize(segment) call (no re-chunking)
                                                    • first audio  → ConcatenatingAudioSource
                                                                     + AudioPlayer.play()
                                                    • later audio  → queue.add(bytes);
                                                                     resume if completed
                                                  finishQueuedSpeech():
                                                    • await tail, await playFuture
                                                       │
                                                       ▼
                                              GeminiTtsDatasource.synthesize(segment)
                                                  • resolveLatestGeminiTtsApiKey()
                                                  • GeminiFlashTtsApiService.synthesizePcm(...)
                                                  • PCM (s16le 24 kHz mono) → WAV header → Uint8List
                                                       │
                                                       ▼
                                              GeminiFlashTtsApiService
                                                  POST https://generativelanguage.googleapis.com
                                                       /v1beta/models/gemini-3.1-flash-tts-preview:generateContent
                                                  headers: { x-goog-api-key: <LATEST_GEMINI_TTS_API_KEY> }
                                                  body: { model, contents:[{parts:[{text}]}],
                                                          generationConfig:{
                                                            responseModalities:["AUDIO"],
                                                            speechConfig:{voiceConfig:{prebuiltVoiceConfig:{voiceName}}}
                                                          } }
                                                  response → candidates[0].content.parts[*].inlineData.data (base64 PCM)
                                                       │
                                                       ▼
                                              just_audio
                                                  StreamAudioSource serves WAV bytes
                                                  in-memory (no temp file → web-safe)
```

---

## Backend side

Where: [`active-backend/app/agent/runner.py`](../active-backend/app/agent/runner.py)
(`StreamingTextSegmenter`, `clean_for_tts`, `clean_stream_segment`,
`_strip_emotion_tags`) and the streaming node logic in
[`streaming_nodes.py`](../active-backend/app/agent/streaming_nodes.py)
(`stream_segments`). The companion mode streams its reply via SSE: a buffer
accumulates LLM deltas, and complete sentence/phrase units are emitted as
separate `AgentStreamEvent(event="segment", reply_text=..., tts_text=...)`
events. The terminal `AgentStreamDone` event carries the assembled full
`AgentResponse` for chat-history persistence.

`StreamingTextSegmenter` (`min_clause_chars=90`, `max_buffer_chars=220`) finds
boundaries in this order while the buffer holds at least one non-whitespace
character:

1. If a `[` is still open (no matching `]`), **wait** — never break inside an
   emotion tag. This is what makes `[laughs]` / `[sighs]` arrive intact at the
   synthesizer regardless of where the LLM delta stream splits.
2. Sentence-end (`.!?` optionally followed by closing quote/bracket/paren).
3. Long clause boundary (`,;:`) once the buffer ≥ `min_clause_chars`.
4. Hard fallback at the last space ≤ `max_buffer_chars` if no punctuation
   appears.

Each committed segment is then passed through `clean_stream_segment`, which
runs `_strip_emotion_tags` (for the chat-bubble `reply_text`) and
`clean_for_tts` (for the spoken `tts_text`) on that segment alone. The two
strings are emitted as one SSE event; the Flutter side renders one and speaks
the other.

`clean_for_tts` (applied per segment) does the following:

1. Strip markdown — images, links (keep display text), bold/italic, inline
   code, headers, bullets, numbered lists, bare URLs.
2. Replace em dashes with commas for natural pausing.
3. Drop non-practical parenthetical asides (keep ones containing `closed`,
   `open`, `free`, `entry`, `fee`, `price`, `cash`, `card`, `accessible`).
4. Strip filler phrases (`"It's worth noting that"`, `"Interestingly,"`,
   `"By the way,"`, `"Fun fact:"`, etc.).
5. Strip emoji.
6. Expand TTS-hostile abbreviations: `Blvd.` → `Boulevard`, `Ave.` → `Avenue`,
   `St.` → `Street`, `Dr.` → `Drive`, `min.` → `minutes`, `hr.` → `hours`,
   `approx.` → `approximately`, `vs.` → `versus`, `etc.` → `et cetera`.
7. Collapse whitespace, force terminal `.` if missing.
8. Drop non-whitelisted short bracket tokens (`[grins]`, `[shrugs]`, etc.);
   whitelisted Gemini emotion tags survive verbatim so the audio cue fires.

No length truncation — every `tts_text` segment is matched to its `reply_text`
sibling 1:1 (any difference is from the cleaning passes alone).

The mobile UI assembles the streamed `reply_text` deltas into the chat bubble
and sends each `tts_text` segment into the speech pipeline as it arrives.

---

## Mobile side

### 1. Entry point

[`active/lib/features/main_companion/presentation/controllers/main_companion_message_controller.dart`](../lib/features/main_companion/presentation/controllers/main_companion_message_controller.dart)

The controller subscribes to the backend SSE stream and dispatches each event:

```dart
// At stream start
await ref.read(ttsProvider.notifier).startQueuedSpeech();

// On every AgentStreamSegment
await ref.read(ttsProvider.notifier).enqueueSpeechSegment(event.ttsText);

// On AgentStreamDone
await ref.read(ttsProvider.notifier).finishQueuedSpeech();
```

The controller also calls `ref.read(ttsProvider.notifier).stop().ignore()` at
the **start** of `sendMessage`, so a new user turn cuts off any in-progress
playback immediately.

### 2. State management — `TtsNotifier`

[`active/lib/features/voice/presentation/controllers/tts_provider.dart`](../lib/features/voice/presentation/controllers/tts_provider.dart)

Riverpod `StateNotifier<TtsControllerState>` where the state is
`{phase: TtsStateIdle | TtsStateSpeaking | TtsStateError, isMuted: bool}`.
Public API:

| Method | Behavior |
|---|---|
| `startQueuedSpeech()` | Transitions phase to `Speaking`, configures the audio session, applies the current mute state to player volume, and clears any prior queue/playback. |
| `enqueueSpeechSegment(text, {voice, performancePrompt})` | Reapplies the current effective volume, then forwards the segment to the repository, which synthesizes it as a single Gemini call and appends the audio to the queue. |
| `finishQueuedSpeech()` | Awaits the tail of the synthesis chain and the active play future, then returns to `Idle`. Unknown errors → `TtsStateError`. |
| `stop()` | Stops the underlying `AudioPlayer`. Always returns to `Idle`. |
| `toggleMute(bool)` | Sets `_volumeWhenAudible` 0.0 (muted) or restored level. Does **not** stop synthesis or playback. |
| `setAudibleVolumeLevel(double)` | Adjusts the unmuted level; applies immediately unless muted. |

The mute design is critical: muting only sets player volume to `0.0`, so
later segments keep arriving from the network and playing silently. Unmuting
mid-utterance produces audio from the **current playback position** rather
than starting over.

### 3. Audio session — surviving ARKit

[`active/lib/features/voice/data/audio/tts_audio_session.dart`](../lib/features/voice/data/audio/tts_audio_session.dart)

Before each `speak` call, `ensureTtsPlaybackThroughSilentSwitch()` configures
the OS audio session for **speech / playback** with `mixWithOthers +
duckOthers` on iOS and `gainTransientMayDuck` on Android.

- **iOS:** `AVAudioSessionCategory.playback` + `AVAudioSessionMode.spokenAudio`.
  The `mixWithOthers + duckOthers` options reduce the chance that ARKit's
  shared-audio-graph reconfigurations exclusively seize or tear down our
  playback session. Playback also routes through the speaker even with the
  silent switch on (because `playback` category).
- **Android:** `AndroidAudioFocusGainType.gainTransientMayDuck` +
  `androidWillPauseWhenDucked: false`. The AR / camera pipeline can coexist
  more gracefully than with a hard exclusive `gain`.
- **Web:** no-op (`audio_session` does not support it).

### 4. Repository

| File | Role |
|---|---|
| [`active/lib/features/voice/domain/repositories/tts_repository.dart`](../lib/features/voice/domain/repositories/tts_repository.dart) | Abstract contract: `isConfigured`, `startQueuedSpeech`, `enqueueSpeechSegment`, `finishQueuedSpeech`, `stop`, `setPlaybackVolume`, `dispose`. STT and TTS are deliberately split so they can evolve independently. There is no non-streaming `speak` — every utterance flows through the streaming API. |
| [`active/lib/features/voice/data/repositories/gemini_tts_repository_impl.dart`](../lib/features/voice/data/repositories/gemini_tts_repository_impl.dart) | The streaming pipeline — see next section. |

The repository is registered in
[`active/lib/core/di/service_locator.dart`](../lib/core/di/service_locator.dart)
(`_setupCloudTts`) as a lazy GetIt singleton, sharing the global `http.Client`.

### 5. The streaming pipeline (`GeminiTtsRepositoryImpl`)

The whole point of this layer is **low time-to-first-audio without breaking
emotion-tag prosody**. The algorithm:

1. **One synthesize per backend segment.** `enqueueSpeechSegment(text)` chains
   on `_queuedAppendTail` so segments are processed in arrival order, then
   sends the *entire* segment to `GeminiTtsDatasource.synthesize(text, voice,
   performancePrompt)` as a single REST call. There is no Flutter-side
   re-chunking — the backend's `StreamingTextSegmenter` has already split the
   reply at sentence/phrase boundaries while keeping `[laughs]` / `[sighs]`
   tags whole. All segments of one utterance share the same `voice` and
   `performancePrompt` so prosody stays consistent.
2. **Append to a single queue.** The WAV bytes are wrapped in an in-memory
   `_BytesAudioSource extends StreamAudioSource`.
   - The first non-empty segment builds a `ConcatenatingAudioSource`. `AudioPlayer.setAudioSource(queue)` + `play()` start playback immediately — *time-to-first-audio is one Gemini round-trip*.
   - For each subsequent segment, the bytes are appended to the existing queue.
     If the player has already drained the queue (`processingState ==
     completed`), the repo `seek(zero, index: queue.length - 1)` and `play()`
     again — covers the case where backend streaming briefly stalls and the
     player runs to the end of the available audio.
3. **Per-segment failures are soft.** If one segment's synthesis throws, it
   is logged and **skipped** — the rest of the utterance still plays.
4. **Finalize.** `finishQueuedSpeech()` awaits `_queuedAppendTail` (last
   synthesis future) and `_queuedPlayFuture` (current playback), then the
   notifier returns to `Idle`.

The audio source is a **`StreamAudioSource`** that serves bytes from memory
(no temp file). This works on web (which can't write to disk in the same
way) and avoids file-system contention with ARKit on iOS. `just_audio` marks
`StreamAudioSource` `@experimental`, but it has been stable across the entire
0.9.x line — the file suppresses the lint deliberately rather than fall back
to a temp-file approach that breaks on web.

### 6. Datasource + REST client

| File | Role |
|---|---|
| [`active/lib/features/voice/data/datasources/gemini_tts_datasource.dart`](../lib/features/voice/data/datasources/gemini_tts_datasource.dart) | Calls `GeminiFlashTtsApiService.synthesizePcm(...)`, prepends a 44-byte little-endian WAV header for `s16le @ 24 kHz mono`, returns a `Uint8List`. Returns `null` (no throw) when the key is unset or the text is blank. |
| [`active/lib/features/voice/data/services/gemini_flash_tts_api_service.dart`](../lib/features/voice/data/services/gemini_flash_tts_api_service.dart) | The REST client. Builds the `generateContent` body, sets `responseModalities:["AUDIO"]` and `speechConfig.voiceConfig.prebuiltVoiceConfig.voiceName`, POSTs with `x-goog-api-key`, decodes the base64 `inlineData.data` from `candidates[0].content.parts[*]`. |
| [`active/lib/features/voice/data/gemini_tts_exception.dart`](../lib/features/voice/data/gemini_tts_exception.dart) | Typed exception. Carries `message`. Surfaced to the notifier as `TtsStateError`. |

The API endpoint:

```
POST https://generativelanguage.googleapis.com/v1beta/models/<MODEL>:generateContent
Headers: x-goog-api-key: <LATEST_GEMINI_TTS_API_KEY>
         Content-Type: application/json
```

The default model is `gemini-3.1-flash-tts-preview`. Request body shape:

```json
{
  "model": "gemini-3.1-flash-tts-preview",
  "contents": [
    { "parts": [{ "text": "<prompt>\n\n<chunk text>" }] }
  ],
  "generationConfig": {
    "responseModalities": ["AUDIO"],
    "speechConfig": {
      "voiceConfig": {
        "prebuiltVoiceConfig": { "voiceName": "Callirrhoe" }
      }
    }
  }
}
```

Response (relevant fields only):

```json
{
  "candidates": [{
    "content": {
      "parts": [{
        "inlineData": { "mimeType": "audio/L16;rate=24000", "data": "<base64 PCM>" }
      }]
    }
  }]
}
```

The PCM payload is `s16le, 24 kHz, mono`. The datasource wraps it in a WAV
container so `just_audio` can play it directly without needing a PCM source.

### 7. Voice catalog

[`active/lib/features/voice/domain/models/gemini_voice.dart`](../lib/features/voice/domain/models/gemini_voice.dart)

`enum GeminiVoice` with all officially supported Gemini prebuilt voices
(Puck, Charon, Kore, Fenrir, Aoede, Leda, Orus, Callirrhoe, Autonoe,
Enceladus, Iapetus, Umbriel, Algenib, Rasalgethi, Laomedeia, Achernar,
Alnilam, Schedar, Gachna, Sulafat, Despina, Erinome, Vindemiatrix, Zephyr).

- `apiName` → the exact string Gemini expects in
  `prebuiltVoiceConfig.voiceName` (capitalized: `"Callirrhoe"`).
- `GeminiVoice.fromBackend(raw)` → tolerant parser that accepts both
  enum-style (`"kore"`) and API-style (`"Kore"`) names; falls back to the
  default on unknown input.
- `defaultVoice = GeminiVoice.callirrhoe`.
- `kDefaultGeminiTtsPerformancePrompt = 'Friendly and casual friend.'`

The backend can override the voice and performance prompt per session/user
(see `SYSTEM_PROMPTS.md` / future profile preference). For now the client uses
the defaults unless explicitly overridden by the caller of `speak(...)`.

---

## Configuration

### API key — `LATEST_GEMINI_TTS_API_KEY`

Resolved by `resolveLatestGeminiTtsApiKey()` in
[`active/lib/core/config/app_env.dart`](../lib/core/config/app_env.dart).
Resolution order:

1. **CI build placeholder.** Xcode Cloud's `ci_post_clone.sh` `sed`-replaces
   the literal `LATEST_GEMINI_TTS_API_KEY_PLACEHOLDER` in `app_env.dart` with
   the `$LATEST_GEMINI_TTS_API_KEY` env var. If the replacement happened,
   that value wins.
2. `.env` `LATEST_GEMINI_TTS_API_KEY` (local dev).
3. `--dart-define=LATEST_GEMINI_TTS_API_KEY=...` (manual override).
4. Legacy `.env` `TTS_GEMINI_API_KEY` / `--dart-define=TTS_GEMINI_API_KEY=...`.
5. Empty string → `GeminiTtsDatasource.synthesize` returns `null` and the
   chat continues silently. **TTS is optional and must never crash the app.**

The CI script also verifies the env var is present and fails the build early
with a clear message if it isn't:

```sh
check_required_env "LATEST_GEMINI_TTS_API_KEY" "$LATEST_GEMINI_TTS_API_KEY"
```

and writes it into the generated `.env`:

```env
LATEST_GEMINI_TTS_API_KEY=${LATEST_GEMINI_TTS_API_KEY:-}
```

When adding a new key, mirror this pattern: resolver in `app_env.dart` with a
unique `_PLACEHOLDER` token, `sed` line in `ci_post_clone.sh`, `check_required_env`
call, generated-`.env` entry, and an entry in the placeholder grep warning list.

### Audio session

Configured per-utterance by `ensureTtsPlaybackThroughSilentSwitch()` (see
[Audio session — surviving ARKit](#3-audio-session--surviving-arkit) above).
There is no global initialization step at app startup — the session is
reconfigured each time `TtsNotifier.speak(...)` is called so the most recent
audio source (STT, TTS, AR camera) wins.

---

## Failure modes and how they surface

| Condition | What happens |
|---|---|
| `LATEST_GEMINI_TTS_API_KEY` empty | `GeminiTtsDatasource.synthesize` returns `null` per segment; `GeminiTtsRepositoryImpl` logs the empty-audio skip and continues. Chat continues silently. |
| Network error during a segment | `GeminiFlashTtsApiService` throws `GeminiTtsException("Network error contacting Gemini TTS: ...")`. The repo's per-segment try/catch logs and skips it; remaining segments still play. |
| Non-200 HTTP from Gemini | `GeminiTtsException("Gemini TTS API error <status>: <body>")`. Same per-segment skip flow. |
| Empty `candidates` / `parts` / `inlineData` | `GeminiTtsException("Gemini response has no ...")`. Same flow. |
| One segment's synthesis fails after the queue already started playing | That segment is logged + skipped, the rest of the queue still plays (soft failure). |
| User mutes mid-utterance | `setVolume(0.0)` only — synthesis and playback continue silently; unmute restores `_volumeWhenAudible` from the current position. |
| User sends a new message mid-utterance | `MainCompanionMessageController.sendMessage` calls `ttsProvider.notifier.stop().ignore()` at the top; `AudioPlayer.stop()` halts playback; pending `synthesize` futures are still consumed but their bytes are dropped. |
| AR session reconfigures the audio graph | `mixWithOthers + duckOthers` keeps both alive; in the worst case we log an `AudioSession` failure and continue without strict mute behavior. |
| `just_audio` `processingState == completed` before next segment arrives | The repo `seek(zero, index: last)` + `play()` to resume from the newly appended segment. |

---

## What it explicitly is **not**

- **Not Google Cloud Text-to-Speech.** The legacy
  `google_cloud_tts_repository_impl.dart` + `lib/features/voice/data/grpc_generated/google/cloud/texttospeech/v1/...`
  files have been deleted. Do not reintroduce them.
- **Not client-side chunking.** The Flutter side does not split the segment
  it receives. Backend `StreamingTextSegmenter` is the only chunking layer,
  and it is bracket-aware so `[laughs]` survives the boundary. Reintroducing
  a punctuation-based client splitter would risk fragmenting emotion tags
  across REST calls and Gemini would read the literal bracket characters.
- **Not server-streaming audio.** Each `generateContent` call returns a
  complete PCM buffer — not an incremental audio stream. The "streaming"
  refers to *text*: the backend emits segments via SSE while the LLM is still
  generating the rest of the reply, and the Flutter side queues each
  synthesized segment for playback in order.
- **Not gRPC.** REST only (`x-goog-api-key`, JSON body, base64 audio).
- **Not authenticated with a service account.** Only the API key
  `LATEST_GEMINI_TTS_API_KEY`. The `assets/keys/gcp_credentials.json` asset is
  reserved for unrelated GCP integrations (currently a placeholder on most
  builds) and is **not** used by the TTS path.

---

## Touch points checklist when changing TTS

Use this when modifying any of the TTS files:

- [ ] `StreamingTextSegmenter._has_open_bracket()` is still the gate that
      keeps emotion tags whole — covered by
      `test_streaming_segmenter_does_not_emit_partial_emotion_tag` and
      `test_streaming_segmenter_keeps_emotion_tag_whole_under_any_delta_split`.
      Do not remove either test.
- [ ] `GeminiTtsRepositoryImpl._appendQueuedSegment` still issues **one**
      `synthesize` call per backend segment — do not reintroduce a client-side
      punctuation splitter.
- [ ] `_queuedAppendTail` future chain is still what enforces playback order
      across streamed segments — do not parallelize across segments naively.
- [ ] `_BytesAudioSource` keeps in-memory bytes (no temp file) so the web
      target stays functional.
- [ ] `GeminiTtsDatasource.synthesize` returns `null` (not throw) when the key
      is empty.
- [ ] `TtsNotifier.toggleMute` does **not** call `repository.stop()`.
- [ ] CI placeholder injection still works — grep the script for the new
      placeholder name and confirm `sed -i ''` is present **and** the env
      verification line exists.
- [ ] On any new abbreviation hostile to spoken delivery, add a row to
      `_ABBREVIATIONS` in `active-backend/app/agent/runner.py::clean_for_tts`
      rather than handling it on the client.
- [ ] If you change the WAV header parameters, also update the constants in
      `GeminiTtsDatasource` (`_sampleRate = 24000`, `_channels = 1`,
      `_bitsPerSample = 16`) and re-test on iOS + Android + web.

---

## Reference — related files at a glance

| File | Purpose |
|---|---|
| `active-backend/app/agent/runner.py` | `StreamingTextSegmenter`, `clean_for_tts`, `clean_stream_segment` |
| `active-backend/app/agent/streaming_nodes.py` | `stream_segments()` — emits SSE segment events |
| `active/lib/features/main_companion/presentation/controllers/main_companion_message_controller.dart` | Drives `startQueuedSpeech` / `enqueueSpeechSegment` / `finishQueuedSpeech` on SSE events |
| `active/lib/features/voice/presentation/controllers/tts_provider.dart` | `TtsNotifier`, state, mute/volume, error surface |
| `active/lib/features/voice/domain/repositories/tts_repository.dart` | `TtsRepository` abstract contract |
| `active/lib/features/voice/domain/models/gemini_voice.dart` | `GeminiVoice` enum + default + tolerant parser |
| `active/lib/features/voice/data/repositories/gemini_tts_repository_impl.dart` | Streaming queue pipeline — one Gemini call per segment |
| `active/lib/features/voice/data/datasources/gemini_tts_datasource.dart` | PCM → WAV wrapping + key gate |
| `active/lib/features/voice/data/services/gemini_flash_tts_api_service.dart` | REST client for `generateContent` |
| `active/lib/features/voice/data/audio/tts_audio_session.dart` | `ensureTtsPlaybackThroughSilentSwitch` |
| `active/lib/features/voice/data/audio/tts_input_sanitizer.dart` | Defensive markdown-fence stripper (last-resort if the backend ever omits `clean_for_tts`) |
| `active/lib/core/config/app_env.dart` | `resolveLatestGeminiTtsApiKey()` |
| `active/lib/core/di/service_locator.dart` | `_setupCloudTts()` GetIt registration |
| `active/ios/ci_scripts/ci_post_clone.sh` | CI key verification + placeholder injection |
