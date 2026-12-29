# RunPod serverless worker: ComfyUI with native TRELLIS.2 image-to-3D support.
#
# Base: official runpod worker-comfyui (5.10.0, Sept 2026) = ComfyUI 0.34.0.
# The native TRELLIS.2 nodes (comfy_extras/nodes_trellis2.py) are in newer
# ComfyUI builds, so we pull current master and reinstall requirements.
# Models are NOT baked in — they live on the network volume (/runpod-volume/models).
FROM runpod/worker-comfyui:5.10.0-base-cuda12.8.1

USER root

# --- ComfyUI with native TRELLIS.2 (shape + texture stages, mesh nodes) ---
RUN cd /comfyui \
    && git fetch --depth 1 origin master \
    && git reset --hard FETCH_HEAD \
    && uv pip install -r requirements.txt \
    && uv pip install "transformers>=4.50.3,<5" "huggingface-hub<1.0" \
    && python -c "import comfy_extras.nodes_trellis2" || true

# Re-run the worker's own smoke test: start ComfyUI briefly on CPU.
RUN cd /comfyui && timeout 300 python main.py --quick-test-for-ci --cpu

WORKDIR /
