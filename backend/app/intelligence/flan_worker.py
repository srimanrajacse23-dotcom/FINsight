"""One bounded CPU inference. Only stdin/stdout connect this process to the app."""

import json
import os
import sys
from functools import lru_cache
from pathlib import Path


@lru_cache(maxsize=1)
def sessions():
    import onnxruntime as ort
    from tokenizers import Tokenizer

    ort.disable_telemetry_events()
    root = Path(os.environ["FINSIGHT_FLAN_DIR"])
    tokens = Tokenizer.from_file(str(root / "tokenizer.json"))
    opts = ort.SessionOptions()
    opts.intra_op_num_threads = 1
    opts.inter_op_num_threads = 1
    opts.enable_cpu_mem_arena = False
    opts.enable_mem_pattern = False
    opts.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_BASIC

    def session(name):
        return ort.InferenceSession(
            str(root / (name + "_model_quantized.onnx")),
            sess_options=opts,
            providers=["CPUExecutionProvider"],
        )

    return tokens, session("encoder"), session("decoder")


def generate(prompt, choices):
    import numpy as np

    tokens, encoder, decoder = sessions()
    ids = np.array([tokens.encode(prompt).ids[:160]], dtype=np.int64)
    mask = np.ones_like(ids)
    hidden = encoder.run(
        ["last_hidden_state"], dict(input_ids=ids, attention_mask=mask)
    )[0]

    # Greedy decoding over a prefix tree. Forced spans need no model call.
    paths = [(i, tokens.encode(choice).ids) for i, choice in enumerate(choices)]
    prefix = []
    while len(paths) > 1:
        pos = len(prefix)
        valid = {seq[pos] for _, seq in paths}
        if len(valid) == 1:
            token = next(iter(valid))
        else:
            logits = decoder.run(
                ["logits"],
                dict(
                    input_ids=np.array([[0, *prefix]], dtype=np.int64),
                    encoder_hidden_states=hidden,
                    encoder_attention_mask=mask,
                ),
            )[0][0, -1]
            token = max(sorted(valid), key=lambda i: float(logits[i]))
        prefix.append(token)
        paths = [(i, seq) for i, seq in paths if seq[pos] == token]
    return paths[0][0]


if __name__ == "__main__":
    request = json.load(sys.stdin)
    print(generate(request["prompt"], request["choices"]))
