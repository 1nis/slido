"""Tests unitaires des fonctions pures du bot Slido.

Aucun navigateur réel, aucun appel réseau : `google.generativeai` est mocké
et les objets Playwright sont remplacés par des doubles minimalistes.
"""

from unittest.mock import MagicMock

import pytest

from slido_quiz_bot.answer_quiz_question import (
    _build_schema,
    answer_quiz_question,
    format_prompt,
)
from slido_quiz_bot.quizz_question import QuizQuestion
from slido_quiz_bot.slido_bot import (
    MIN_SUBMIT_DELAY,
    compute_submit_delay,
    is_last_question,
    validate_slido_url,
)


# --------------------------------------------------------------------------
# QuizQuestion
# --------------------------------------------------------------------------
def test_quiz_question_basic_construction():
    """Construction de base après suppression du champ mort correct_answer_indices."""
    q = QuizQuestion(question="2+2 ?", answer_choices=["3", "4"])
    assert q.question == "2+2 ?"
    assert q.answer_choices == ["3", "4"]
    assert q.is_multi_select is False
    # Le champ mort ne doit plus exister.
    assert not hasattr(q, "correct_answer_indices")


def test_quiz_question_multi_select_flag():
    """Le flag is_multi_select est bien pris en compte."""
    q = QuizQuestion(question="Q", answer_choices=["a", "b"], is_multi_select=True)
    assert q.is_multi_select is True


# --------------------------------------------------------------------------
# format_prompt
# --------------------------------------------------------------------------
def test_format_prompt_single_select():
    """Le prompt single-select contient la question, les choix indexés et l'instruction single."""
    q = QuizQuestion(question="Capitale de la France ?", answer_choices=["Lyon", "Paris", "Nice"])
    prompt = format_prompt(q)
    assert "Capitale de la France ?" in prompt
    assert "0. Lyon" in prompt
    assert "1. Paris" in prompt
    assert "2. Nice" in prompt
    assert "single best answer" in prompt
    assert "exactly one index" in prompt


def test_format_prompt_multi_select():
    """Le prompt multi-select contient l'instruction ALL correct answers."""
    q = QuizQuestion(question="Langages compilés ?", answer_choices=["Rust", "Python", "C"], is_multi_select=True)
    prompt = format_prompt(q)
    assert "Langages compilés ?" in prompt
    assert "ALL correct answers" in prompt
    assert "0. Rust" in prompt
    assert "2. C" in prompt


# --------------------------------------------------------------------------
# _build_schema
# --------------------------------------------------------------------------
def test_build_schema_single_select_bounds():
    """En single-select : maximum = num_choices-1, maxItems = 1."""
    schema = _build_schema(num_choices=4, is_multi_select=False)
    assert schema["type"] == "array"
    assert schema["items"]["minimum"] == 0
    assert schema["items"]["maximum"] == 3
    assert schema["minItems"] == 1
    assert schema["maxItems"] == 1


def test_build_schema_multi_select_bounds():
    """En multi-select : maxItems = num_choices."""
    schema = _build_schema(num_choices=5, is_multi_select=True)
    assert schema["items"]["maximum"] == 4
    assert schema["maxItems"] == 5


def test_build_schema_zero_choices_does_not_go_negative():
    """Maximum reste >= 0 même avec 0 choix (garde-fou max(0, ...))."""
    schema = _build_schema(num_choices=0, is_multi_select=False)
    assert schema["items"]["maximum"] == 0


# --------------------------------------------------------------------------
# answer_quiz_question (google.generativeai mocké)
# --------------------------------------------------------------------------
def _install_genai_mock(monkeypatch, raw_response: str):
    """Installe un mock complet de google.generativeai renvoyant `raw_response`.

    Patche aussi le flag de configuration pour éviter l'exigence de GOOGLE_API_KEY.
    """
    import slido_quiz_bot.answer_quiz_question as mod

    fake_response = MagicMock()
    fake_response.text = raw_response

    fake_model = MagicMock()
    fake_model.generate_content.return_value = fake_response

    fake_genai = MagicMock()
    fake_genai.GenerativeModel.return_value = fake_model
    fake_genai.types.GenerationConfig = MagicMock()
    fake_genai.configure = MagicMock()

    monkeypatch.setattr(mod, "genai", fake_genai)
    # On contourne la vérification de clé API : le SDK est déjà "configuré".
    monkeypatch.setattr(mod, "_genai_configured", True)
    return fake_genai


def test_answer_quiz_question_single_select_reduces_to_one(monkeypatch):
    """En single-select, plusieurs indices renvoyés sont réduits au premier."""
    _install_genai_mock(monkeypatch, "[2, 0]")
    q = QuizQuestion(question="Q", answer_choices=["a", "b", "c"])
    result = answer_quiz_question(q)
    assert result == [0]  # trié puis tronqué à 1 élément


def test_answer_quiz_question_dedup_and_out_of_bounds_filter(monkeypatch):
    """Les doublons et indices hors bornes sont filtrés (multi-select)."""
    _install_genai_mock(monkeypatch, "[0, 0, 1, 99, -1]")
    q = QuizQuestion(question="Q", answer_choices=["a", "b", "c"], is_multi_select=True)
    result = answer_quiz_question(q)
    assert result == [0, 1]  # dédupliqué, 99 et -1 écartés, trié


