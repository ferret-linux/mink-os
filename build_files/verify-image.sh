#!/bin/bash
# Checks the finished image for its variant, and fails the build on anything
# missing: groups and system users, enabled services, commands, the AI
# backends' libraries, and the system_files overlays.
#
# Groups are made at build time (groups.sh runs just before this). Each must
# also be declared in MinkOS's own sysusers.d/ferret-*.conf: an image update
# doesn't merge new groups into an /etc/group a machine has changed, but
# systemd-sysusers adds any missing ones at every boot.

# has, declared and the like are tests: calling them in if is the point.
# shellcheck disable=SC2310
set -euo pipefail

shopt -s inherit_errexit

: "${IMAGE_NAME:?}"
CTX=${1:?usage: verify-image.sh <build context>}

failures=0
ok()  { printf '  ok   %s\n' "$*"; }
bad() { printf '  FAIL %s\n' "$*" >&2; failures=$((failures + 1)); }

# ── Variant flags: the same selection as the Containerfile ─────────────────────
has() {
  case "$1" in
    ess)    case "$IMAGE_NAME" in *-mx|*-mx-nvidia) return 1 ;; *) return 0 ;; esac ;;
    nvidia) case "$IMAGE_NAME" in *-nvidia) return 0 ;; *) return 1 ;; esac ;;
    dx)     case "$IMAGE_NAME" in *-dx|*-dx-*|*-vx|*-vx-*|*-ax|*-ax-*) return 0 ;; *) return 1 ;; esac ;;
    vx)     case "$IMAGE_NAME" in *-vx|*-vx-*|*-ax|*-ax-*) return 0 ;; *) return 1 ;; esac ;;
    gx)     case "$IMAGE_NAME" in *-gx|*-gx-*) return 0 ;; *) return 1 ;; esac ;;
    cuda)   case "$IMAGE_NAME" in *-dx-nvidia|*-vx-nvidia|*-ai-nvidia|*-ax-nvidia) return 0 ;; *) return 1 ;; esac ;;
    ai)     case "$IMAGE_NAME" in *-ai|*-ai-*|*-ax|*-ax-*) return 0 ;; *) return 1 ;; esac ;;
    *)      echo "unknown flavor: $1" >&2; exit 2 ;;
  esac
}

flavors=(mx)
for f in ess dx vx gx ai; do
  if has "$f"; then
    case $f in ess) flavors+=(essentials) ;; *) flavors+=("$f") ;; esac
  fi
done
echo "Verifying ${IMAGE_NAME} (system_files: ${flavors[*]})"

# ── Groups and system users ────────────────────────────────────────────────────
echo "Groups and system users:"
# Only MinkOS's own declarations count: a group must not depend on a package
# happening to declare it.
sysusers=$(cat /usr/lib/sysusers.d/ferret-*.conf)

declared() {  # declared <g|u> <name>
  local kind=$1 name=$2
  if [[ $kind == g ]]; then
    # A user line also makes a group of the same name.
    grep -qE "^[gu][[:space:]]+${name}[[:space:]]" <<<"$sysusers"
  else
    grep -qE "^u[[:space:]]+${name}[[:space:]]" <<<"$sysusers"
  fi
}

check_group() {
  local group=$1 found
  found=$(getent group "$group") || found=""
  if [[ -z $found ]]; then
    bad "group $group does not exist in the image"
  elif ! declared g "$group"; then
    bad "group $group exists but no sysusers.d/ferret-*.conf declares it (it would go missing on updated machines)"
  else
    ok "group $group"
  fi
}

check_user() {
  local user=$1 found
  found=$(getent passwd "$user") || found=""
  if [[ -z $found ]]; then
    bad "user $user does not exist in the image"
  elif ! declared u "$user"; then
    bad "user $user exists but no sysusers.d/ferret-*.conf declares it"
  else
    ok "user $user"
  fi
}

# Every group ferret-groups.service adds users to. A group only some variants
# have must be listed here; one this script doesn't know fails the build, so
# a new group can't be added without saying where it comes from.
groups_script=/usr/libexec/add_users_to_groups.sh
group_list=$(sed -n '/^GROUPS_TO_ADD=(/,/^)/{/^GROUPS_TO_ADD=(/d;/^)/d;p}' "$groups_script")
group_list=$(sed -E 's/#.*//' <<<"$group_list")
read -r -d '' -a wanted <<<"$group_list" || true
((${#wanted[@]} > 0)) || bad "no groups found in $groups_script"

for group in "${wanted[@]}"; do
  case $group in
    i2c|kvm|input|plugdev|render|video) need=mx ;;
    docker) need=dx ;;
    incus|incus-admin|libvirt) need=vx ;;
    gamemode) need=gx ;;
    *) bad "group $group in $groups_script is unknown to verify-image.sh: add it there"; continue ;;
  esac
  if [[ $need == mx ]] || has "$need"; then
    check_group "$group"
  fi
done

if has dx; then check_group docker; fi
if has vx; then check_user libvirtdbus; fi
if has ai; then check_user ollama; fi

