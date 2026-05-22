"""Bot Slido — détection auto poll/quiz, single/multi-select, modes handicap et demo.

Gère deux formats Slido :
- Quiz enchaîné (counter de questions, sortie automatique à la fin)
- Polls isolés activés par le présentateur (boucle infinie jusqu'à Ctrl+C)

Modes :
- handicap : délai total (compté depuis l'apparition de la question) avant de
  répondre — le temps de réflexion de Gemini est déduit, et un plancher
  anti-bug s'applique toujours (équilibre vs humains)
- demo : log détaillé de ce que le bot voit et choisit à chaque question
"""

import os
import re
import time
from urllib.parse import urlparse

from playwright.sync_api import Page, sync_playwright
from playwright.sync_api import TimeoutError as PlaywrightTimeoutError
from rich.console import Console

from slido_quiz_bot.answer_quiz_question import answer_quiz_question
from slido_quiz_bot.quizz_question import QuizQuestion

console = Console()

# Sélecteurs CSS — mis à jour pour Slido v85+ (novembre 2025)
SEL_NAME_INPUT = 'input[name="participantName"]'
SEL_NAME_SUBMIT = ".btn-primary"
SEL_POLL_TITLE = '[data-testid="poll-title"]'
SEL_POLL_SUBMIT = "#poll-submit-button, button.poll__btn-submit"
SEL_QUESTION_COUNTER = '[data-testid="question-counter"]'
SEL_RADIO_INPUTS = 'input[type="radio"]'
SEL_CHECKBOX_INPUTS = 'input[type="checkbox"]'
# Sélecteur fallback pour les labels MUI (au cas où aria-label manque)
SEL_OPTION_LABELS = '.poll-question-options .MuiFormControlLabel-label'

# Délai minimum avant de soumettre une réponse. Slido bugue (réponse ignorée
# ou doublonnée) si on clique submit instantanément après l'apparition du poll,
# donc ce plancher s'applique toujours, même sans --handicap.
MIN_SUBMIT_DELAY = 1.0


def validate_slido_url(quiz_url: str) -> None:
    """Valide l'URL Slido avant toute navigation.

    L'URL doit utiliser le schéma http/https et pointer vers un host se
    terminant par "sli.do".

    Args:
        quiz_url: URL à valider.

    Raises:
        ValueError: Si le schéma ou le host est invalide.
    """
    parsed = urlparse(quiz_url)
    if parsed.scheme not in ("http", "https"):
        raise ValueError(
            f"URL Slido invalide : schéma '{parsed.scheme}' non autorisé "
            "(http ou https attendu)."
        )
    host = (parsed.hostname or "").lower()
    if not (host == "sli.do" or host.endswith(".sli.do")):
        raise ValueError(
            f"URL Slido invalide : le host '{host}' ne se termine pas par 'sli.do'."
        )


def compute_submit_delay(
    handicap_seconds: float,
    elapsed: float,
    min_delay: float = MIN_SUBMIT_DELAY,
) -> float:
    """Calcule le délai à attendre avant de soumettre la réponse.

    Le flag --handicap définit un délai *total* compté depuis l'apparition de
    la question. On en déduit le temps déjà consommé (extraction du DOM +
    réflexion de Gemini) pour ne pas l'ajouter par-dessus. Un plancher anti-bug
    s'applique toujours : Slido ignore parfois une réponse soumise à 0s.

    Args:
        handicap_seconds: Délai total souhaité depuis l'apparition de la question.
        elapsed: Temps déjà écoulé depuis l'apparition de la question.
        min_delay: Plancher minimum incompressible.

    Returns:
        Le nombre de secondes à attendre (toujours >= min_delay).
    """
    return max(min_delay, handicap_seconds - elapsed)


def enter_participant_name(page: Page, participant_name: str) -> None:
    """Saisit le nom du participant si l'écran de nom est présent.

    Si le poll est déjà actif et qu'on est en mode anonyme, on skip silencieusement.
    """
    if not participant_name:
        raise ValueError("Le nom du participant ne peut pas être vide.")

    name_input = page.locator(SEL_NAME_INPUT)
    try:
        name_input.wait_for(state="visible", timeout=5_000)
    except PlaywrightTimeoutError:
        console.log("[bold yellow]Pas d'écran de saisie de nom détecté, on continue.[/bold yellow]")
        return

    name_input.fill(participant_name)
    page.locator(SEL_NAME_SUBMIT).first.click()
    console.log(f"[bold blue]Nom saisi :[/bold blue] [bold green]{participant_name}[/bold green]")


def detect_mode(page: Page) -> str:
    """Détecte si on est en mode 'quiz' (enchaîné avec counter) ou 'polls' (isolés).

    Returns:
        'quiz' si un question-counter est présent à l'écran, 'polls' sinon.
    """
    try:
        page.locator(SEL_QUESTION_COUNTER).wait_for(state="visible", timeout=3_000)
        return "quiz"
    except PlaywrightTimeoutError:
        return "polls"


