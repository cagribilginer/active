# CONTEXT_PACKET.md — Context Packet Schema

> This is the contract between the mobile client and the backend.
> Changes to this schema require agreement from both teams.
> The corresponding Pydantic model lives at `app/models/context_packet.py` and must stay in sync with this document.

## Schema

### Top-Level Fields

| Field | Type | Required | Description |
|---|---|---|---|
| `user_id` | string | ✅ | Unique identifier for the user. **MUST equal the `sub` claim of the JWT in `Authorization: Bearer ...`** — the backend rejects mismatched requests with `403 user_id_mismatch` (Phase D identity binding). The legacy API-key auth path treats this field as informational only; it is never used to bind identity. |
| `session_id` | string | ✅ | Identifies a continuous usage session (one walk, one exploration). Resets when the user explicitly starts a new session or after 2h of inactivity. Used for conversation history grouping. |
| `request_id` | string | ✅ | UUID for this specific request. Used for logging, deduplication, and tracing. |
| `timestamp` | string (ISO 8601) | ✅ | When the mobile client created this packet. UTC. |

### Input

| Field | Type | Required | Description |
|---|---|---|---|
| `input.modality` | string | ✅ | How the user initiated this interaction. One of: `voice`, `ar_tap`, `text`, `auto` (system-triggered, e.g. proactive suggestion). Drives mode classification. |
| `input.text` | string | ✅ | The user's message. For `voice`: transcribed STT output. For `ar_tap`: may be empty or contain a follow-up question. For `text`: typed message. For `auto`: describes the trigger (e.g. "user_idle_5min"). |
| `input.language` | string | ❌ | ISO 639-1 code detected from STT or keyboard. Defaults to `en`. Helps the agent respond in the right language. |
| `input.ar_tap` | object | ❌ | Present only when `modality` is `ar_tap`. See AR Tap fields below. |

### AR Tap (nested under `input.ar_tap`)

| Field | Type | Required | Description |
|---|---|---|---|
| `place_id` | string | ✅ (if ar_tap) | Google Place ID of the tapped building/POI. The backend uses this to call the Places API tool. |
| `screen_position` | object `{x, y}` | ❌ | Normalized screen coordinates (0.0–1.0) where the user tapped. May be useful for AR overlay positioning in the response. |
| `confidence` | float | ❌ | AR hit-test confidence score (0.0–1.0). If low, the agent should caveat its response ("I think that building is…"). |

### Location

| Field | Type | Required | Description |
|---|---|---|---|
| `location.latitude` | float | ✅ | Current GPS latitude. |
| `location.longitude` | float | ✅ | Current GPS longitude. |
| `location.accuracy_meters` | float | ❌ | GPS accuracy radius in meters. If >100m, the agent should be cautious about location-specific claims. |
| `location.heading` | float | ❌ | Compass heading in degrees (0–360). Useful for directional language ("the building to your left"). |
| `location.speed_mps` | float | ❌ | Speed in meters per second. Helps distinguish walking (1–2) from transit (>5) from stationary (0). |

### Physical Context

| Field | Type | Required | Description |
|---|---|---|---|
| `physical.step_count` | int | ❌ | Steps taken in the current session. The context rules tool uses this to estimate fatigue: <3000 = low, 3000–8000 = moderate, >8000 = high. |
| `physical.time_of_day` | string | ✅ | Local time as `HH:MM` in 24h format. Drives safety awareness (nighttime), meal suggestions (lunchtime), and energy-appropriate recommendations. |
| `physical.weather` | object | ❌ | See Weather fields below. |
| `physical.battery_level` | float | ❌ | Device battery percentage (0.0–1.0). If low (<0.2), the agent can suggest nearby cafés with charging or shorter routes. |

### Weather (nested under `physical.weather`)

| Field | Type | Required | Description |
|---|---|---|---|
| `condition` | string | ✅ (if weather) | One of: `clear`, `cloudy`, `rain`, `snow`, `fog`, `hot`, `cold`, `storm`. |
| `temperature_c` | float | ❌ | Current temperature in Celsius. |
| `humidity_pct` | float | ❌ | Humidity percentage (0–100). |

### Conversation History

| Field | Type | Required | Description |
|---|---|---|---|
| `history` | array | ❌ | Recent conversation turns from this session — **populated by the Flutter client from `chatMessagesProvider` (in-memory Riverpod state)**. Each entry: `{ "role": "user" \| "assistant", "text": "..." }`. The client sends the last 10 turns for normal modalities and the last 4 for proactive `modality == "auto"` monitor checks (smaller window — enough for language inference, not enough to flood tokens). The current turn's user message is *not* included (it would duplicate `input.text`). Backend reads this as the canonical short-term working memory and feeds it natively to Claude via `build_conversation_history`; cross-session semantic recall is the separate Qdrant layer (see [`MEMORY_HANDLING.md`](MEMORY_HANDLING.md)). |

### User Preferences

