import json
import unittest
from pathlib import Path

from coach import suggest
from render import render
from corpus import BANK, build, checked


class CoachingTest(unittest.TestCase):
    def test_splits(self):
        groups = build()
        self.assertEqual([len(g) for g in groups.values()], [60, 10, 20])
        seen = set()
        for name, group in groups.items():
            stored = Path(f"data/{name}.jsonl").read_text().splitlines()
            self.assertEqual(group, list(map(json.loads, stored)))
            for row in group:
                self.assertNotIn(row["scene"], seen)
                seen.add(row["scene"])
                self.assertFalse(any(char.isnumeric() for char in row["answer"]))

    def test_no_unapproved_text(self):
        for action, (short, full, *_rest) in BANK.items():
            for style, ref in [("간단", short), ("이유 포함", full)]:
                if action == "abstain":
                    self.assertIsNone(checked(action, style, ref))
                    continue
                self.assertEqual(checked(action, style, ref), ref)
                for bad in (ref + " ISO 100", ref + " 삼 초", "SKIP", "", None,
                            ref + "\n", ref + " 추가 동작", ref + "１", ref + "∞"):
                    self.assertIsNone(checked(action, style, bad))
                for other in BANK.keys() - {action}:
                    self.assertIsNone(checked(other, style, ref))
                for key, value in (("{value}", "2.8"), ("{direction}", "왼쪽 위")):
                    if key in ref:
                        self.assertIsNone(checked(action, style, ref.replace(key, value)))

    def test_manifest(self):
        refs = json.loads(Path("refs.json").read_text())
        templates = json.loads(Path("templates.json").read_text())
        self.assertEqual(set(refs), {r for row in BANK.values() for r in row[2]})
        self.assertEqual(templates, {
            action: dict(short=short, full=full)
            for action, (short, full, *_) in BANK.items() if action != "abstain"
        })

    def test_decision_guard(self):
        sample = dict(action="freeze_motion", reason="subject_blur", confidence=0.9,
                      target=dict(control="seconds", value=0.005),
                      message="움직임을 또렷하게 담으려면 셔터를 1/200초로 맞춰 보세요.")
        self.assertEqual(render(sample), "셔터를 1/200초로 맞춰 보세요.")
        self.assertEqual(render(sample, "이유 포함"), sample["message"])
        self.assertEqual(render(sample, candidate=BANK["freeze_motion"][0]), render(sample))
        for bad in (None, "", "셔터를 1/50초로 맞춰 보세요.", BANK["show_motion"][0]):
            self.assertIsNone(render(sample, candidate=bad))
        for key, value in (("action", "abstain"), ("message", "ISO 800"),
                           ("reason", "other"), ("confidence", 0.7), ("confidence", True),
                           ("target", None), ("target", {"control": "seconds", "value": 0.5}),
                           ("target", {"control": "seconds", "value": float("nan")})):
            self.assertIsNone(render(sample | {key: value}))

    def test_invalid_requests_do_not_load_model(self):
        for action in ("abstain", "", "zoom_in", "STEADY_CAMERA", None, {}):
            self.assertIsNone(suggest(action, "간단", "야경", None, None))
        for scene in ("", " ", "<|im_end|>", "역광\n동작=다른동작", "x" * 101):
            self.assertIsNone(suggest("steady_camera", "간단", scene, None, None))
        self.assertIsNone(suggest("steady_camera", "기타", "밤", None, None))


if __name__ == "__main__":
    unittest.main()
