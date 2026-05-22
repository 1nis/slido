"""Réponse via Gemini avec schema JSON dynamique (pas d'enum borné à 10).

Supporte single et multi-select grâce à un schema array d'integers.
"""

import json
import os

import google.generativeai as genai
from rich.console import Console

from slido_quiz_bot.quizz_question import QuizQuestion

console = Console()

# Modèles à tenter dans l'ordre. gemini-2.0-flash en priorité (rapide + récent).
MODELS = ["gemini-2.0-flash", "gemini-1.5-flash", "gemini-1.5-pro-latest"]

# Garde-fou : on ne configure le SDK qu'une seule fois.
_genai_configured = False


def _ensure_genai_configured() -> None:
    """Configure le SDK google-generativeai avec la clé API depuis l'environnement.

    Raises:
        RuntimeError: Si la variable GOOGLE_API_KEY est absente.
    """
    global _genai_configured
    if _genai_configured:
        return

    api_key = os.getenv("GOOGLE_API_KEY")
    if not api_key:
        raise RuntimeError(
            "Variable GOOGLE_API_KEY manquante : exporte ta clé Gemini "
            "(ex. export GOOGLE_API_KEY=... ou via un fichier .env)."
        )

    genai.configure(api_key=api_key)
    _genai_configured = True


def format_prompt(quiz_question: QuizQuestion) -> str:
    """Formate le prompt avec instruction single vs multi."""
    choices_str = "\n".join(f"{i}. {choice}" for i, choice in enumerate(quiz_question.answer_choices))

    if quiz_question.is_multi_select:
        instruction = (
            "Choose ALL correct answers. Multiple answers may be correct. "
            "Return a JSON array of the indices of the correct answers, e.g. [0, 2]."
        )
    else:
        instruction = (
            "Choose the single best answer. "
            "Return a JSON array with exactly one index, e.g. [0]."
        )

    return (
        f"Question: {quiz_question.question}\n"
        f"Choices:\n{choices_str}\n\n"
        f"{instruction}"
    )


def _build_schema(num_choices: int, is_multi_select: bool) -> dict:
    """Construit un schema JSON array d'integers, borné dynamiquement par le nombre de choix réel."""
    return {
        "type": "array",
        "items": {
            "type": "integer",
            "minimum": 0,
            "maximum": max(0, num_choices - 1),
        },
        "minItems": 1,
        "maxItems": num_choices if is_multi_select else 1,
    }


def answer_quiz_question(quiz_question: QuizQuestion) -> list[int]:
    """Renvoie la liste des indices choisis par Gemini.

    Pour une question single-select, la liste contient 1 élément.
    Pour multi-select, elle peut en contenir plusieurs.
    """
    _ensure_genai_configured()

    prompt = format_prompt(quiz_question)
    num_choices = len(quiz_question.answer_choices)
    schema = _build_schema(num_choices, quiz_question.is_multi_select)

    for model_name in MODELS:
        try:
            model = genai.GenerativeModel(model_name)
            answer = model.generate_content(
                prompt,
                generation_config=genai.types.GenerationConfig(
                    response_mime_type="application/json",
                    response_schema=schema,
                    temperature=0.2,
                ),
            )
            raw = answer.text.strip()
            indices = json.loads(raw)

            # Validation : on déduplique et on filtre les indices hors bornes
            valid = sorted({i for i in indices if isinstance(i, int) and 0 <= i < num_choices})
            if not valid:
                raise ValueError(f"Aucun index valide dans la réponse : {raw}")

            # En mode single-select, on garde uniquement le premier index
            if not quiz_question.is_multi_select:
                valid = valid[:1]

            return valid
        except Exception as e:
            console.log(f"[bold red]Erreur avec {model_name}:[/bold red] {e}. Essai du modèle suivant...")

    raise RuntimeError("Tous les modèles Gemini ont échoué.")
