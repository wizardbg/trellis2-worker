# RunPod serverless worker: ComfyUI with native TRELLIS.2 image-to-3D support.
#
# Base: official runpod worker-comfyui (5.10.0, Sept 2026) = ComfyUI 0.34.0.
# The native TRELLIS.2 nodes (comfy_extras/nodes_trellis2.py) are in newer
# ComfyUI builds, so we pull current master and reinstall requirements.
# NB: the image has TWO venvs — /comfyui/.venv (comfy-cli's workspace) and
# /opt/venv (the one start.sh launches ComfyUI with). Install into /opt/venv
# explicitly, or ComfyUI loads old deps (comfy_aimdo 0.4.x lacks .storage).
# NB: importing the node modules outside a CPU-mode ComfyUI init fails with
# "Found no NVIDIA driver" on the build machine — rely on ComfyUI's own
# `--quick-test-for-ci --cpu` smoke test (it imports the whole node graph).
# Models are NOT baked in — they live on the network volume (/runpod-volume/models).
FROM runpod/worker-comfyui:5.10.0-base-cuda12.8.1

USER root

# --- ComfyUI with native TRELLIS.2 (shape + texture stages, mesh nodes) ---
RUN cd /comfyui \
    && git fetch --depth 1 origin master \
    && git reset --hard FETCH_HEAD \
    && uv pip install --python /opt/venv/bin/python -r requirements.txt \
    && uv pip install --python /opt/venv/bin/python "transformers>=4.50.3,<5" "huggingface-hub<1.0"

# --- worker patch: return Save3DAdvanced GLB files (stock handler only reads "images") ---
COPY patch_handler.py /tmp/patch_handler.py
RUN python3 /tmp/patch_handler.py /handler.py && python3 -m py_compile /handler.py

# --- extra model paths on the network volume for TRELLIS.2 model types ---
# worker's extra_model_paths.yaml lacks diffusion_models / geometry_estimation / background_removal
RUN printf '  diffusion_models: models/diffusion_models/\n  geometry_estimation: models/geometry_estimation/\n  background_removal: models/background_removal/\n' >> /comfyui/extra_model_paths.yaml \
    && cat /comfyui/extra_model_paths.yaml

# Worker's own smoke test: start ComfyUI briefly on CPU (imports all nodes).
RUN cd /comfyui && timeout 300 /opt/venv/bin/python main.py --quick-test-for-ci --cpu

WORKDIR /
