from app.agent.tts_profile import DEFAULT_VOICE, derive_tts_profile


def test_default_per_mode_uses_callirrhoe_and_mode_base_prompt() -> None:
    for mode in ("companion", "informational", "monitor", "safety"):
        profile = derive_tts_profile(mode, context_rules=None, voice_override=None)
        assert profile.voice == DEFAULT_VOICE
        assert profile.performance_prompt  # non-empty
    # Each mode has a distinct base prompt
    companion = derive_tts_profile("companion", None, None).performance_prompt
    info = derive_tts_profile("informational", None, None).performance_prompt
    monitor = derive_tts_profile("monitor", None, None).performance_prompt
    safety = derive_tts_profile("safety", None, None).performance_prompt
    assert len({companion, info, monitor, safety}) == 4


def test_fatigue_high_appends_softening_clause() -> None:
    base = derive_tts_profile("companion", None, None).performance_prompt
    softened = derive_tts_profile(
        "companion",
        context_rules={"fatigue_level": "high"},
        voice_override=None,
    ).performance_prompt
    assert softened.startswith(base)
    assert "tired" in softened.lower()


def test_night_appends_quieter_clause() -> None:
    base = derive_tts_profile("safety", None, None).performance_prompt
    night = derive_tts_profile(
        "safety",
        context_rules={"time_period": "night"},
        voice_override=None,
    ).performance_prompt
    assert "late" in night.lower() or "quieter" in night.lower()
    assert night.startswith(base)


def test_rough_weather_appends_grounded_clause() -> None:
    rough = derive_tts_profile(
        "informational",
        context_rules={"weather_advisory": "stay_dry"},
        voice_override=None,
    ).performance_prompt
    assert "weather" in rough.lower() or "grounded" in rough.lower()


def test_voice_override_wins_over_default() -> None:
    profile = derive_tts_profile("companion", None, "Kore")
    assert profile.voice == "Kore"


def test_whitespace_only_voice_override_falls_back_to_default() -> None:
    profile = derive_tts_profile("companion", None, "   ")
    assert profile.voice == DEFAULT_VOICE


def test_none_voice_override_falls_back_to_default() -> None:
    profile = derive_tts_profile("companion", None, None)
    assert profile.voice == DEFAULT_VOICE


def test_unknown_voice_override_emitted_verbatim() -> None:
    # Backend doesn't enforce a closed enum — frontend GeminiVoice.fromBackend
    # tolerates unknown names. We just pass the string through.
    profile = derive_tts_profile("monitor", None, "Imaginary")
    assert profile.voice == "Imaginary"


def test_unknown_mode_falls_back_to_companion_base() -> None:
    profile = derive_tts_profile("nonsense", None, None)
    companion = derive_tts_profile("companion", None, None)
    assert profile.performance_prompt == companion.performance_prompt


def test_multiple_modulations_combine() -> None:
    prompt = derive_tts_profile(
        "companion",
        context_rules={
            "fatigue_level": "high",
            "time_period": "night",
            "weather_advisory": "stay_dry",
        },
        voice_override=None,
    ).performance_prompt
    assert "tired" in prompt.lower()
    assert "late" in prompt.lower()
    assert "weather" in prompt.lower()
