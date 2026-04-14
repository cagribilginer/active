import pytest

from app.tools.context_rules import ContextRulesTool


@pytest.fixture
def tool() -> ContextRulesTool:
    return ContextRulesTool()


# ── Fatigue ──────────────────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_high_fatigue_for_10k_steps(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "14:00", "step_count": 10000})
    assert result["fatigue_level"] == "high"


@pytest.mark.asyncio
async def test_moderate_fatigue_for_5k_steps(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "14:00", "step_count": 5000})
    assert result["fatigue_level"] == "moderate"


@pytest.mark.asyncio
async def test_low_fatigue_for_500_steps(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "09:00", "step_count": 500})
    assert result["fatigue_level"] == "low"


@pytest.mark.asyncio
async def test_fatigue_unknown_when_step_count_missing(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "10:00"})
    assert result["fatigue_level"] == "unknown"


# ── Time period ───────────────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_nighttime_safety_note_at_2300(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "23:00"})
    assert result["time_period"] == "night"
    assert result["safety_note"] == "nighttime_travel"


@pytest.mark.asyncio
async def test_morning_time_period_at_0800(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "08:00"})
    assert result["time_period"] == "morning"
    assert result["safety_note"] == "none"


@pytest.mark.asyncio
async def test_afternoon_time_period_at_1400(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "14:00"})
    assert result["time_period"] == "afternoon"


@pytest.mark.asyncio
async def test_evening_time_period_at_1900(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "19:00"})
    assert result["time_period"] == "evening"


# ── Weather ───────────────────────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_rain_weather_returns_stay_dry(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "12:00", "weather_condition": "rain"})
    assert result["weather_advisory"] == "stay_dry"


@pytest.mark.asyncio
async def test_storm_weather_returns_stay_dry(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "12:00", "weather_condition": "storm"})
    assert result["weather_advisory"] == "stay_dry"


@pytest.mark.asyncio
async def test_cold_condition_returns_stay_warm(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "10:00", "weather_condition": "cold"})
    assert result["weather_advisory"] == "stay_warm"


@pytest.mark.asyncio
async def test_low_temperature_returns_stay_warm(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "10:00", "weather_condition": "clear", "temperature_c": 2.0})
    assert result["weather_advisory"] == "stay_warm"


@pytest.mark.asyncio
async def test_hot_condition_returns_stay_cool(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "13:00", "weather_condition": "hot"})
    assert result["weather_advisory"] == "stay_cool"


@pytest.mark.asyncio
async def test_high_temperature_returns_stay_cool(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "13:00", "weather_condition": "clear", "temperature_c": 38.0})
    assert result["weather_advisory"] == "stay_cool"


@pytest.mark.asyncio
async def test_clear_weather_returns_comfortable(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "10:00", "weather_condition": "clear", "temperature_c": 20.0})
    assert result["weather_advisory"] == "comfortable"


@pytest.mark.asyncio
async def test_missing_weather_returns_unknown(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "10:00"})
    assert result["weather_advisory"] == "unknown"


# ── Missing optional fields ───────────────────────────────────────────────────

@pytest.mark.asyncio
async def test_only_required_field_does_not_crash(tool: ContextRulesTool) -> None:
    result = await tool.execute({"time_of_day": "15:32"})
    assert "fatigue_level" in result
    assert "time_period" in result
    assert "safety_note" in result
    assert "weather_advisory" in result
    assert "recommendation_hint" in result


@pytest.mark.asyncio
async def test_all_optional_fields_provided(tool: ContextRulesTool) -> None:
    result = await tool.execute({
        "time_of_day": "15:32",
        "step_count": 6200,
        "weather_condition": "clear",
        "temperature_c": 22.0,
        "latitude": 41.0086,
        "longitude": 28.9802,
    })
    assert result["fatigue_level"] == "moderate"
    assert result["time_period"] == "afternoon"
    assert result["weather_advisory"] == "comfortable"


# ── Gemini declaration ────────────────────────────────────────────────────────

def test_to_gemini_declaration_has_required_fields(tool: ContextRulesTool) -> None:
    decl = tool.to_gemini_declaration()
    assert decl["name"] == "evaluate_context_rules"
    assert "description" in decl
    assert "parameters" in decl
    assert "time_of_day" in decl["parameters"]["required"]
