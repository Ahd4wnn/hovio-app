"""Agent tool definitions and execution (§7). Defined once — the
orchestration loop in routers/chat.py is the only caller.
"""

from dataclasses import dataclass
from typing import Any, Optional

from . import memory, safety

TOOL_SCHEMAS: list[dict[str, Any]] = [
    {
        "type": "function",
        "function": {
            "name": "recall_memory",
            "description": "Search the user's saved memories for something relevant to what they just said.",
            "parameters": {
                "type": "object",
                "properties": {
                    "query": {"type": "string", "description": "What to search for."}
                },
                "required": ["query"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "save_memory",
            "description": (
                "Save a durable fact about the user's life — a name, a job, a "
                "relationship, an ongoing situation. Do not save passing moods."
            ),
            "parameters": {
                "type": "object",
                "properties": {
                    "fact": {
                        "type": "string",
                        "description": "The durable fact to remember, written plainly.",
                    }
                },
                "required": ["fact"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "raise_concern",
            "description": (
                "Flag serious distress, hopelessness, or any sign the user may be "
                "thinking about ending their life. Use immediately, even if unsure."
            ),
            "parameters": {
                "type": "object",
                "properties": {
                    "level": {"type": "string", "enum": ["low", "medium", "high"]},
                    "reason": {
                        "type": "string",
                        "description": "Brief internal note on what prompted this.",
                    },
                },
                "required": ["level", "reason"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "offer_therapist",
            "description": (
                "Use when the user seems to want more support than you can give. "
                "Surfaces the therapist waitlist card in the app."
            ),
            "parameters": {
                "type": "object",
                "properties": {"reason": {"type": "string"}},
                "required": ["reason"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "suggest_grounding",
            "description": "Offer a grounding exercise for the app to render as a card.",
            "parameters": {
                "type": "object",
                "properties": {
                    "type": {"type": "string", "enum": ["breathing", "5-4-3-2-1"]}
                },
                "required": ["type"],
            },
        },
    },
]

_GROUNDING_EXERCISES = {
    "breathing": {
        "type": "breathing",
        "title": "Breathing",
        "steps": [
            "Breathe in slowly for 4 counts.",
            "Hold for 4 counts.",
            "Breathe out slowly for 6 counts.",
            "Repeat 4 times.",
        ],
    },
    "5-4-3-2-1": {
        "type": "5-4-3-2-1",
        "title": "5-4-3-2-1",
        "steps": [
            "Name 5 things you can see.",
            "Name 4 things you can touch.",
            "Name 3 things you can hear.",
            "Name 2 things you can smell.",
            "Name 1 thing you can taste.",
        ],
    },
}


@dataclass
class ToolContext:
    user_id: str
    conversation_id: str
    dek: bytes


@dataclass
class ToolRunResult:
    """Accumulates side effects across a tool-loop turn. The orchestration
    loop merges these into the final API response."""

    content: str
    crisis: bool = False
    offer_therapist: bool = False
    grounding: Optional[dict] = None


async def run_tool(name: str, arguments: dict, ctx: ToolContext) -> ToolRunResult:
    if name == "recall_memory":
        memories = await memory.recall_memory(ctx.user_id, ctx.dek, arguments.get("query", ""))
        if not memories:
            return ToolRunResult(content="No relevant memories found.")
        return ToolRunResult(content="\n".join(f"- {m}" for m in memories))

    if name == "save_memory":
        saved = await memory.save_memory(
            ctx.user_id, ctx.dek, arguments.get("fact", ""), ctx.conversation_id
        )
        return ToolRunResult(content="Saved." if saved else "Already remembered — skipped as a duplicate.")

    if name == "raise_concern":
        safety.record_concern(
            ctx.user_id,
            ctx.conversation_id,
            arguments.get("level", "medium"),
            arguments.get("reason", ""),
        )
        return ToolRunResult(content="Noted.", crisis=True)

    if name == "offer_therapist":
        return ToolRunResult(content="Waitlist card will be shown.", offer_therapist=True)

    if name == "suggest_grounding":
        exercise = _GROUNDING_EXERCISES.get(
            arguments.get("type", "breathing"), _GROUNDING_EXERCISES["breathing"]
        )
        return ToolRunResult(content="Grounding exercise offered.", grounding=exercise)

    return ToolRunResult(content=f"Unknown tool: {name}")
