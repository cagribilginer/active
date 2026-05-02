from fastapi import FastAPI
from backend.agents.monitor_agent import MonitorAgent
from backend.services.safety.bedrock_reasoner import BedrockSafetyReasoner

app = FastAPI()

# Initialize services
safety_reasoner = BedrockSafetyReasoner()
monitor_agent = MonitorAgent(safety_reasoner)

@app.post("/monitor/check-location")
async def check_location(request: dict):
    location = tuple(request.get("location", [0, 0]))
    context = request.get("context", {})
    alert = await monitor_agent.check_current_location_safety(location, context)
    return alert

@app.post("/monitor/evaluate-routes")
async def evaluate_routes(request: dict):
    routes = request.get("routes", [])
    result = await monitor_agent.evaluate_route_safety(routes)
    return result
