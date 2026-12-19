"""Recompute exact/template counts from saved predictions, without a GPU."""
import json
from pathlib import Path

from corpus import checked


def audit(directory=Path("run")):
    test = [json.loads(line) for line in Path("data/test.jsonl").read_text().splitlines()]
    lookup = json.loads(Path("templates.json").read_text())
    exact = sum(row["answer"] == (
        "SKIP" if row["action"] == "abstain" else
        lookup[row["action"]]["short" if row["style"] == "간단" else "full"]
    ) for row in test)
    print(f"lookup: {exact}/{len(test)}")
    for name in ("before", "after"):
        results = json.loads((directory / f"{name}.json").read_text())
        counts = dict(exact=0, accepted_phrases=0, skips=0, numeric_outputs=0, total=len(test))
        rejected = []
        for row, pred in zip(test, results["predictions"], strict=True):
            assert all(pred[key] == value for key, value in row.items())
            raw = pred["raw"]
            equal = raw == row["answer"]
            approved = checked(row["action"], row["style"], raw)
            assert pred["approved"] == approved and equal == pred["exact"]
            counts["exact"] += equal
            counts["accepted_phrases"] += approved is not None
            counts["skips"] += equal and row["action"] == "abstain"
            counts["numeric_outputs"] += any(c.isnumeric() for c in raw)
            if not equal:
                rejected.append(row["action"])
        assert all(results["metrics"][key] == count for key, count in counts.items())
        print(name, counts, "rejected", rejected)


if __name__ == "__main__":
    audit()
