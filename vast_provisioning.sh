#!/bin/bash
set -eo pipefail
. /venv/main/bin/activate

COMFY_DIR="${WORKSPACE:-/workspace}/ComfyUI"
COMFY_REF="v0.47.2"
M="$COMFY_DIR/models"
WITH_H3="${WITH_H3:-1}"       # 0 per saltare i modelli video
WITH_FLUX="${WITH_FLUX:-1}"   # 0 per saltare Flux

# 1) ComfyUI alla versione testata
cd "$COMFY_DIR"
if [ "$(git describe --tags --exact-match 2>/dev/null || true)" != "$COMFY_REF" ]; then
  git fetch --tags --quiet origin
  git checkout --quiet "$COMFY_REF"
  pip install -q -r requirements.txt
fi

dl() {  # url destinazione (idempotente, con ripresa)
  [ -f "$2" ] && return 0
  mkdir -p "$(dirname "$2")"
  curl -fL -C - --retry 5 -H "Authorization: Bearer ${HF_TOKEN:-}" -o "$2.part" "$1" || return 1
  mv "$2.part" "$2"
}

# 2) MiniMax H3 (image-to-video)
if [ "$WITH_H3" = "1" ]; then
  H3=https://huggingface.co/Comfy-Org/MiniMax-H3/resolve/main
  dl $H3/diffusion_models/minimax_h3_fl2va_pruned_int8_convrot.safetensors $M/diffusion_models/minimax_h3_fl2va_pruned_int8_convrot.safetensors
  dl $H3/text_encoders/qwen3vl_32b_minimax_h3_int8_convrot.safetensors     $M/text_encoders/qwen3vl_32b_minimax_h3_int8_convrot.safetensors
  dl $H3/vae/minimax_h3_video_vae_int8_convrot.safetensors                  $M/vae/minimax_h3_video_vae_int8_convrot.safetensors
  dl $H3/vae/minimax_h3_audio_vae_fp32.safetensors                          $M/vae/minimax_h3_audio_vae_fp32.safetensors
  dl $H3/loras/minimax_h3_fl2v_turbo_8step_v1.0_comfyui_bf16.safetensors    $M/loras/minimax_h3_fl2v_turbo_8step_v1.0_comfyui_bf16.safetensors
fi

# 3) Flux.1 dev (immagini). Un errore qui non blocca il resto.
if [ "$WITH_FLUX" = "1" ]; then
  BFL=https://huggingface.co/black-forest-labs/FLUX.1-dev/resolve/main
  TE=https://huggingface.co/comfyanonymous/flux_text_encoders/resolve/main
  {
    dl $BFL/flux1-dev.safetensors   $M/diffusion_models/flux1-dev.safetensors
    dl $BFL/ae.safetensors          $M/vae/ae.safetensors
    dl $TE/clip_l.safetensors       $M/text_encoders/clip_l.safetensors
    dl $TE/t5xxl_fp16.safetensors   $M/text_encoders/t5xxl_fp16.safetensors
  } || echo "ATTENZIONE: download Flux fallito (licenza HF non accettata? token?)"
fi

if [ "$WITH_KONTEXT" = "1" ]; then
  {
    dl $BFL_K/flux1-kontext-dev.safetensors  $M/diffusion_models/flux1-kontext-dev.safetensors
  } || echo "ATTENZIONE: download Kontext fallito (licenza HF non accettata?)"
fi

echo "Provisioning completato"