def test_answer_quiz_question_raises_when_no_valid_index(monkeypatch):
    """Si aucun index valide n'est renvoyé par tous les modèles, RuntimeError final."""
    _install_genai_mock(monkeypatch, "[99, 100]")
    q = QuizQuestion(question="Q", answer_choices=["a", "b"])
    with pytest.raises(RuntimeError, match="Tous les modèles Gemini ont échoué"):
        answer_quiz_question(q)


def test_answer_quiz_question_missing_api_key_raises(monkeypatch):
    """Sans GOOGLE_API_KEY et SDK non configuré, _ensure_genai_configured lève une RuntimeError claire."""
    import slido_quiz_bot.answer_quiz_question as mod

    monkeypatch.setattr(mod, "_genai_configured", False)
    monkeypatch.delenv("GOOGLE_API_KEY", raising=False)
    q = QuizQuestion(question="Q", answer_choices=["a", "b"])
    with pytest.raises(RuntimeError, match="GOOGLE_API_KEY manquante"):
        answer_quiz_question(q)


# --------------------------------------------------------------------------
# compute_submit_delay (timer de réponse depuis l'apparition de la question)
# --------------------------------------------------------------------------
@pytest.mark.parametrize(
    ("handicap_seconds", "elapsed", "expected"),
    [
        (0.0, 0.0, 1.0),    # plancher : sans handicap, jamais de réponse instantanée
        (8.0, 2.0, 6.0),    # cas normal : reliquat du handicap après le temps de Gemini
        (8.0, 7.5, 1.0),    # Gemini lent : le reliquat (0.5s) passe sous le plancher
        (8.0, 20.0, 1.0),   # handicap dépassé : reliquat négatif -> plancher
    ],
)
def test_compute_submit_delay(handicap_seconds, elapsed, expected):
    """Le délai vaut max(plancher, handicap - elapsed) et reste >= MIN_SUBMIT_DELAY."""
    delay = compute_submit_delay(handicap_seconds, elapsed)
    assert delay == pytest.approx(expected)
    assert delay >= MIN_SUBMIT_DELAY


def test_compute_submit_delay_custom_min_delay():
    """Le plancher est paramétrable via min_delay."""
    # Reliquat (8 - 7) = 1.0, sous le plancher custom de 3.0 -> plancher.
    assert compute_submit_delay(8.0, 7.0, min_delay=3.0) == pytest.approx(3.0)
    # Reliquat (8 - 2) = 6.0, au-dessus du plancher custom -> reliquat.
    assert compute_submit_delay(8.0, 2.0, min_delay=3.0) == pytest.approx(6.0)


# --------------------------------------------------------------------------
# is_last_question (counter parsé via regex)
# --------------------------------------------------------------------------
class _FakeLocator:
    """Double minimal d'un Playwright Locator : ne fournit que text_content()."""

    def __init__(self, text):
        self._text = text

    def text_content(self):
        return self._text


class _FakePage:
    """Double minimal d'une Playwright Page pour is_last_question."""

    def __init__(self, counter_text):
        self._counter_text = counter_text

    def locator(self, _selector):
        return _FakeLocator(self._counter_text)


@pytest.mark.parametrize(
    ("counter_text", "expected"),
    [
        ("Question 3 of 10", False),   # current < total
        ("Question 10 of 10", True),   # current == total
        ("3/10", False),
        ("10/10", True),
        ("11/10", True),               # current > total -> dernière atteinte
        ("", False),                   # texte vide -> < 2 entiers
        ("Question finale", False),    # aucun entier
        ("Question 5", False),         # un seul entier
    ],
)
def test_is_last_question_counter_parsing(counter_text, expected):
    """is_last_question parse les formats 'X of Y' et 'X/Y' et gère les cas dégénérés."""
    page = _FakePage(counter_text)
    assert is_last_question(page) is expected


def test_is_last_question_none_text():
    """Un counter sans texte (None) ne fait pas planter et retourne False."""
    page = _FakePage(None)
    assert is_last_question(page) is False


# --------------------------------------------------------------------------
# validate_slido_url
# --------------------------------------------------------------------------
@pytest.mark.parametrize(
    "url",
    [
        "https://app.sli.do/event/abc123",
        "http://sli.do/event/x",
        "https://sli.do",
        "https://www.sli.do/event/y",
    ],
)
def test_validate_slido_url_accepts_valid(url):
    """Les URLs http/https vers un host *.sli.do passent sans exception."""
    validate_slido_url(url)  # ne doit rien lever


@pytest.mark.parametrize(
    "url",
    [
        "file:///etc/passwd",                 # mauvais schéma
        "ftp://app.sli.do/event/x",           # mauvais schéma
        "https://evil.com/event/x",           # host non sli.do
        "https://sli.do.evil.com/x",          # host se terminant par evil.com
        "https://notslido/event",             # host sans sli.do
        "javascript:alert(1)",                # pas de schéma http(s)
    ],
)
def test_validate_slido_url_rejects_invalid(url):
    """Les schémas non http(s) et les hosts non-sli.do lèvent une ValueError claire."""
    with pytest.raises(ValueError, match="URL Slido invalide"):
        validate_slido_url(url)
