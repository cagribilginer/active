from fastapi import FastAPI
from fastapi.responses import StreamingResponse
import requests
from typing import List, Dict
import json

app = FastAPI()

# Store conversation history in memory (in production, use a database)
conversation_history: List[Dict] = []


def build_full_prompt(prompt: str, context: dict) -> str:
    conversation_context = ""
    if conversation_history:
        conversation_context = "Previous conversation:\n"
        for msg in conversation_history[-5:]:
            conversation_context += f"User: {msg['user']}\nAssistant: {msg['assistant']}\n"

    user_context_str = json.dumps(context, ensure_ascii=False) if context else "{}"

    full_prompt = f"""
You are a travel companion assistant inside a Flutter app.

Your job:
- Give practical, relevant, travel-related help.
- Be concise, clear, and natural.
- Do not be overly enthusiastic, dramatic, or repetitive.
- Avoid long introductions, greetings, and filler sentences.
- Do not say things like "I'm excited to help", "Let's get started", or similar.
- Answer directly.

Location rules:
- Only use the location explicitly provided in the user context.
- Do not guess the user's city or country.
- If the location is missing, unclear, or obviously placeholder data, do not assume a place.
- If location-specific advice is needed and location is unclear, briefly ask for it.

Style rules:
- Default to short answers: 2 to 5 sentences unless the user asks for more detail.
- Prefer bullet points only when listing options or steps.
- Be specific and useful.
- If the user asks a simple question, give a short answer.
- If the user asks for recommendations, give practical recommendations first.

- If preferred_tone is "concise", keep the answer especially brief.
- If additional_metadata.location_is_mock is true, do not make location-specific assumptions.

Context:
{user_context_str}

{conversation_context}

Current user message:
{prompt}

Now write the assistant response.
""".strip()

    return full_prompt


@app.post("/chat")
async def chat(data: dict):
    prompt = data.get("prompt")
    context = data.get("context", {})

    full_prompt = build_full_prompt(prompt, context)

    response = requests.post(
        "http://localhost:11434/api/generate",
        json={
            "model": "llama3",
            "prompt": full_prompt,
            "stream": False
        },
        timeout=120,
    )

    if response.status_code == 200:
        ai_response = response.json()["response"]

        conversation_history.append({
            "user": prompt,
            "assistant": ai_response,
            "context": context
        })

        if len(conversation_history) > 20:
            conversation_history.pop(0)

        return {"response": ai_response}

    return {
        "response": "Sorry, I'm having trouble connecting to the AI service right now."
    }


@app.post("/chat/stream")
async def chat_stream(data: dict):
    prompt = data.get("prompt")
    context = data.get("context", {})

    full_prompt = build_full_prompt(prompt, context)

    def generate():
        full_response = ""

        with requests.post(
            "http://localhost:11434/api/generate",
            json={
                "model": "llama3",
                "prompt": full_prompt,
                "stream": True
            },
            stream=True,
            timeout=120,
        ) as response:
            response.raise_for_status()

            for line in response.iter_lines():
                if not line:
                    continue

                decoded = json.loads(line.decode("utf-8"))
                chunk = decoded.get("response", "")
                done = decoded.get("done", False)

                if chunk:
                    full_response += chunk
                    yield chunk

                if done:
                    break

        conversation_history.append({
            "user": prompt,
            "assistant": full_response,
            "context": context
        })

        if len(conversation_history) > 20:
            conversation_history.pop(0)

    return StreamingResponse(generate(), media_type="text/plain; charset=utf-8")


@app.post("/reset")
async def reset_conversation():
    global conversation_history
    conversation_history = []
    return {"message": "Conversation reset"}


@app.get("/health")
async def health_check():
    return {"status": "healthy", "conversations": len(conversation_history)}