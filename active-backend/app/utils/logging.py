import logging
import sys


def get_logger(tag: str) -> logging.Logger:
    logger = logging.getLogger(tag)
    if not logger.handlers:
        handler = logging.StreamHandler(sys.stdout)
        formatter = logging.Formatter(f"{tag} %(message)s")
        handler.setFormatter(formatter)
        logger.addHandler(handler)
        logger.setLevel(logging.INFO)
        logger.propagate = False
    return logger


API = get_logger("[API]")
AGENT = get_logger("[AGENT]")
TOOLS = get_logger("[TOOLS]")
CACHE = get_logger("[CACHE]")
DB = get_logger("[DB]")
