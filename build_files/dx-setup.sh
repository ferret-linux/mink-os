#!/bin/bash
set -euxo pipefail

shopt -s inherit_errexit
# ---------------------------------------------------------------------------
# Package groups (arrays). Keep these separated/commented for readability;
# they all get flattened into ONE dnf transaction below.
# ---------------------------------------------------------------------------

BUILD_TOOLS=(
  doxygen
  gcc-c++
  diffstat
  systemtap
  patchutils
  subversion
  glibc-devel
  libxcrypt-compat
  pkgconf-pkg-config
)

DOCKER=(
  docker-ce
  lazydocker
  docker-ce-cli
  containerd.io
  docker-buildx-plugin
  docker-compose-plugin
)

# rootlesskit + slirp4netns are the rootless runtime for BOTH rootless
# nerdctl (containerd-rootless.sh) and rootless docker (dockerd-rootless.sh).
# containerd-rootless.sh has no pasta fallback, so slirp4netns is required;
# rootlesskit also needs `ip` (iproute, installed for all variants in mx-setup.sh).
# docker-buildkit (buildkitd/buildctl) is what `nerdctl build` talks to;
# its units are in system_files/dx (rootful socket + rootless user unit).
NERDCTL=(
  nerdctl
  rootlesskit
  slirp4netns
  fuse-overlayfs
  docker-buildkit
  stargz-snapshotter
  containernetworking-plugins
)

PODMAN=(
  skopeo
  buildah
  podman-tui
  podman-machine
)

LXC=(
  lxc
  criu
  lxcfs
  lxc-libs
  lxc-templates
)

COCKPIT=(
  cockpit
  cockpit-ws
  cockpit-files
  cockpit-bridge
  cockpit-ostree
  cockpit-podman
  cockpit-system
  cockpit-selinux
  cockpit-storaged
  cockpit-machines
  cockpit-ws-selinux
  cockpit-networkmanager
)

CLI_UTILS=(
  gh
  jq
  yq
  tmux
  ncdu
  yazi
  direnv
  hyperfine
)

GIT_TOOLS=(
  gitui
  lazygit
  gitleaks
  git-annex
  git-delta
  git-crypt
  difftastic
  git-filter-repo
)

MUSL_TOOLCHAIN=(
  musl-gcc
  musl-libc
  musl-devel
  musl-filesystem
  musl-libc-static
)

DEV_TOOLS=(
  act
  yamllint
  waydroid
  shellcheck
  android-tools
  markdownlint-cli2
)

FUSE_TOOLS=(
  ifuse
  bindfs
  jmtpfs
  nbdfuse
  chunkfs
  gphotofs
  fuse-zip
  fuse-afp
  apfs-fuse
  s3fs-fuse
  fuse-encfs
  erofs-fuse
  fuse-sshfs
  squashfuse
  archivemount
  fuse-bcachefs
  fuse-dislocker
)

AUDIO=(
  alsa-tools
  pipewire-utils
)

GSTREAMER=(
  gstreamer1-plugins-bad-opencv
  gstreamer1-plugins-bad-fluidsynth
)

# ---------------------------------------------------------------------------
# Flatten everything into one package list and install in a single
# dnf transaction. Order in the array doesn't matter to dnf's resolver.
# ---------------------------------------------------------------------------
ALL_PACKAGES=(
  "${BUILD_TOOLS[@]}"
  "${DOCKER[@]}"
  "${PODMAN[@]}"
  "${LXC[@]}"
  "${NERDCTL[@]}"
  "${COCKPIT[@]}"
  "${CLI_UTILS[@]}"
  "${GIT_TOOLS[@]}"
  "${MUSL_TOOLCHAIN[@]}"
  "${DEV_TOOLS[@]}"
  "${FUSE_TOOLS[@]}"
  "${AUDIO[@]}"
  "${GSTREAMER[@]}"
)

dnf install -y --setopt=install_weak_deps=False "${ALL_PACKAGES[@]}"

# ---------------------------------------------------------------------------
# Rootless docker launcher (dockerd-rootless.sh)
#
# The user docker.service runs it on every start: it wraps dockerd in
# rootlesskit (user namespace + slirp4netns network + port forwarding).
# It only ships in docker-ce-rootless-extras from Docker's official repo,
# which bundles its own /usr/bin/rootlesskit and Conflicts: rootlesskit — so
# it can't sit next to Fedora's rootlesskit that rootless nerdctl needs.
# dockerd-rootless.sh falls back to the `rootlesskit` on PATH, so pull just
# that script out of the RPM matching the installed docker-ce, after
# checking Docker's signature in a throwaway keyring (nothing is left in the
# image's rpmdb or repo list). dockerd-rootless-setuptool.sh is not needed:
# the image already ships the unit and the CLI context helper it would create.
# ---------------------------------------------------------------------------
DOCKER_EVR="$(rpm -q --qf '%{VERSION}-%{RELEASE}' docker-ce)"
ROOTLESS_TMP="$(mktemp -d)"
# shellcheck disable=SC2016  # $releasever/$basearch are expanded by dnf, not bash
dnf download -y --destdir "${ROOTLESS_TMP}" \
  --repofrompath='docker-ce-upstream,https://download.docker.com/linux/fedora/$releasever/$basearch/stable' \
  --repo=docker-ce-upstream \
  "docker-ce-rootless-extras-${DOCKER_EVR}"
curl -fsSL --retry 3 https://download.docker.com/linux/fedora/gpg -o "${ROOTLESS_TMP}/docker.gpg"
mkdir -p "${ROOTLESS_TMP}/rpmdb"
rpmkeys --dbpath "${ROOTLESS_TMP}/rpmdb" --import "${ROOTLESS_TMP}/docker.gpg"
rpmkeys --dbpath "${ROOTLESS_TMP}/rpmdb" --checksig "${ROOTLESS_TMP}"/docker-ce-rootless-extras-*.rpm
(
  cd "${ROOTLESS_TMP}"
  rpm2archive -n - < docker-ce-rootless-extras-*.rpm |
    tar -x ./usr/bin/dockerd-rootless.sh
)
install -m 0755 "${ROOTLESS_TMP}/usr/bin/dockerd-rootless.sh" /usr/bin/
# The user docker.service passes CONTAINERD_ROOTLESS_ROOTLESSKIT_STATE_DIR to
# let rootless docker and nerdctl run side by side; fail here, not at login,
# if a future dockerd-rootless.sh drops the knob.
grep -q 'CONTAINERD_ROOTLESS_ROOTLESSKIT_STATE_DIR' /usr/bin/dockerd-rootless.sh ||
  { echo "dockerd-rootless.sh lost CONTAINERD_ROOTLESS_ROOTLESSKIT_STATE_DIR; the user docker.service depends on it" >&2; exit 1; }
rm -rf "${ROOTLESS_TMP}"

# Settings
systemctl enable containerd.service
systemctl enable docker.service
systemctl enable cockpit.socket
systemctl enable docker.socket
systemctl enable podman.socket