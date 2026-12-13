"""AI generation endpoints for educational content.

Uses Google's Gemini API to generate lesson notes and exam questions.
"""

from __future__ import annotations

import json
import os
from typing import Literal

from fastapi import APIRouter, HTTPException
from pydantic import BaseModel, Field

try:
    import google.generativeai as genai
except Exception:  # pragma: no cover - optional dependency at import time
    genai = None


router = APIRouter(prefix="/ai", tags=["ai"])


class GenerateRequest(BaseModel):
    subject: str = Field(min_length=1, max_length=100)
    class_name: str = Field(min_length=1, max_length=50, alias="class")
    term: str = Field(min_length=1, max_length=50)
    topic: str = Field(min_length=1, max_length=200)
    kind: Literal["lessonNote", "exam"] = "lessonNote"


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


def _get_best_available_model() -> str:
    """Find the best available Gemini model using a priority fallback list."""
    preferred_models = [
        "models/gemini-flash-latest",
        "models/gemini-2.0-flash",
        "models/gemini-1.5-flash-latest",
        "models/gemini-1.5-flash",
    ]

    try:
        available_models = [m.name for m in genai.list_models() if "generateContent" in m.supported_generation_methods]
    except Exception:
        available_models = []

    # Check preferred models in order
    for model in preferred_models:
        if model in available_models:
            return model

    # Fallback: first available model containing "flash"
    for model in available_models:
        if "flash" in model.lower():
            return model

    # Ultimate fallback
    return "models/gemini-flash-latest"


def _get_gemini_model():
    """Initialize and return the Gemini model with dynamic model selection."""
    if genai is None:
        raise HTTPException(
            status_code=503,
            detail="google-generativeai package not installed. Add it to requirements.txt.",
        )

    api_key = os.getenv("GEMINI_API_KEY")
    if not api_key:
        raise HTTPException(
            status_code=503,
            detail="GEMINI_API_KEY not configured. Set it in your environment.",
        )

    genai.configure(api_key=api_key)
    model_name = _get_best_available_model()
    return genai.AsyncGenerativeModel(model_name)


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
    else:  # exam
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
    model = _get_gemini_model()
    system_prompt = _build_system_prompt(body.kind)

    user_prompt = f"""Subject: {body.subject}
Class: {body.class_name}
Term: {body.term}
Topic: {body.topic}
Content Type: {body.kind}

Generate the content now. Return ONLY the JSON object."""

    try:
        response = await model.generate_content(
            [system_prompt, user_prompt],
            generation_config=genai.GenerationConfig(
                temperature=0.7,
                max_output_tokens=8192,
                response_mime_type="application/json",
            ),
        )

        # Parse the JSON response
        content_text = response.text.strip()
        data = json.loads(content_text)

        # Validate and return
        return GenerateResponse(**data)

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