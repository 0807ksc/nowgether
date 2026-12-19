"""Offline reference adapter for trusted Astra Decision JSONL. No MLX dependency."""
import argparse
import json
import math
import sys

from corpus import BANK, checked

CONTROLS = {
    "protect_highlights": ("clipped_detail", "ev"),
    "lift_subject": ("dark_subject", "ev"),
    "freeze_motion": ("subject_blur", "seconds"),
    "show_motion": ("short_trail", "seconds"),
    "steady_camera": ("shake_risk", None),
    "open_aperture": ("distracting_background", "fNumber"),
    "blur_background": ("reliable_mask", "effectFNumber"),
    "level_horizon": ("tilted_horizon", None),
    "frame_thirds": ("off_intersection", "point"),
}


def finite(value):
    return type(value) in (int, float) and -1e308 < value < 1e308


def label_for(control, value):
    if not finite(value):
        return None
    if control == "ev":
        if abs(value) < 1e-8:
            return "0.0"
        return format(value, "+.3g" if abs(value) < 0.05 else "+.1f")
    if value <= 0:
        return None
    if control == "seconds":
        reciprocal = 1 / value
        if (reciprocal >= 2 and math.isfinite(reciprocal)
                and abs(round(reciprocal) - reciprocal) < 1e-7):
            return f"1/{reciprocal:.5g}"
    return f"{value:.5g}"


_NO_MODEL = object()


def render(decision, style="간단", candidate=_NO_MODEL):
    """Validate engine payload and optional model phrase. Silence on mismatch."""
    if not isinstance(decision, dict) or style not in ("간단", "이유 포함"):
        return None
    action, confidence = decision.get("action"), decision.get("confidence")
    if (not isinstance(action, str) or action not in CONTROLS
            or not finite(confidence) or not 0.8 <= confidence <= 1):
        return None
    reason, control = CONTROLS[action]
    if decision.get("reason") != reason:
        return None
    short, full, *_ = BANK[action]
    template = full if style == "이유 포함" else short
    if candidate is not _NO_MODEL and checked(action, style, candidate) is None:
        return None
    target = decision.get("target")
    slots = {}
    if control is None:
        if target is not None:
            return None
    elif not isinstance(target, dict) or target.get("control") != control:
        return None
    elif control == "point":
        x, y = target.get("x"), target.get("y")
        if not all(finite(t) and t in (1/3, 2/3) for t in (x, y)):
            return None
        slots["direction"] = ("왼쪽" if x < .5 else "오른쪽") + (" 위" if y < .5 else " 아래")
    else:
        label = label_for(control, target.get("value"))
        if label is None:
            return None
        slots["value"] = label
    if full.format(**slots) != decision.get("message"):
        return None
    return template.format(**slots)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--style", choices=["간단", "이유 포함"], default="간단")
    args = parser.parse_args()
    for line in sys.stdin:
        try:
            payload = json.loads(line)
            message = render(payload, args.style)
        except (ValueError, RecursionError):
            message = None
        print(json.dumps({"message": message}, ensure_ascii=False))
