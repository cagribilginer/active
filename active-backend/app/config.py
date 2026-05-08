from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    AWS_ACCESS_KEY_ID: str = ""
    AWS_SECRET_ACCESS_KEY: str = ""
    AWS_REGION: str = "us-east-1"
    BEDROCK_AGENT_MODEL_SONNET: str = "us.anthropic.claude-sonnet-4-5-20250929-v1:0"
    BEDROCK_AGENT_MODEL_HAIKU: str = "us.anthropic.claude-haiku-4-5-20251001-v1:0"
    BEDROCK_EMBED_MODEL: str = "amazon.titan-embed-text-v2:0"
    BEDROCK_EMBED_DIMENSIONS: int = 512
    SUPABASE_URL: str = ""
    SUPABASE_SERVICE_KEY: str = ""
    SUPABASE_JWT_SECRET: str = ""
    REDIS_URL: str = "redis://localhost:6379/0"
    GOOGLE_PLACES_API_KEY: str = ""
    GOOGLE_ROUTES_API_KEY: str = ""
    API_KEY: str = ""
    QDRANT_URL: str = "http://localhost:6333"
    QDRANT_API_KEY: str = ""
    MEMORY_ENABLED: bool = False
    # "dev" → permissive CORS; anything else with BACKEND_PUBLIC_DOMAIN set → strict
    ENVIRONMENT: str = "dev"
    BACKEND_PUBLIC_DOMAIN: str = ""

    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")


@lru_cache
def get_settings() -> Settings:
    return Settings()
