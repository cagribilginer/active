#!/bin/bash

# Activate venv
source ../.venv/bin/activate

echo "Getting local IP..."
IP=$(ipconfig getifaddr en0)

echo "IP: $IP"

ENV_FILE="../.env"

echo "Updating BASE_URL in .env file..."

# Eğer BASE_URL varsa değiştir, yoksa ekle
if grep -q "^BASE_URL=" "$ENV_FILE"; then
    sed -i '' "s|^BASE_URL=.*|BASE_URL=http://$IP:8000|" "$ENV_FILE"
else
    echo "BASE_URL=http://$IP:8000" >> "$ENV_FILE"
fi

# Run the server
echo "Starting backend..."
uvicorn server:app --host 0.0.0.0 --port 8000 --reload