from fastapi import FastAPI
import requests
from typing import List, Dict
import json

app = FastAPI()

# Store conversation history in memory (in production, use a database)
conversation_history: List[Dict] = []

@app.post("/chat")
async def chat(data: dict):
    prompt = data.get("prompt")
    context = data.get("context", {})

    # Build conversation context
    conversation_context = ""
    if conversation_history:
        conversation_context = "Previous conversation:\n"
        for msg in conversation_history[-5:]:  # Last 5 messages for context
            conversation_context += f"User: {msg['user']}\nAssistant: {msg['assistant']}\n"

    # Add user context if provided
    user_context_str = ""
    if context:
        user_context_str = f"\nUser context: {json.dumps(context)}\n"

    # Create full prompt with context
    full_prompt = f"""You are a helpful AI travel companion. Help users with travel-related questions, recommendations, and assistance.

{user_context_str}
{conversation_context}
Current user message: {prompt}

Please provide a helpful, friendly response as a travel companion."""

    response = requests.post(
        "http://localhost:11434/api/generate",
        json={
            "model": "llama3",
            "prompt": full_prompt,
            "stream": False
        }
    )

    if response.status_code == 200:
        ai_response = response.json()["response"]

        # Store conversation
        conversation_history.append({
            "user": prompt,
            "assistant": ai_response,
            "context": context
        })

        # Keep only last 20 conversations
        if len(conversation_history) > 20:
            conversation_history.pop(0)

        return {
            "response": ai_response
        }
    else:
        return {
            "response": "Sorry, I'm having trouble connecting to the AI service right now."
        }

@app.post("/reset")
async def reset_conversation():
    """Reset conversation history"""
    global conversation_history
    conversation_history = []
    return {"message": "Conversation reset"}

@app.get("/health")
async def health_check():
    """Health check endpoint"""
    return {"status": "healthy", "conversations": len(conversation_history)}