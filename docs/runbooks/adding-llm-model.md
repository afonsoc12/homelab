# Adding an LLM Model

Models run in `llama-swap` (`kubernetes/apps/ai/llama-swap/values.yaml`). Every model file is checked against a pinned SHA256 before the server starts, and the pod stops on a mismatch. Treat a model like any other dependency: pin it, and verify it against a source you trust.

## Steps

1. Pick the GGUF file on Hugging Face and note the **commit hash** of the repository revision (not a branch such as `main`). Check that it fits the node: file size plus about 1 GB must fit in the pod's memory limit.
2. Get the SHA256 Hugging Face publishes for that exact file at that commit (the `lfs.sha256` field of `https://huggingface.co/api/models/<repo>/revision/<commit>?blobs=true`). Do not compute it from your own download; that would trust the download.
3. In `values.yaml`, add a line to `models.txt`: `<sha256> <https URL with /resolve/<commit>/> <file name>`.
4. Add an entry under `models:` in `config.yaml` with the same file name, a `ttl` and the llama-server flags. Keep `--host 127.0.0.1`.
5. If the PVC is too small, grow `pvc.resources.requests.storage`.
6. Run `uv run python scripts/verify_ai_pins.py --online`. It must print `0 failed`.
7. Open a pull request. CI runs the same check.

The init container deletes any `.gguf` file that is not listed in `models.txt`, so removing a line removes the model from disk on the next restart.

## Updating an image

Change the tag and the digest together. Get the digest with `docker buildx imagetools inspect <image>:<tag>` and run the verifier. Never leave a tag without a digest.
