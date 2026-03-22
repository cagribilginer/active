from fastapi import FastAPI
import requests

app = FastAPI()

@app.post("/chat")
async def chat(data: dict):
    prompt = data.get("prompt")

    response = requests.post(
        "http://localhost:11434/api/generate",
        json={
            "model": "llama3",
            "prompt": prompt,
            "stream": False
        }
    )

    return {
        "response": response.json()["response"]
    }