def wait_for_active_poll(page: Page, timeout: int = 120_000) -> bool:
    """Attend qu'un poll devienne actif (présence du bouton submit ou du titre)."""
    try:
        page.locator(SEL_POLL_SUBMIT).first.wait_for(state="visible", timeout=timeout)
        return True
    except PlaywrightTimeoutError:
        return False


def extract_question(page: Page) -> QuizQuestion:
    """Extrait la question active : titre, choix, type (single/multi)."""
    title_loc = page.locator(SEL_POLL_TITLE).first
    title_loc.wait_for(state="visible", timeout=10_000)
    question_text = (title_loc.text_content() or "").strip()

    if not question_text:
        raise ValueError("Le texte de la question n'a pas pu être récupéré.")

    # Détection single vs multi : on regarde s'il y a des checkboxes
    checkbox_count = page.locator(SEL_CHECKBOX_INPUTS).count()
    is_multi = checkbox_count > 0

    input_selector = SEL_CHECKBOX_INPUTS if is_multi else SEL_RADIO_INPUTS
    inputs = page.locator(input_selector)
    count = inputs.count()

    answer_choices: list[str] = []
    for i in range(count):
        # On essaie d'abord aria-label (le plus fiable sur Slido actuel)
        label = inputs.nth(i).get_attribute("aria-label")
        if not label:
            # Fallback : on regarde le span text à côté de l'input
            try:
                label = inputs.nth(i).locator("xpath=ancestor::label[1]").text_content() or ""
                label = label.strip()
            except Exception:
                label = ""
        if label:
            answer_choices.append(label)

    # Fallback global si aucun aria-label trouvé
    if not answer_choices:
        answer_choices = [
            t.strip() for t in page.locator(SEL_OPTION_LABELS).all_text_contents() if t.strip()
        ]

    if not answer_choices:
        raise ValueError("Aucun choix de réponse trouvé.")

    return QuizQuestion(
        question=question_text,
        answer_choices=answer_choices,
        is_multi_select=is_multi,
    )


def select_and_submit(
    page: Page,
    question: QuizQuestion,
    indices: list[int],
    handicap_seconds: float,
    elapsed: float,
    demo: bool,
) -> None:
    """Sélectionne les réponses choisies et soumet.

    Le délai d'attente avant submit est calculé via compute_submit_delay : il
    correspond au reliquat du handicap après le temps déjà consommé (`elapsed`),
    borné par le plancher anti-bug MIN_SUBMIT_DELAY.
    """
    input_selector = SEL_CHECKBOX_INPUTS if question.is_multi_select else SEL_RADIO_INPUTS

    delay = compute_submit_delay(handicap_seconds, elapsed)
    if demo:
        console.log(
            f"[dim]Timer : {elapsed:.1f}s déjà écoulés (extraction + Gemini), "
            f"attente de {delay:.1f}s avant de répondre "
            f"(handicap visé {handicap_seconds:.1f}s, plancher {MIN_SUBMIT_DELAY:.1f}s).[/dim]"
        )
    console.log(f"[dim]Question apparue → réponse dans {elapsed + delay:.1f} s[/dim]")
    time.sleep(delay)

    for idx in indices:
        if idx >= len(question.answer_choices):
            continue
        # On cible l'input directement par index : answer_choices est construit
        # dans l'ordre des inputs, donc nth(idx) correspond toujours au bon input.
        # Plus fiable qu'un sélecteur f-string sur aria-label (casse si le texte
        # contient un guillemet).
        target = page.locator(input_selector).nth(idx)
        try:
            # Essai 1 : cliquer le label parent (l'input lui-même est souvent caché)
            target.locator("xpath=ancestor::label[1]").first.click(timeout=2_000)
        except Exception:
            # Essai 2 : force click sur l'input directement
            target.click(force=True)

    # Petite pause naturelle entre le tick et le submit
    time.sleep(0.3)
    page.locator(SEL_POLL_SUBMIT).first.click()


def is_last_question(page: Page) -> bool:
    """Vérifie si la question actuelle est la dernière (mode quiz seulement).

    Le counter Slido peut prendre plusieurs formes ("Question 3 of 10", "3/10").
    On extrait tous les entiers du texte : le premier est la question courante,
    le dernier le total.
    """
    try:
        counter_text = (page.locator(SEL_QUESTION_COUNTER).text_content() or "").strip()
    except AttributeError:
        return False

    numbers = [int(n) for n in re.findall(r"\d+", counter_text)]
    if len(numbers) < 2:
        return False

    current, total = numbers[0], numbers[-1]
    return current >= total


