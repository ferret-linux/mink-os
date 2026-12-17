#!/bin/bash
# Local AI (*-ai / *-ax image variants only): ollama, llama.cpp, whisper.cpp
# and voxtype from ferret-pkgs, and the tools around them. *-nvidia variants
# add the CUDA backends and cuDNN; the others add Intel's Level Zero and NPU
# runtimes. Every variant runs the Vulkan backends.

set -ouex pipefail

shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# Package groups (arrays). Kept separated/commented for readability;
# flattened into ONE dnf transaction below.
# ---------------------------------------------------------------------------

# ferret-pkgs builds (priority 60) win over Fedora's older ones (99).
AI_RUNTIMES=(
  ollama        # model server, as ollama.service on 127.0.0.1:11434
  llama-cpp     # llama-server, llama-cli and the rest; the system ggml
  whisper-cpp   # speech to text
  voxtype       # push-to-talk dictation
)

AI_TOOLS=(
  ramalama                  # run models in containers
  uv                        # Python environments for AI projects
  python3-pip
  python3-huggingface-hub   # the hf CLI, to download models
  aria2                     # fast, resumable model downloads
  nvtop                     # GPU monitor
  clinfo                    # OpenCL devices
  wtype                     # voxtype types into Wayland windows with it
  herdr                     # tmux but ai agent oriented
)

AI_NVIDIA=(
  ollama-nvidia
  llama-cpp-nvidia
  whisper-cpp-nvidia
  cudnn
)

AI_INTEL=(
  intel-level-zero    # Level Zero for Intel GPUs
  oneapi-level-zero   # the Level Zero loader
  intel-npu-driver    # Intel NPU (Core Ultra)
)

ALL_PACKAGES=(
  "${AI_RUNTIMES[@]}"
  "${AI_TOOLS[@]}"
)

case "${IMAGE_NAME:-}" in
  *-nvidia)
    # The CUDA backends link negativo17's CUDA libraries (libcublas,
    # libcudart); nvidia.sh and cuda.sh remove this repo when they finish.
    dnf config-manager addrepo --from-repofile=https://negativo17.org/repos/fedora-nvidia.repo
    dnf config-manager setopt fedora-nvidia.enabled=1
    dnf config-manager setopt fedora-nvidia.priority=70
    dnf makecache --refresh
    ALL_PACKAGES+=("${AI_NVIDIA[@]}")
    ;;
  *) ALL_PACKAGES+=("${AI_INTEL[@]}") ;;
esac

dnf install --setopt=install_weak_deps=False -y "${ALL_PACKAGES[@]}"

# The ferret-pkgs builds must be the ones installed, not Fedora's.
for pkg in "${AI_RUNTIMES[@]}"; do
  release=$(rpm -q --qf '%{RELEASE}' "$pkg")
  [[ $release == *mink* ]] || { echo "$pkg is not the ferret-pkgs build ($release)" >&2; exit 1; }
done

systemctl enable ollama.service

# Cleanup
if [[ -f /etc/yum.repos.d/fedora-nvidia.repo ]]; then
  dnf config-manager setopt fedora-nvidia.enabled=0
  rm -f /etc/yum.repos.d/fedora-nvidia.repo
fi
