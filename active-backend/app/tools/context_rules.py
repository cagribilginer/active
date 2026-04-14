from app.tools.base import Tool
from app.utils import logging as log


class ContextRulesTool(Tool):
    @property
    def name(self) -> str:
        return "evaluate_context_rules"

    @property
    def description(self) -> str:
        return (
            "Evaluate situational signals like time of day, fatigue from step count, "
            "weather suitability, and nighttime safety. Call this at the start of every "
            "request to understand the user's current physical state."
        )

    @property
    def parameters(self) -> dict:
        return {
            "type": "object",
            "properties": {
                "step_count": {
                    "type": "integer",
                    "description": "Steps taken in the current session.",
                },
                "time_of_day": {
                    "type": "string",
                    "description": "Local time in HH:MM 24h format.",
                },
                "weather_condition": {
                    "type": "string",
                    "description": "Current weather condition (e.g. clear, rain, storm).",
                },
                "temperature_c": {
                    "type": "number",
                    "description": "Current temperature in Celsius.",
                },
                "latitude": {
                    "type": "number",
                    "description": "Current GPS latitude.",
                },
                "longitude": {
                    "type": "number",
                    "description": "Current GPS longitude.",
                },
            },
            "required": ["time_of_day"],
        }

    async def execute(self, args: dict) -> dict:
        step_count: int | None = args.get("step_count")
        time_of_day: str = args.get("time_of_day", "00:00")
        weather_condition: str | None = args.get("weather_condition")
        temperature_c: float | None = args.get("temperature_c")

        fatigue_level = self._evaluate_fatigue(step_count)
        time_period = self._evaluate_time_period(time_of_day)
        safety_note = "nighttime_travel" if time_period == "night" else "none"
        weather_advisory = self._evaluate_weather(weather_condition, temperature_c)
        recommendation_hint = self._build_recommendation_hint(
            fatigue_level, time_period, weather_advisory
        )

        result = {
            "fatigue_level": fatigue_level,
            "time_period": time_period,
            "safety_note": safety_note,
            "weather_advisory": weather_advisory,
            "recommendation_hint": recommendation_hint,
        }

        log.TOOLS.info(f"evaluate_context_rules → fatigue={fatigue_level} time={time_period} weather={weather_advisory}")
        return result

    def _evaluate_fatigue(self, step_count: int | None) -> str:
        if step_count is None:
            return "unknown"
        if step_count < 3000:
            return "low"
        if step_count <= 8000:
            return "moderate"
        return "high"

    def _evaluate_time_period(self, time_of_day: str) -> str:
        try:
            hour = int(time_of_day.split(":")[0])
        except (ValueError, IndexError):
            return "unknown"
        if 6 <= hour < 12:
            return "morning"
        if 12 <= hour < 17:
            return "afternoon"
        if 17 <= hour < 21:
            return "evening"
        return "night"

    def _evaluate_weather(self, condition: str | None, temperature_c: float | None) -> str:
        if condition is None:
            return "unknown"
        condition_lower = condition.lower()
        if condition_lower in ("rain", "storm"):
            return "stay_dry"
        if condition_lower in ("cold", "snow") or (temperature_c is not None and temperature_c < 5):
            return "stay_warm"
        if condition_lower == "hot" or (temperature_c is not None and temperature_c > 35):
            return "stay_cool"
        return "comfortable"

    def _build_recommendation_hint(
        self, fatigue_level: str, time_period: str, weather_advisory: str
    ) -> str:
        if fatigue_level == "high":
            if time_period in ("evening", "night"):
                return "User is fatigued in the evening — suggest nearby rest or dining options"
            return "User is fatigued — suggest a rest stop, café, or shorter route"
        if fatigue_level == "moderate":
            if time_period == "afternoon":
                return "Moderate fatigue in the afternoon — a short break or snack stop could help"
            return "User has moderate energy — balance exploration with rest"
        if time_period == "morning" and weather_advisory == "comfortable":
            return "Morning with good weather — great time for outdoor exploration"
        if weather_advisory == "stay_dry":
            return "Rainy conditions — suggest indoor attractions or covered routes"
        if weather_advisory == "stay_warm":
            return "Cold conditions — suggest warm indoor venues"
        if weather_advisory == "stay_cool":
            return "Hot conditions — suggest shaded or air-conditioned venues"
        return "Conditions are good for exploration"
