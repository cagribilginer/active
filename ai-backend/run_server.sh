#!/bin/bash
# Script to run the AI backend server

# Activate venv
source ../.venv/bin/activate

echo "Getting local IP..."
IP=$(ipconfig getifaddr en0)

echo "IP: $IP"

echo "Updating Flutter .env file..."
echo "BASE_URL=http://$IP:8000" > ../.env

# Run the server
echo "Starting backend..."
uvicorn server:app --host 0.0.0.0 --port 8000 --reload