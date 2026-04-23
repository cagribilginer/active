# A.C.T.I.V.E. Backend — Feature Sprint Plan

## Completed

- **Sprint 1 (P2 + P5):** Expanded Places field mask, versioned Redis keys (`place:v2:`, `nearby:v1:`), stampede lock
- **Sprint 2 (P1 + P8):** `SearchNearbyPlacesTool`, session recently-mentioned tracker, COMPANION_BLOCK critical tool-use rule
- **Memory + Multi-Agent Migration:** Qdrant `MemoryService`, LangGraph Supervisor, `CompanionAgent` / `InfoAgent` / `MonitorAgent` nodes, session lock, background memory storage

---

## Sprint 3 — P3: Visited-Places Awareness

**Goal:** The agent can say "welcome back to Hagia Sophia" and deprioritise places the user has already visited.

### Files to change

| File | Change |
|---|---|
| `app/models/db_models.py` | Add `visited_places: list[dict]` field alongside existing `visited_place_ids` |
| `app/agent/nodes/companion.py` | After `get_place_details` returns, cross-reference `place_id` against user profile; annotate tool result with `visited_before`, `visit_count`, `last_visited` |
| `app/agent/nodes/info.py` | Same annotation for AR-tap detail lookups |
| `app/api/v1/routes.py` | Background task: log a visit implicitly on every `get_place_details` success for `ar_tap` modality |

### Schema change (coordinate with mobile team first)
```
visited_places: [
  { place_id: str, name: str, first_visited_at: iso8601, visit_count: int }
]
```
Keep `visited_place_ids: list[str]` populated during transition (backwards compatibility).
Do NOT edit `CONTEXT_PACKET.md` unilaterally — propose the change and wait for mobile team sign-off.

### Dummy packet to add
`tests/dummy_packets/istanbul_return_visit.json` — AR tap on Hagia Sophia with the place_id already in `visited_places`.

### Tests
- Unit test: annotated tool result includes `visited_before: True` when place_id is in profile
- Unit test: `visit_count` increments correctly on second visit

### Verification
`bash scripts/verify.sh` passes. Curl the return-visit packet → agent reply contains "welcome back" or equivalent personalisation.

---

## Sprint 4 — P4 + P6: Photo Proxy + Routes Tool

These two are independent and can be developed in parallel.

### P4 — Photo Proxy Endpoint

**Goal:** Mobile client fetches place photos via the backend (keeps API key server-side).

| File | Change |
|---|---|
| `app/services/places_photo.py` *(new)* | Async helper: `fetch_photo_bytes(photo_name, max_width, api_key)` → `bytes`. Redis byte-cache keyed `photo:{name}:{max_w}`, 7-day TTL, 512KB cap. |
| `app/api/v1/routes.py` | Add `GET /v1/photos/{photo_name}` returning `Response(content=bytes, media_type="image/jpeg")` with `Cache-Control: max-age=604800` header. |

Note: photo fields were intentionally removed from Places API responses (Sprint 1 addendum). To re-enable, uncomment `photos` in the Places field mask and add `photo_refs` back to the parser return dict.

### P6 — Routes / Travel Time Tool

**Goal:** Agent can answer "how far is the Blue Mosque?" accurately.

| File | Change |
|---|---|
| `app/tools/routes.py` *(new)* | `GetRouteSummaryTool`: calls Google Routes API `computeRoutes`. In: `destination_place_id` (or lat/lng), `mode` ∈ {walk, transit, drive}, origin from packet. Out: `{duration_s, distance_m, summary_text}`. Cache key `route:v1:{origin_r3}:{dest}:{mode}`, 10-min TTL. |
| `app/main.py` | Register `GetRouteSummaryTool` in lifespan tools dict; add to Gemini declarations. |
| `app/agent/nodes/companion.py` | Routes tool allowed in CompanionAgent (already uses all tools — no change needed if registered in `app.state.tools`). |
| `app/agent/nodes/info.py` | Add `get_route_summary` to `_INFO_TOOLS` set. |

### Dummy packets
- `istanbul_photo_proxy.json` — smoke-test packet referencing a photo_name
- `istanbul_how_far.json` — voice packet "how long to walk to the Grand Bazaar?"

### Tests
- `test_routes_tool.py`: mock Routes API HTTP, verify caching, verify duration/distance fields
- `test_places_photo.py`: mock Places photo HTTP, verify Redis byte-cache, verify 512KB cap

### Verification
`bash scripts/verify.sh`. `GET /v1/photos/<name>` returns JPEG bytes (manual curl). Route tool returns walking duration for known Istanbul destinations.

---

## Sprint 5 — P7: Smart Suggestions Meta-Tool

**Goal:** Single tool call that returns ranked, personalised place suggestions with per-item rationale. Reduces multi-step orchestration for the CompanionAgent.

**Prerequisite:** Sprints 3 + 4 must be stable.

| File | Change |
|---|---|
| `app/tools/suggestions.py` *(new)* | `SuggestPlacesTool`: In: `intent` (free text, e.g. "coffee", "quiet museum"), `latitude`, `longitude`, optional `max_results`. Internally calls `SearchNearbyPlacesTool` + loads user profile (via `UserProfileTool`) + retrieves Qdrant memories → ranks by interest match, avoidance exclusion, visited-before deprioritisation, fatigue-adjusted radius, weather-appropriate indoor/outdoor. Out: list of `{place_id, name, reason, distance_m, open_now}` with rationale per item. |
| `app/main.py` | Register `SuggestPlacesTool`. |
| `app/agent/nodes/companion.py` | `suggest_places` added to allowed tools (it's in `app.state.tools`, companion uses all tools). |
| `app/agent/prompts.py` | Mention `suggest_places` in COMPANION_BLOCK — agent should call it for "what's good nearby" requests. |

Note: `SuggestPlacesTool` orchestrates via the service layer (imports `SearchNearbyPlacesTool`'s underlying HTTP logic directly) — it does NOT call other Gemini tools. This prevents tool-within-tool nesting.

### Dummy packet
`istanbul_smart_suggest.json` — voice "find me something local and cozy for coffee, not too far"

### Tests
- `test_suggestions.py`: mock `SearchNearbyPlacesTool._search_text`, user profile, and Qdrant — verify ranking order when avoidances and visited-before flags are set.

### Verification
`bash scripts/verify.sh`. Curl the smart-suggest packet → response names 2-3 specific places with individual reasons. AR overlays populated.

---

## Reusable Building Blocks

| Pattern | Location |
|---|---|
| Tool base class + `to_gemini_declaration()` | `app/tools/base.py` |
| Redis get_cached / set_cached / stampede lock | `app/services/redis_client.py` |
| Haversine distance | `app/tools/places.py` — `_haversine_m()` |
| `_merge_unique` list dedup | `app/tools/user_profile.py` |
| `asyncio.to_thread` for sync SDK calls | `app/services/memory_service.py`, `app/services/gemini_client.py` |
| Fake test doubles | `tests/conftest.py` — FakeRedis, FakeSupabase, FakeGeminiClient, FakeMemoryService |
