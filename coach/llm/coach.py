"""Run an offline text-only experiment. No camera commands or rendering."""
import argparse
import json
from pathlib import Path

from corpus import BANK, checked


def suggest(action, style, scene, base, adapter):
    if (not isinstance(action, str) or action not in BANK or action == "abstain"
            or style not in ("간단", "이유 포함") or not isinstance(scene, str)
            or not scene.strip() or len(scene) > 100 or any(c in scene for c in "<>\r\n")):
        return None
    from run import load, generate, inputs

    model, tok = load(str(base), adapter_path=str(adapter))
    tokens = inputs(tok, dict(action=action, style=style, scene=scene))
    raw = generate(model, tok, prompt=tokens, max_tokens=48, verbose=False)
    return checked(action, style, raw)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("action")
    parser.add_argument("scene")
    parser.add_argument("--style", default="이유 포함")
    parser.add_argument("--base", type=Path, default=Path("../qwen4"))
    parser.add_argument("--adapter", type=Path, default=Path("run/adapter"))
    print(json.dumps({"template": suggest(**vars(parser.parse_args()))}, ensure_ascii=False))
