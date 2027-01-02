"""Offline replication of a pseudorandom-data check. No remote input or model loader."""
from pathlib import Path
import argparse
import csv
import hashlib
import json
import math
import re

BASE = Path(__file__).resolve().parent / "evidence"
# layer, first expert, last expert (inclusive). Derived from sampled header fields.
LAYOUT = {
    1: (0, 0, 21), 9: (1, 32, 63), 10: (1, 64, 95), 11: (1, 96, 127),
    331: (42, 148, 183), 277: (34, 220, 255), 289: (36, 148, 183),
    301: (38, 74, 110), 320: (41, 0, 36), 32: (4, 0, 31),
    40: (5, 0, 31), 117: (14, 160, 191), 173: (21, 160, 191), 260: (32, 128, 159)
}


def rebuild_header(shard):
    """Build the compact JSON, padding and prefix independently from sampled layout."""
    layer, first, last = LAYOUT[shard]
    root = f"model.layers.{layer}."
    info = {"__metadata__": {"format": "pt"}}
    pos = 0

    def tensor(name, *shape):
        nonlocal pos
        end = pos + math.prod(shape)
        info[name + ".weight"] = dict(dtype="F8_E4M3", shape=shape, data_offsets=[pos, end])
        pos = end

    if shard == 1:
        tensor("model.embed_tokens", 262144, 8192)
    if first == 0:
        tensor(root + "input_layernorm", 8192)
        for key, dim in [("q", 8192), ("k", 2048), ("v", 2048), ("o", 8192)]:
            tensor(root + f"self_attn.{key}_proj", dim, 8192)
        tensor(root + "post_attention_layernorm", 8192)
        tensor(root + "mlp.gate", 256, 8192)
    for expert in range(first, last + 1):
        prefix = root + f"mlp.experts.{expert}."
        tensor(prefix + "gate_proj", 4096, 8192)
        tensor(prefix + "up_proj", 4096, 8192)
        tensor(prefix + "down_proj", 8192, 4096)
    encoded = json.dumps(info, separators=(",", ":")).encode("ascii")
    encoded += b" " * (-len(encoded) % 8)
    return len(encoded).to_bytes(8, "little") + encoded, pos


def generate(header, payload_bytes, seed):
    """Use PCG64 in the observed block order, with no checkpoint written to disk."""
    import numpy as np
    h = hashlib.sha256(header)
    rng = np.random.Generator(np.random.PCG64(seed))
    while payload_bytes:
        n = min(payload_bytes, 64 * 1024**2)
        mag = rng.integers(16, 48, size=n, dtype=np.uint8)
        sign = rng.integers(0, 2, size=n, dtype=np.uint8)
        mag |= sign << 7
        h.update(mag)
        payload_bytes -= n
        del mag, sign
    return h.hexdigest()


def require(condition, message):
    if not condition:
        raise ValueError(message)


def records():
    draw = json.loads((BASE / "draws.json").read_text(encoding="utf-8"))
    spec = (BASE / "protocol.json").read_bytes().replace(b"\r\n", b"\n")
    require(hashlib.sha256(spec).hexdigest() == draw["protocol_sha256"], "protocol mismatch")
    ids = draw["draws"]
    require(len(ids) == 9 and all(1 <= i <= 331 for i in ids), "bad draw log")
    with (BASE / "results.csv").open(newline="", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    expected = ([("pilot", i) for i in (1, 9, 10, 11, 331)] +
                [("random", i) for i in ids] + [("control", 9)])
    require([(r["group"], int(r["shard"])) for r in rows] == expected, "sample list changed")
    for r in rows:
        i = int(r["shard"])
        header, size = rebuild_header(i)
        for key in ("header_sha256", "hub_sha256", "observed_sha256"):
            require(re.fullmatch("[a-f0-9]{64}", r[key]), "invalid digest")
        require(hashlib.sha256(header).hexdigest() == r["header_sha256"], f"header {i}")
        require(size + len(header) == int(r["bytes"]), f"size {i}")
        control = r["group"] == "control"
        require(int(r["seed"]) == (51 if control else i + 41), f"seed {i}")
        require((r["hub_sha256"] == r["observed_sha256"]) == (r["match"] == "yes"), f"record {i}")
    require(rows[-1]["hub_sha256"] == rows[1]["hub_sha256"] and rows[-1]["match"] == "no",
            "negative control is inconsistent")
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--all", action="store_true", help="recompute every row in memory")
    mode.add_argument("--shard", type=int, choices=sorted(LAYOUT),
                      help="recompute one shard (9 also runs its negative control)")
    args = parser.parse_args()
    rows = records()
    print("Checked recorded rows, reconstructed header digests and sizes.")
    for r in rows:
        i = int(r["shard"])
        if not args.all and i != args.shard:
            continue
        digest = generate(*rebuild_header(i), int(r["seed"]))
        require(digest == r["observed_sha256"], f"could not reproduce {i}: {digest}")
        match = digest == r["hub_sha256"]
        print(r["group"], i, "match" if match else "mismatch", digest, flush=True)
    if not args.all:
        print("The confidence summary below uses the saved draw records, not a full replay.")
    count = sum(r["match"] == "yes" for r in rows if r["group"] == "random")
    lower = max(n for n in range(1, 332) if 20 * (n - 1)**9 <= 331**9) if count == 9 else 0
    print(f"Recorded random draws: {count}/9. One-sided 95% lower bound: {lower}/331.")


if __name__ == "__main__":
    main()

