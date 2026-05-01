from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator

Coordinate = tuple[float, float]

RouteType = Literal["urban", "suburban", "rural", "highway", "mixed"]


class SafetyAssessment(BaseModel):
    """Output produced by the MonitorAgent safety evaluator for a given route."""

    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "safety_score": 72,
                "confidence": 85,
                "reasoning": (
                    "The route passes through a well-lit commercial district for most of its length. "
                    "A short segment crosses an underpass that is isolated after dark. "
                    "Overall risk is moderate-low given current daylight conditions."
                ),
                "risk_factors": ["underpass at km 1.4", "low foot traffic after 22:00"],
                "positive_factors": ["well-lit main boulevard", "busy commercial area", "CCTV coverage"],
            }
        }
    )

    safety_score: Annotated[int, Field(ge=0, le=100, description="Overall safety score from 0 (most dangerous) to 100 (safest).")]
    confidence: Annotated[int, Field(ge=0, le=100, description="Model confidence in the assessment, 0–100.")]
    reasoning: str = Field(description="2–3 sentence explanation of the score and key contributing factors.")
    risk_factors: list[str] = Field(default_factory=list, description="Observed hazards or concerns along the route.")
    positive_factors: list[str] = Field(default_factory=list, description="Safety-positive observations along the route.")


class RouteEvaluation(BaseModel):
    """Input submitted to the MonitorAgent safety evaluator describing a candidate route."""

    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "route_id": "route_abc123",
                "origin": [41.0082, 28.9784],
                "destination": [41.0136, 28.9550],
                "route_geometry": [
                    [41.0082, 28.9784],
                    [41.0100, 28.9700],
                    [41.0136, 28.9550],
                ],
                "distance_meters": 2340,
                "duration_seconds": 1800,
                "route_type": "urban",
                "terrain_types": ["sidewalk", "pedestrian_zone"],
            }
        }
    )

    route_id: str = Field(description="Unique identifier for this route candidate.")
    origin: Coordinate = Field(description="Starting point as (latitude, longitude).")
    destination: Coordinate = Field(description="End point as (latitude, longitude).")
    route_geometry: list[Coordinate] = Field(description="Ordered waypoints defining the route path; minimum 2 points.")
    distance_meters: int = Field(description="Total route distance in metres.")
    duration_seconds: int = Field(description="Estimated travel duration in seconds.")
    route_type: RouteType = Field(default="mixed", description="Dominant environment type of the route.")
    terrain_types: list[str] = Field(default_factory=list, description="Surface or terrain tags along the route (e.g. 'sidewalk', 'stairs').")

    @field_validator("route_geometry")
    @classmethod
    def geometry_min_two_points(cls, v: list[Coordinate]) -> list[Coordinate]:
        if len(v) < 2:
            raise ValueError("route_geometry must contain at least 2 waypoints")
        return v
