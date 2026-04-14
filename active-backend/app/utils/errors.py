from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse


class ActiveBaseError(Exception):
    def __init__(self, message: str, detail: dict | None = None) -> None:
        super().__init__(message)
        self.message = message
        self.detail = detail or {}


class AgentError(ActiveBaseError):
    pass


class ToolError(ActiveBaseError):
    pass


class ExternalAPIError(ActiveBaseError):
    pass


class CacheError(ActiveBaseError):
    pass


class DatabaseError(ActiveBaseError):
    pass


def register_exception_handlers(app: FastAPI) -> None:
    @app.exception_handler(AgentError)
    async def agent_error_handler(request: Request, exc: AgentError) -> JSONResponse:
        return JSONResponse(
            status_code=500,
            content={"error": "agent_error", "message": exc.message, "detail": exc.detail},
        )

    @app.exception_handler(ExternalAPIError)
    async def external_api_error_handler(request: Request, exc: ExternalAPIError) -> JSONResponse:
        return JSONResponse(
            status_code=502,
            content={"error": "external_api_error", "message": exc.message, "detail": exc.detail},
        )

    @app.exception_handler(ToolError)
    async def tool_error_handler(request: Request, exc: ToolError) -> JSONResponse:
        return JSONResponse(
            status_code=500,
            content={"error": "tool_error", "message": exc.message, "detail": exc.detail},
        )

    @app.exception_handler(CacheError)
    async def cache_error_handler(request: Request, exc: CacheError) -> JSONResponse:
        return JSONResponse(
            status_code=500,
            content={"error": "cache_error", "message": exc.message, "detail": exc.detail},
        )

    @app.exception_handler(DatabaseError)
    async def database_error_handler(request: Request, exc: DatabaseError) -> JSONResponse:
        return JSONResponse(
            status_code=500,
            content={"error": "database_error", "message": exc.message, "detail": exc.detail},
        )
