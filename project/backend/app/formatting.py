import ast


def chapter_title(value: object) -> str:
    """Normalize plain titles and older dict-shaped titles saved as strings."""
    parsed = value
    if isinstance(value, str):
        raw = value.strip()
        if raw.startswith("{") and raw.endswith("}"):
            try:
                parsed = ast.literal_eval(raw)
            except (SyntaxError, ValueError):
                parsed = value

    if isinstance(parsed, dict):
        for key in ("title", "titre", "name", "nom"):
            candidate = parsed.get(key)
            if isinstance(candidate, str) and candidate.strip():
                return candidate.strip()[:200]
        parsed = next((item for item in parsed.values() if isinstance(item, str)), value)

    if not isinstance(parsed, str):
        parsed = str(parsed)
    return parsed.strip()[:200] or "Chapitre"