> **Phase C — source of truth has shifted.** The canonical profile lives in
> Supabase (`profiles.profile_data` JSON column, written by the Flutter
> profile screen). The backend reads it server-side in the pre-graph stage
> (cached in Redis for 10 min) and uses it as the authoritative source for
> interests / avoidances / pace / health conditions / dietary needs /
> likes / dislikes / voice. The `preferences` block on the packet is
> retained for backward compatibility but **only `safety_routing` is read
> from it** — that field is per-request and must stay fresh. The other
> fields are accepted by the schema and silently ignored on read (the
> backend only consults them as a defensive fallback when the Supabase
> fetch returned `None`).

| Field | Type | Required | Description |
|---|---|---|---|
| `preferences` | object | ❌ | Inline preferences block. Optional under Phase C; future clients may omit it entirely. |
| `preferences.safety_routing` | bool | ❌ | **Authoritative on the packet.** When `true` (default), the backend may route safety-related queries to the SafetyNode and surface scored routes via `route_data`. When `false`, safety routing is fully bypassed — safety questions are answered conversationally and `route_data` is never returned. The mobile client uses direct Google routing for the Navigate button in that case. Per-request semantics — toggling this in the Flutter UI must take effect immediately. |
| `preferences.interests` | string[] | ❌ | **Deprecated read-side.** Canonical source: Supabase `profiles.profile_data.travelPersona.interests[*].label`. Backend ignores this on read unless the Supabase fetch returned `None`. |
| `preferences.avoidances` | string[] | ❌ | **Deprecated read-side.** Canonical source: Supabase `profiles.profile_data.preferences.avoidances`. |
| `preferences.pace` | string | ❌ | **Deprecated read-side.** Canonical source: Supabase `profiles.profile_data.travelPersona.pace` (`Slow` / `Balanced` / `Fast`, normalised to `slow` / `moderate` / `fast` server-side). |
| `preferences.voice` | string | ❌ | **Deprecated read-side.** Canonical source: Supabase `profiles.profile_data.preferences.voice`. Optional Gemini 3.1 Flash TTS speaker override (e.g. `"Callirrhoe"`, `"Kore"`). When unset, the backend defaults to `Callirrhoe`. Unknown names are tolerated by the frontend parser. |

---

## Example: Istanbul — AR Tap on Hagia Sophia

```json
{
  "user_id": "usr_mert_42",
  "session_id": "sess_istanbul_20260412_pm",
  "request_id": "req_a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "timestamp": "2026-04-12T15:32:10Z",

  "input": {
    "modality": "ar_tap",
    "text": "",
    "language": "en",
    "ar_tap": {
      "place_id": "ChIJy5JKYE65yhQRbNhkMtBBv2M",
      "screen_position": { "x": 0.48, "y": 0.35 },
      "confidence": 0.92
    }
  },

  "location": {
    "latitude": 41.0086,
    "longitude": 28.9802,
    "accuracy_meters": 4.2,
    "heading": 215.0,
    "speed_mps": 0.3
  },

  "physical": {
    "step_count": 6200,
    "time_of_day": "15:32",
    "weather": {
      "condition": "clear",
      "temperature_c": 22.0,
      "humidity_pct": 45
    },
    "battery_level": 0.67
  },

  "history": [
    {
      "role": "user",
      "text": "What's the best area to explore on foot around here?"
    },
    {
      "role": "assistant",
      "text": "Sultanahmet is perfect for walking — you've got the Blue Mosque, the Basilica Cistern, and the Grand Bazaar all within a 15-minute radius. I'd suggest heading south toward the Hippodrome first."
    }
  ],

  "preferences": {
    "interests": ["history", "architecture", "street_food"],
    "avoidances": ["crowded_places"],
    "pace": "moderate"
  }
}
```

## Example: Istanbul — Voice Question While Walking

```json
{
  "user_id": "usr_mert_42",
  "session_id": "sess_istanbul_20260412_pm",
  "request_id": "req_f7e8d9c0-b1a2-3456-7890-abcdef123456",
  "timestamp": "2026-04-12T16:45:22Z",

  "input": {
    "modality": "voice",
    "text": "I'm getting a bit tired and hungry, any suggestions?",
    "language": "en"
  },

  "location": {
    "latitude": 41.0105,
    "longitude": 28.9683,
    "accuracy_meters": 3.8,
    "heading": 90.0,
    "speed_mps": 1.1
  },

  "physical": {
    "step_count": 9400,
    "time_of_day": "16:45",
    "weather": {
      "condition": "clear",
      "temperature_c": 20.0,
      "humidity_pct": 50
    },
    "battery_level": 0.41
  },

  "history": [
    {
      "role": "user",
      "text": ""
    },
    {
      "role": "assistant",
      "text": "That's the Hagia Sophia — originally a cathedral built in 537 AD, later a mosque, then a museum, and converted back to a mosque in 2020. The dome is 55 meters high and was the world's largest for nearly a thousand years."
    },
    {
      "role": "user",
      "text": "I'm getting a bit tired and hungry, any suggestions?"
    }
  ],

  "preferences": {
    "interests": ["history", "architecture", "street_food"],
    "avoidances": ["crowded_places"],
    "pace": "moderate"
  }
}
```

---

## Versioning

This is **v1** of the Context Packet schema. When we need breaking changes, we'll create a `v2` route and schema. Non-breaking additions (new optional fields) can be added without versioning — the backend ignores unknown fields and the Pydantic model uses `model_config = ConfigDict(extra="ignore")`.
