"""QuizQuestion data class — supporte single et multi-select."""

from dataclasses import dataclass


@dataclass(frozen=True)
class QuizQuestion:
    """Représente une question Slido (poll ou quiz).

    Attributes:
        question: Texte de la question.
        answer_choices: Liste des choix possibles.
        is_multi_select: True si plusieurs réponses peuvent être cochées (checkbox).
    """

    question: str
    answer_choices: list[str]
    is_multi_select: bool = False
