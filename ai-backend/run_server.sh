#!/bin/bash
# Script to run the AI backend server

cd "$(dirname "$0")"

# Activate virtual environment
source venv/bin/activate

# Run the server
uvicorn server:app --host 0.0.0.0 --port 8000 --reload