# Fedora's fixed GIDs, which ferret-mx.conf repeats.
for pair in kvm:36 video:39 input:104 render:105; do
  name=${pair%%:*} want=${pair#*:}
  entry=$(getent group "$name") || entry=""
  gid=$(cut -d: -f3 <<<"$entry")
  if [[ $gid == "$want" ]]; then ok "group $name has GID $want"; else bad "group $name has GID ${gid:-none}, not $want"; fi
done

# ── Device permissions ─────────────────────────────────────────────────────────
echo "Device rules:"
for rules in /usr/lib/udev/rules.d/70-ferret-*.rules; do
  if result=$(udevadm verify "$rules" 2>&1); then ok "$rules"; else bad "$rules: $result"; fi
done

# ── Services ───────────────────────────────────────────────────────────────────
echo "Services:"
enabled() {  # enabled [--global] <unit>...
  local scope=() unit state
  if [[ $1 == --global ]]; then scope=(--global); shift; fi
  for unit in "$@"; do
    state=$(systemctl "${scope[@]}" is-enabled "$unit" 2>&1) || true
    if [[ $state == enabled || $state == static || $state == alias ]]; then
      ok "${scope[*]:+${scope[*]} }$unit ($state)"
    else
      bad "${scope[*]:+${scope[*]} }$unit is ${state:-not found}"
    fi
  done
}

enabled ferret-hostname.service ferret-flatpak.service ferret-groups.service ferret-groups.path ferret-rfkill.service
if has nvidia; then enabled nvidia-persistenced.service nvidia-cdi-refresh.path nvidia-cdi-refresh.service; fi
if has dx; then
  enabled containerd.service docker.service docker.socket podman.socket buildkit.socket
  enabled --global docker.service containerd.service buildkit.service
  # Rootless docker and nerdctl run side by side on separate containerd sockets.
  if grep -q 'containerd-nerdctl.sock' /usr/lib/systemd/user/containerd.service &&
    grep -q 'CONTAINERD_ROOTLESS_ROOTLESSKIT_STATE_DIR' /usr/lib/systemd/user/docker.service &&
    [[ -x /usr/lib/systemd/user-environment-generators/90-ferret-containerd ]]; then
    ok "rootless docker and nerdctl containerd sockets are split"
  else
    bad "rootless docker/nerdctl split-socket config missing"
  fi
fi
if has vx; then enabled incus.socket incus-user.socket; fi
if has ai; then enabled ollama.service; fi

# ── Commands ───────────────────────────────────────────────────────────────────
echo "Commands:"
commands() {
  local cmd path
  for cmd in "$@"; do
    if path=$(command -v "$cmd"); then ok "$cmd ($path)"; else bad "$cmd is not installed"; fi
  done
}

commands podman gum zsh
if has nvidia; then commands nvidia-smi; fi
if has cuda; then commands nvcc; fi
if has dx; then commands docker nerdctl containerd buildkitd rootlesskit dockerd-rootless.sh containerd-rootless.sh; fi
if has vx; then commands virsh incus; fi
if has gx; then commands gamemoderun; fi
if has ai; then
  commands ollama llama-server llama-cli whisper-cli voxtype ramalama uv hf aria2c nvtop clinfo wtype \
    ai-info ai-webui ai-cleanup
fi

# ── AI libraries: every dependency resolves ────────────────────────────────────
if has ai; then
  echo "AI libraries:"
  libs=(
    /usr/bin/ollama /usr/bin/llama-server /usr/bin/whisper-cli
    /usr/lib64/ggml/libggml-vulkan.so
  )
  if has nvidia; then
    libs+=(
      /usr/lib64/ggml/libggml-cuda.so
      /usr/lib/ollama/cuda_v13/libggml-cuda.so
      /usr/lib64/whisper-cpp/ggml/libggml-cuda.so
    )
  fi
  for lib in "${libs[@]}"; do
    if [[ ! -e $lib ]]; then
      bad "$lib is missing"
      continue
    fi
    deps=$(ldd "$lib" 2>&1) || true
    missing=$(grep 'not found' <<<"$deps") || missing=""
    if [[ -n $missing ]]; then
      bad "$lib: $missing"
    else
      ok "$lib"
    fi
  done
fi

# ── system_files overlays: applied, and scripts still executable ───────────────
echo "system_files:"
for flavor in "${flavors[@]}"; do
  src=$CTX/system_files/$flavor
  count=0
  # Paths relative to the overlay, one per line (none has a newline in it).
  overlay=$(find "$src" \( -type f -o -type l \) -printf '/%P\n')
  while IFS= read -r rel; do
    [[ -n $rel ]] || continue
    count=$((count + 1))
    if [[ ! -e $rel && ! -L $rel ]]; then
      bad "$flavor: $rel was not installed"
    elif [[ -x $src$rel && ! -L $src$rel && ! -x $rel ]]; then
      bad "$flavor: $rel lost its executable bit"
    fi
  done <<<"$overlay"
  ok "$flavor: $count files"
done

if ((failures > 0)); then
  echo "verify-image: ${failures} problem(s) in ${IMAGE_NAME}" >&2
  exit 1
fi
echo "verify-image: ${IMAGE_NAME} is complete"
