from langgraph.checkpoint.memory import InMemorySaver
from fastapi.testclient import TestClient

from src.agents.multi_agent_graph import build_multi_agent
from src.api.routes import project as project_module
from src.core.config import settings
from src.main import app
from tests.fakes import ScriptedLLM

settings.ENABLE_DEV_AUTH = True
client = TestClient(app)


DESIGN = (
    "===ARCHITECTURE===\n"
    "Architecture: card data goes to the payment provider; only tokens reach the backend.\n"
    "===API SPEC===\n"
    "POST /pay {payment_token, amount}"
)

SCOPE = "Scope: card flow, gateway logging."
DRAFT = "Draft findings: tokens only; scoping present."
APPROVE = "APPROVED\nOnly tokens flow through the backend."


def test_design_stream_requires_auth():
    response = client.post(
        "/project/design/stream",
        json={"requirements": "billing api", "session_id": "s1"},
    )
    assert response.status_code == 401


def test_design_stream_emits_nodes_and_final(monkeypatch):
    llm = ScriptedLLM([DESIGN, SCOPE, DRAFT, APPROVE])
    graph = build_multi_agent(llm=llm, checkpointer=InMemorySaver())
    monkeypatch.setattr(project_module, "get_multi_agent_app", lambda: graph)

    token = client.post("/auth/token", json={"username": "keke"}).json()["access_token"]
    response = client.post(
        "/project/design/stream",
        json={"requirements": "billing api", "session_id": "s-stream"},
        headers={"Authorization": f"Bearer {token}"},
    )

    assert response.status_code == 200
    assert response.headers["content-type"].startswith("text/event-stream")
    body = response.text
    assert "event: node" in body
    assert '"node": "designer"' in body
    assert "event: final" in body
    assert '"approved": true' in body


def _run(coro):
    import asyncio
    return asyncio.run(coro)


def test_heartbeat_pings_while_the_run_is_quiet():
    import asyncio

    async def slow():
        await asyncio.sleep(0.25)
        yield "event: final\ndata: {}\n\n"

    async def collect():
        return [item async for item in project_module._with_heartbeat(slow(), 0.05)]

    items = _run(collect())
    assert items[-1].startswith("event: final")
    assert items.count(project_module.SSE_PING) >= 2
    assert project_module.SSE_PING.startswith(":")  # an SSE comment: clients ignore it


def test_heartbeat_stops_the_run_when_the_client_goes_away():
    import asyncio
    state = {"cancelled": False}

    async def endless():
        try:
            while True:
                await asyncio.sleep(0.01)
                yield "event: token\ndata: {}\n\n"
        except asyncio.CancelledError:
            state["cancelled"] = True
            raise

    async def disconnect_after_one():
        stream = project_module._with_heartbeat(endless(), 1)
        await stream.__anext__()
        await stream.aclose()

    _run(disconnect_after_one())
    assert state["cancelled"] is True
