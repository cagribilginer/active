from abc import ABC, abstractmethod

from app.models.safety import RouteEvaluation, SafetyAssessment


class ISafetyReasoner(ABC):
    """Abstract interface for safety evaluation services.

    Concrete implementations may back this with an LLM, a rule-based engine,
    or any other reasoning strategy. Callers depend only on this contract.
    """

    @abstractmethod
    async def evaluate(
        self, evaluation: RouteEvaluation, time_of_day: str | None = None
    ) -> SafetyAssessment:
        """Assess the safety of a candidate route.

        Args:
            evaluation: Fully populated RouteEvaluation describing the route.
            time_of_day: Optional ``HH:MM`` (24h) local time. When provided,
                implementations should factor day/night context into scoring.

        Returns:
            SafetyAssessment with a 0–100 safety score, confidence level,
            human-readable reasoning, and lists of risk/positive factors.

        Raises:
            ValueError: If the evaluation input is structurally invalid or
                contains coordinates outside acceptable bounds.
            RuntimeError: If the underlying reasoning service is unavailable
                or returns an unrecoverable error.
        """

    @abstractmethod
    async def health_check(self) -> bool:
        """Check whether the reasoning service is reachable and operational.

        Returns:
            True if the service can accept evaluate() calls, False otherwise.
            This method must not raise — failures must be caught and returned
            as False so callers can degrade gracefully.
        """
