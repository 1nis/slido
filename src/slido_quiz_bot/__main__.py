"""Entry point CLI du bot Slido patché.

Usage:
    slido-quiz-bot -u <url> -n <nom>
    slido-quiz-bot -u <url> -n <nom> --handicap 8         # répond ~8s après l'apparition
    slido-quiz-bot -u <url> -n <nom> --demo               # log détaillé
    slido-quiz-bot -u <url> -n <nom> --no-headless        # voir le navigateur (debug)
"""

import argparse

from dotenv import load_dotenv

from slido_quiz_bot.slido_bot import respond_to_slido


def main():
    """Parse les arguments CLI et lance le bot Slido."""
    # Charge un éventuel fichier .env à la racine pour que GOOGLE_API_KEY
    # soit lisible sans devoir l'exporter à chaque run.
    load_dotenv()

    parser = argparse.ArgumentParser(description="Bot Slido (poll + quiz) avec Gemini.")
    parser.add_argument("-u", "--url", dest="slido_url", required=True, help="URL Slido.")
    parser.add_argument("-n", "--name", dest="participant_name", default="Alan Turing", help="Nom du participant.")
    parser.add_argument(
        "--handicap",
        type=float,
        default=0.0,
        help=(
            "Délai total en secondes avant de répondre, compté depuis l'apparition "
            "de la question (le temps de réflexion de Gemini est déduit, pas ajouté). "
            "Un plancher anti-bug de 1s s'applique toujours, même sans ce flag. "
            "Défaut : 0 (le bot répond donc au plancher de 1s)."
        ),
    )
    parser.add_argument("--demo", action="store_true", help="Mode démo : log détaillé de chaque question.")
    parser.add_argument(
        "--no-headless",
        action="store_true",
        help="Force l'affichage du navigateur (utile pour debug et démo en live).",
    )

    args = parser.parse_args()

    headless_override = False if args.no_headless else None

    respond_to_slido(
        quiz_url=args.slido_url,
        participant_name=args.participant_name,
        handicap_seconds=args.handicap,
        demo=args.demo,
        headless=headless_override,
    )


if __name__ == "__main__":
    main()
