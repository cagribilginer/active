from fastapi import FastAPI
from fastapi.responses import StreamingResponse
import requests
from typing import List, Dict
import json
import os
from dotenv import load_dotenv
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
load_dotenv(BASE_DIR / ".env")

app = FastAPI()

GEMINI_API_KEY = os.getenv("GEMINI_API_KEY")
print("Loaded key:", GEMINI_API_KEY[:10] if GEMINI_API_KEY else None)

conversation_history: List[Dict] = []


def build_full_prompt(prompt: str, context: dict) -> str:
    conversation_context = ""
    if conversation_history:
        conversation_context = "Previous conversation:\n"
        for msg in conversation_history[-5:]:
            conversation_context += f"User: {msg['user']}\nAssistant: {msg['assistant']}\n"

    user_context_str = json.dumps(context, ensure_ascii=False) if context else "{}"

    return f"""
You are a travel companion assistant inside a Flutter app.

Your job:
- Give practical, relevant, travel-related help.
- Be concise, clear, and natural.
- Do not be overly enthusiastic, dramatic, or repetitive.
- Avoid long introductions, greetings, and filler sentences.
- Answer directly.

Location rules:
- Distinguish between the user's current location and the destination mentioned in the message.
- If the user explicitly mentions a city or destination, use that destination for the answer.
- Do not ask for the user's current location if the question is clearly about a named destination.
- Only ask for location when the request depends on the user's actual current position and no destination was provided.
- If additional_metadata.location_is_mock is true, do not rely on the provided coordinates for destination-specific answers.
- Do not guess the user's city or country unless explicitly provided.

Weather/travel planning rules:
- For questions like "temperature in Istanbul" or "plan a trip to Istanbul", treat Istanbul as the target place.
- If live or real-time data is required and you do not actually have access to live data, say so briefly instead of inventing it.
- If the user asks for a travel plan for a named city, create the plan for that city without asking for current location.

Style rules:
- Default to short answers: 2 to 5 sentences unless the user asks for more detail.
- Prefer bullet points only for steps, itineraries, or option lists.
- If preferred_tone is "concise", keep the answer especially brief.

Context:
{user_context_str}

{conversation_context}

Current user message:
{prompt}

Now write the assistant response.
""".strip()


import time

def call_gemini(full_prompt: str):
    if not GEMINI_API_KEY:
        return None, "GEMINI_API_KEY is missing"

    url = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-lite:generateContent"

    last_error = None

    for attempt in range(3):
        response = requests.post(
            url,
            headers={
                "Content-Type": "application/json",
                "X-goog-api-key": GEMINI_API_KEY,
            },
            json={
                "contents": [
                    {
                        "parts": [{"text": full_prompt}]
                    }
                ]
            },
            timeout=60,
        )

        print("Gemini status:", response.status_code)
        print("Gemini body:", response.text)

        if response.status_code == 200:
            data = response.json()
            try:
                text = data["candidates"][0]["content"]["parts"][0]["text"]
                return text, None
            except Exception as e:
                return None, f"Unexpected Gemini response format: {e} - {data}"

        last_error = f"Gemini API error: {response.status_code} - {response.text}"

        if response.status_code == 503 and attempt < 2:
            time.sleep(2 * (attempt + 1))
            continue

        break

    return None, last_error

@app.post("/chat")
async def chat(data: dict):
    prompt = data.get("prompt")
    context = data.get("context", {})

    full_prompt = build_full_prompt(prompt, context)
    text, error = call_gemini(full_prompt)

    if error:
        return {"response": error}

    conversation_history.append({
        "user": prompt,
        "assistant": text,
        "context": context
    })

    if len(conversation_history) > 20:
        conversation_history.pop(0)

    return {"response": text}


@app.post("/chat/stream")
async def chat_stream(data: dict):
    prompt = data.get("prompt")
    context = data.get("context", {})

    full_prompt = build_full_prompt(prompt, context)

    def generate():
        text, error = call_gemini(full_prompt)

        if error:
            yield error
            return

        for word in text.split():
            yield word + " "

    return StreamingResponse(generate(), media_type="text/plain; charset=utf-8")


@app.get("/health")
async def health():
    return {
        "status": "ok",
        "has_key": bool(GEMINI_API_KEY),
    }