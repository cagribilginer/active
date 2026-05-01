import pytest
from pydantic import ValidationError

from app.models.safety import RouteEvaluation, SafetyAssessment

VALID_GEOMETRY = [(41.0082, 28.9784), (41.0100, 28.9700), (41.0136, 28.9550)]


# --- SafetyAssessment ---


def test_safety_assessment_valid() -> None:
    sa = SafetyAssessment(
        safety_score=72,
        confidence=85,
        reasoning="The route is mostly well-lit. A short underpass segment adds minor risk. Overall moderate-low danger.",
    )
    assert sa.safety_score == 72
    assert sa.confidence == 85
    assert sa.risk_factors == []
    assert sa.positive_factors == []


def test_safety_assessment_boundary_zero() -> None:
    sa = SafetyAssessment(safety_score=0, confidence=0, reasoning="Worst case scenario assessed.")
    assert sa.safety_score == 0
    assert sa.confidence == 0


def test_safety_assessment_boundary_hundred() -> None:
    sa = SafetyAssessment(safety_score=100, confidence=100, reasoning="Perfectly safe route confirmed.")
    assert sa.safety_score == 100
    assert sa.confidence == 100


def test_safety_assessment_score_below_minimum() -> None:
    with pytest.raises(ValidationError):
        SafetyAssessment(safety_score=-1, confidence=50, reasoning="Invalid.")


def test_safety_assessment_score_above_maximum() -> None:
    with pytest.raises(ValidationError):
        SafetyAssessment(safety_score=101, confidence=50, reasoning="Invalid.")


def test_safety_assessment_confidence_below_minimum() -> None:
    with pytest.raises(ValidationError):
        SafetyAssessment(safety_score=50, confidence=-1, reasoning="Invalid.")


def test_safety_assessment_confidence_above_maximum() -> None:
    with pytest.raises(ValidationError):
        SafetyAssessment(safety_score=50, confidence=101, reasoning="Invalid.")


def test_safety_assessment_with_factors() -> None:
    sa = SafetyAssessment(
        safety_score=60,
        confidence=70,
        reasoning="Mixed conditions along the route.",
        risk_factors=["dark street", "isolated area"],
        positive_factors=["well-lit", "busy area"],
    )
    assert "dark street" in sa.risk_factors
    assert "well-lit" in sa.positive_factors


def test_safety_assessment_missing_required_fields() -> None:
    with pytest.raises(ValidationError):
        SafetyAssessment(safety_score=50)  # missing confidence and reasoning


# --- RouteEvaluation ---


def test_route_evaluation_valid() -> None:
    re = RouteEvaluation(
        route_id="route_abc123",
        origin=(41.0082, 28.9784),
        destination=(41.0136, 28.9550),
        route_geometry=VALID_GEOMETRY,
        distance_meters=2340,
        duration_seconds=1800,
    )
    assert re.route_id == "route_abc123"
    assert re.route_type == "mixed"
    assert re.terrain_types == []


def test_route_evaluation_geometry_exactly_two_points() -> None:
    re = RouteEvaluation(
        route_id="r1",
        origin=(0.0, 0.0),
        destination=(1.0, 1.0),
        route_geometry=[(0.0, 0.0), (1.0, 1.0)],
        distance_meters=100,
        duration_seconds=60,
    )
    assert len(re.route_geometry) == 2


def test_route_evaluation_geometry_single_point_fails() -> None:
    with pytest.raises(ValidationError):
        RouteEvaluation(
            route_id="r1",
            origin=(0.0, 0.0),
            destination=(1.0, 1.0),
            route_geometry=[(0.0, 0.0)],
            distance_meters=100,
            duration_seconds=60,
        )


def test_route_evaluation_geometry_empty_fails() -> None:
    with pytest.raises(ValidationError):
        RouteEvaluation(
            route_id="r1",
            origin=(0.0, 0.0),
            destination=(1.0, 1.0),
            route_geometry=[],
            distance_meters=100,
            duration_seconds=60,
        )


def test_route_evaluation_route_types() -> None:
    for route_type in ("urban", "suburban", "rural", "highway", "mixed"):
        re = RouteEvaluation(
            route_id="r1",
            origin=(0.0, 0.0),
            destination=(1.0, 1.0),
            route_geometry=[(0.0, 0.0), (1.0, 1.0)],
            distance_meters=500,
            duration_seconds=300,
            route_type=route_type,
        )
        assert re.route_type == route_type


def test_route_evaluation_invalid_route_type() -> None:
    with pytest.raises(ValidationError):
        RouteEvaluation(
            route_id="r1",
            origin=(0.0, 0.0),
            destination=(1.0, 1.0),
            route_geometry=[(0.0, 0.0), (1.0, 1.0)],
            distance_meters=500,
            duration_seconds=300,
            route_type="underwater",
        )


def test_route_evaluation_missing_required_fields() -> None:
    with pytest.raises(ValidationError):
        RouteEvaluation(route_id="r1")  # missing most required fields
