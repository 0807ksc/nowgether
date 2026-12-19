"""Offline MLX training and independent reload for greedy held-out evaluation."""
import argparse
import json
import math
import os
import random
from pathlib import Path

os.environ["HF_HUB_OFFLINE"] = "1"
import mlx.core as mx
import mlx.nn as nn
import mlx.optimizers as optim
from mlx.utils import tree_flatten
from mlx_lm import load, generate
from mlx_lm.tuner.utils import linear_to_lora_layers
from corpus import prompt, checked

SEED, BATCH, EPOCHS, LR = 1618, 4, 4, 0.0002
CONFIG = dict(fine_tune_type="lora", num_layers=8,
              lora_parameters=dict(rank=8, scale=12.0, dropout=0.0,
                                   keys=["self_attn.q_proj", "self_attn.v_proj"]))


def dump(path, data):
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False, allow_nan=False) + "\n")


def rows(group):
    return [json.loads(x) for x in Path(f"data/{group}.jsonl").read_text().splitlines()]


def inputs(tok, row):
    msgs = prompt(row["action"], row["style"], row["scene"])
    return tok.apply_chat_template(msgs, add_generation_prompt=True, enable_thinking=False,
                                   tokenize=True, return_dict=False)


def examples(tok, group):
    result = []
    for row in rows(group):
        x = inputs(tok, row)
        y = tok.encode(row["answer"], add_special_tokens=False) + [tok.eos_token_id]
        result.append((x + y, len(x)))
    return result


def batches(data):
    for start in range(0, len(data), BATCH):
        batch = data[start:start + BATCH]
        width = max(len(x) for x, _ in batch)
        tokens = mx.array([x + [0] * (width - len(x)) for x, _ in batch])
        mask = mx.array([[offset <= i < len(x) for i in range(1, width)]
                         for x, offset in batch])
        yield tokens, mask


def loss(model, tokens, mask):
    logits = model(tokens[:, :-1])
    ce = nn.losses.cross_entropy(logits, tokens[:, 1:])
    return (ce.astype(mx.float32) * mask).sum() / mask.sum()


def average(model, data):
    total, count = 0.0, 0
    for tokens, mask in batches(data):
        n = mask.sum().item()
        total += loss(model, tokens, mask).item() * n
        count += n
    return total / count


def train(model, tok, target):
    target.mkdir(parents=True, exist_ok=False)
    train_data, valid_data = examples(tok, "train"), examples(tok, "valid")
    model.freeze()
    linear_to_lora_layers(model, CONFIG["num_layers"], CONFIG["lora_parameters"])
    params = dict(tree_flatten(model.trainable_parameters()))
    assert len(params) == 32 and all(k.endswith(("lora_a", "lora_b")) for k in params)
    rng = random.Random(SEED)
    optimizer = optim.Adam(LR)
    step = nn.value_and_grad(model, loss)
    dump(target / "adapter_config.json", CONFIG)
    history = dict(parameters=sum(p.size for p in params.values()), seed=SEED,
                   learning_rate=LR, batch=BATCH, epochs=EPOCHS, losses=[],
                   validation=[average(model, valid_data)])
    print(history, flush=True)
    for epoch in range(EPOCHS):
        model.train()
        rng.shuffle(train_data)
        for x, mask in batches(train_data):
            value, grads = step(model, x, mask)
            optimizer.update(model, grads)
            mx.eval(model.trainable_parameters(), optimizer.state, value)
            assert math.isfinite(value.item())
            history["losses"].append(value.item())
            if len(history["losses"]) % 5 == 0:
                print(len(history["losses"]), value.item(), flush=True)
        model.eval()
        history["validation"].append(average(model, valid_data))
        print("validation", history["validation"][-1], flush=True)
        history["peak_gb"] = mx.get_peak_memory() / 1e9
        dump(target / "history.json", history)
        mx.save_safetensors(str(target / "adapters.safetensors"),
                            dict(tree_flatten(model.trainable_parameters())))


def evaluate(model, tok, path):
    test = rows("test")
    model.eval()
    stats = dict(mean_token_nll=average(model, examples(tok, "test")),
                 total=len(test), exact=0, accepted_phrases=0, skips=0, numeric_outputs=0)
    predictions = []
    for row in test:
        candidate = generate(model, tok, prompt=inputs(tok, row), max_tokens=48, verbose=False)
        accepted = checked(row["action"], row["style"], candidate)
        exact = row["answer"] == candidate
        stats["exact"] += int(exact)
        stats["accepted_phrases"] += int(accepted is not None)
        stats["skips"] += int(row["action"] == "abstain" and exact)
        stats["numeric_outputs"] += int(any(c.isnumeric() for c in candidate))
        predictions.append(dict(**row, raw=candidate, exact=exact, approved=accepted))
        print(row["action"], exact, repr(candidate), flush=True)
    dump(path, dict(metrics=stats, predictions=predictions))
    print(stats, flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=("train", "before", "after"))
    parser.add_argument("--base", default="../qwen4")
    parser.add_argument("--out", type=Path, default=Path("run"))
    args = parser.parse_args()
    args.out.mkdir(exist_ok=True, parents=True)
    adapter = args.out / "adapter"
    mx.random.seed(SEED)
    model, tok = load(args.base, adapter_path=str(adapter) if args.mode == "after" else None)
    if args.mode == "train":
        train(model, tok, adapter)
    else:
        evaluate(model, tok, args.out / f"{args.mode}.json")