def handle_one_question(page: Page, handicap_seconds: float, demo: bool) -> None:
    """Pipeline complet pour une seule question.

    Le chrono `t0` démarre au tout début de la fonction : c'est l'instant où la
    question apparaît. Le délai handicap est ensuite compté depuis ce point, le
    temps d'extraction et de réflexion de Gemini étant absorbé dedans.
    """
    t0 = time.monotonic()

    question = extract_question(page)

    if demo:
        kind = "multi-select" if question.is_multi_select else "single-select"
        console.log(f"[bold yellow]Question ({kind}) :[/bold yellow] {question.question}")
        for i, choice in enumerate(question.answer_choices):
            console.log(f"  [{i}] {choice}")

    indices = answer_quiz_question(question)

    if demo:
        picked = ", ".join(question.answer_choices[i] for i in indices if i < len(question.answer_choices))
        console.log(f"[bold green]Choix Gemini :[/bold green] {picked} (indices {indices})")
    else:
        console.log(f"[bold green]Réponse :[/bold green] {[question.answer_choices[i] for i in indices]}")

    elapsed = time.monotonic() - t0
    select_and_submit(page, question, indices, handicap_seconds, elapsed, demo)


def respond_to_slido(
    quiz_url: str,
    participant_name: str,
    handicap_seconds: float = 0.0,
    demo: bool = False,
    headless: bool | None = None,
) -> None:
    """Point d'entrée principal.

    Args:
        quiz_url: URL du Slido (event).
        participant_name: Nom à utiliser à la saisie.
        handicap_seconds: Délai total avant de soumettre, compté depuis
            l'apparition de la question (le temps de Gemini est déduit). Un
            plancher de MIN_SUBMIT_DELAY s'applique toujours.
        demo: Si True, log détaillé pour explication / debug.
        headless: Override du mode headless (par défaut, headless si Docker détecté).

    Raises:
        ValueError: Si l'URL Slido est invalide.
    """
    validate_slido_url(quiz_url)

    if headless is None:
        headless = os.path.exists("/.dockerenv")

    with sync_playwright() as p:
        browser = p.chromium.launch(headless=headless)
        page = browser.new_page()
        page.goto(quiz_url)

        enter_participant_name(page, participant_name)

        mode = detect_mode(page)
        console.log(f"[bold blue]Mode détecté :[/bold blue] {mode}")

        if mode == "quiz":
            _run_quiz_mode(page, handicap_seconds, demo)
        else:
            _run_polls_mode(page, handicap_seconds, demo)

        browser.close()


def _run_quiz_mode(page: Page, handicap_seconds: float, demo: bool) -> None:
    """Boucle pour le mode quiz enchaîné : on sort quand toutes les questions ont été répondues."""
    with console.status("[bold blue]Attente d'une question..."):
        while True:
            if not wait_for_active_poll(page, timeout=120_000):
                console.log("[bold red]Timeout en attendant une question. Sortie.[/bold red]")
                return
            handle_one_question(page, handicap_seconds, demo)
            page.wait_for_timeout(1000)
            if is_last_question(page):
                console.log("[bold blue]Quiz terminé.[/bold blue]")
                return


def _run_polls_mode(page: Page, handicap_seconds: float, demo: bool) -> None:
    """Boucle pour le mode polls isolés : tourne jusqu'à Ctrl+C."""
    console.log("[bold blue]Mode polls : en attente, Ctrl+C pour arrêter.[/bold blue]")
    answered_count = 0
    last_question_text = ""

    try:
        while True:
            try:
                # Attente bloquante d'un poll actif
                if not wait_for_active_poll(page, timeout=600_000):
                    console.log("[dim]Pas de poll actif depuis 10 min, on continue à écouter...[/dim]")
                    continue

                # On vérifie qu'on n'a pas déjà répondu à ce poll (Slido garde parfois le DOM)
                title_loc = page.locator(SEL_POLL_TITLE).first
                current_text = (title_loc.text_content() or "").strip() if title_loc.count() > 0 else ""

                if current_text and current_text == last_question_text:
                    page.wait_for_timeout(2_000)
                    continue

                handle_one_question(page, handicap_seconds, demo)
                last_question_text = current_text
                answered_count += 1
                console.log(f"[dim]Poll #{answered_count} répondu. En attente du suivant...[/dim]")

                # Petite pause pour laisser Slido afficher le résultat et désactiver le poll
                page.wait_for_timeout(3_000)
            except KeyboardInterrupt:
                raise
            except Exception as e:
                console.log(f"[bold red]Erreur sur ce poll, on continue :[/bold red] {e}")
                page.wait_for_timeout(5_000)
    except KeyboardInterrupt:
        console.log(f"[bold blue]Arrêt manuel. {answered_count} poll(s) répondu(s).[/bold blue]")
