"""AI generation endpoints for educational content.

Uses Google's Gemini API to generate lesson notes and exam questions.
"""

from __future__ import annotations

import asyncio
import json
import os
from functools import lru_cache
from typing import Literal

from fastapi import APIRouter, HTTPException
from pydantic import BaseModel, Field

try:
    from google import genai
    from google.genai import types
except Exception:  # pragma: no cover - optional dependency at import time
    genai = None
    types = None


router = APIRouter(prefix="/ai", tags=["ai"])

# One fast Flash model, overridable. The client is built once (cached) instead
# of listing models on every request, which added a Google round-trip to
# every Generate tap.
GEMINI_MODEL = os.getenv("GEMINI_MODEL", "gemini-2.0-flash")


@lru_cache(maxsize=1)
def _get_client() -> genai.Client:
    if genai is None:
        raise HTTPException(
            status_code=503,
            detail="google-genai package not installed. Add it to requirements.txt.",
        )
    api_key = os.getenv("GEMINI_API_KEY")
    if not api_key or api_key == "your-gemini-api-key-here":
        raise HTTPException(
            status_code=503,
            detail="GEMINI_API_KEY not configured on the server.",
        )
    return genai.Client(api_key=api_key)


class GenerateRequest(BaseModel):
    subject: str = Field(min_length=1, max_length=100)
    class_name: str = Field(min_length=1, max_length=50, alias="class")
    term: str = Field(min_length=1, max_length=50)
    topic: str = Field(min_length=1, max_length=200)
    # The app sends lessonNote / lessonPlan / examQuestions. This used to only
    # accept lessonNote / exam, so the other two failed instantly with 422.
    kind: Literal["lessonNote", "lessonPlan", "examQuestions"] = "lessonNote"


class MediaItem(BaseModel):
    id: str
    type: Literal["image", "video", "document"]
    url: str
    altText: str = ""
    caption: str = ""
    metadata: dict = Field(default_factory=dict)


class GenerateResponse(BaseModel):
    title: str
    content: str
    media: list[MediaItem] = Field(default_factory=list)


def _build_system_prompt(kind: str) -> str:
    """Build the strict system prompt that forces JSON-only output."""
    base = """You are an expert Nigerian curriculum educational content generator.
You MUST return ONLY a valid JSON object matching the exact structure below.
NO markdown formatting, NO code blocks, NO extra text, NO explanations.

Required JSON structure:
{
  "title": "string",
  "content": "string (markdown formatted)",
  "media": [
    {
      "id": "string",
      "type": "image|video|document",
      "url": "string",
      "altText": "string",
      "caption": "string",
      "metadata": {}
    }
  ]
}"""

    if kind == "lessonNote":
        specific = """
Generate a comprehensive lesson note for a Nigerian secondary school class.
Include:
- Clear learning objectives
- Introduction/Set induction
- Step-by-step content delivery with examples
- Class activities/exercises
- Evaluation/assessment
- Summary/conclusion
- References to Nigerian curriculum (WAEC/NECO/UBE)

Format content as clean markdown with headings (##, ###), bullet points, and numbered lists."""
    elif kind == "lessonPlan":
        specific = """
Generate a detailed lesson plan for a Nigerian secondary school class.
Include:
- Lesson title, class, subject, term and duration
- Behavioural objectives (what learners will be able to do)
- Previous knowledge / entry behaviour
- Instructional materials and aids
- Lesson structure: introduction, development (step by step with teacher and learner activities), and conclusion
- Presentation outline for each step, with time allocation
- Evaluation questions and assignment
- References to Nigerian curriculum (WAEC/NECO/UBE)

Format content as clean markdown with headings (##, ###), bullet points, and numbered lists."""
    else:  # examQuestions
        specific = """
Generate examination questions for a Nigerian secondary school class.
Include:
- Multiple choice questions (at least 10)
- Theory/essay questions (at least 5)
- Marking scheme/answers
- Questions aligned with WAEC/NECO/UBE standards
- Varying difficulty levels

Format content as clean markdown with clear sections for each question type."""

    return base + specific


@router.post("/generate", response_model=GenerateResponse)
async def generate_content(body: GenerateRequest) -> GenerateResponse:
    """Generate educational content using Gemini AI."""
    client = _get_client()
    system_prompt = _build_system_prompt(body.kind)

    user_prompt = f"""Subject: {body.subject}
Class: {body.class_name}
Term: {body.term}
Topic: {body.topic}
Content Type: {body.kind}

Generate the content now. Return ONLY the JSON object."""

    try:
        # 120s server-side cap (app waits 150s, nginx allows 180s) so a slow
        # generation fails cleanly instead of the socket just dying.
        response = await asyncio.wait_for(
            client.aio.models.generate_content(
                model=GEMINI_MODEL,
                contents=user_prompt,
                config=types.GenerateContentConfig(
                    system_instruction=system_prompt,
                    temperature=0.7,
                    max_output_tokens=4096,
                    response_mime_type="application/json",
                ),
            ),
            timeout=120,
        )

        # Parse the JSON response
        content_text = response.text.strip()
        data = json.loads(content_text)

        # Validate and return
        return GenerateResponse(**data)

    except asyncio.TimeoutError:
        raise HTTPException(
            status_code=504,
            detail="AI generation timed out. Please try again.",
        )
    except json.JSONDecodeError as e:
        raise HTTPException(
            status_code=502,
            detail=f"AI returned invalid JSON: {str(e)}",
        )
    except Exception as e:
        raise HTTPException(
            status_code=502,
            detail=f"AI generation failed: {str(e)}",
        )
