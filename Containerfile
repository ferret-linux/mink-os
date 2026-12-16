# ==============================================================
#  MinkOS container image build
#  Base: ${BASE_IMAGE}
# ==============================================================

ARG BASE_IMAGE

# ── Build context ─────────────────────────────────────────────
# Allow build scripts and system_files overlays to be referenced
# without being copied into the final image directly.
FROM scratch AS ctx
COPY build_files /
COPY system_files /system_files

# ── Base image ───────────────────────────────────────────────
FROM ${BASE_IMAGE}

ARG IMAGE_NAME
ENV IMAGE_NAME=${IMAGE_NAME}

# Make /opt a real directory before package install (some packages
# expect to write here directly).
RUN rm -rf /opt && mkdir -p /opt

# Make install_weak_deps=False default
RUN echo "install_weak_deps=False" >> /etc/dnf/dnf.conf

# ── Repositories: add Ferret/negativo17, strip Fedora repos ─────
RUN dnf install -y --refresh --setopt=install_weak_deps=False dnf5-plugins && \
    dnf config-manager addrepo --from-repofile=https://negativo17.org/repos/fedora-multimedia.repo && \
    dnf config-manager addrepo --from-repofile=https://negativo17.org/repos/fedora-cdrtools.repo && \
    dnf config-manager addrepo --from-repofile=https://ferret-linux.github.io/repo/ferret-kmods.repo && \
    dnf config-manager addrepo --from-repofile=https://ferret-linux.github.io/repo/ferret-pkgs.repo && \
    dnf config-manager setopt fedora-multimedia.enabled=1 && \
    dnf config-manager setopt fedora-cdrtools.enabled=1 && \
    dnf config-manager setopt ferret-kmods.enabled=1 && \
    dnf config-manager setopt ferret-pkgs.enabled=1 && \
    dnf config-manager setopt fedora-multimedia.priority=80 && \
    dnf config-manager setopt fedora-cdrtools.priority=90 && \
    dnf config-manager setopt ferret-kmods.priority=50 && \
    dnf config-manager setopt ferret-pkgs.priority=60 && \
    dnf --refresh makecache && \
    dnf remove -y fedora-repos-archive && \
    rm -f /usr/share/dnf5/repos.d/fedora-updates-testing.repo && \
    rm -f /usr/share/dnf5/repos.d/fedora-updates-archive.repo && \
    rm -f /usr/share/dnf5/repos.d/fedora-cisco-openh264.repo && \
    dnf autoremove -y && \
    dnf clean packages && \
    dnf clean all

# ── Mini packages (ALL image variants) ─────────────────────────
# The minimal/core package set. Every single image flavor gets this,
# including the *-mx and *-mx-nvidia variants.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    bash /ctx/mx-setup.sh

# ── Essentials packages (all variants EXCEPT *-mx / *-mx-nvidia) ──
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    case "${IMAGE_NAME}" in \
        *-mx|*-mx-nvidia) : ;; \
        *) bash /ctx/essentials.sh ;; \
    esac

# ── NVIDIA drivers (*-nvidia image variants only) ──────────────
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    case "${IMAGE_NAME}" in \
        *-nvidia) bash /ctx/nvidia.sh ;; \
        *) : ;; \
    esac

# ── Developer packages (*-dx / *-vx / *-ax and their -nvidia variants only) ─
# -vx is the same as -dx (it gets the identical dx-setup.sh package set)
# plus an additional vx-setup.sh step below. -ax is -vx plus the AI step.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    case "${IMAGE_NAME}" in \
        *-dx|*-dx-*|*-vx|*-vx-*|*-ax|*-ax-*) bash /ctx/dx-setup.sh ;; \
        *) : ;; \
    esac

# ── Virtualization packages (*-vx / *-ax and their -nvidia variants only) ──
# vx = dx + vx-setup.sh (libvirt/qemu/incus virtualization stack).
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    case "${IMAGE_NAME}" in \
        *-vx|*-vx-*|*-ax|*-ax-*) bash /ctx/vx-setup.sh ;; \
        *) : ;; \
    esac

# ── Gaming packages (*-gx / *-gx-nvidia image variants only) ────
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    case "${IMAGE_NAME}" in \
        *-gx|*-gx-*) bash /ctx/gx-setup.sh ;; \
        *) : ;; \
    esac

# ── Multilib packages (*-gx / *-gx-nvidia image variants only) ──
# 32-bit (i686) compatibility libs needed by Wine/Proton/Steam titles.
# No NVIDIA handling here — 32-bit NVIDIA libs are installed from
# nvidia.sh when the image is also an *-nvidia variant.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    case "${IMAGE_NAME}" in \
        *-gx|*-gx-*) bash /ctx/multilib.sh ;; \
        *) : ;; \
    esac

# ── CUDA packages (*-dx-nvidia / *-vx-nvidia / *-ai-nvidia / *-ax-nvidia only) ──
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    case "${IMAGE_NAME}" in \
        *-dx-nvidia|*-vx-nvidia|*-ai-nvidia|*-ax-nvidia) bash /ctx/cuda.sh ;; \
        *) : ;; \
    esac

# ── Local AI (*-ai / *-ax and their -nvidia variants only) ─────
# ai = essentials + ai-setup.sh; ax = vx + ai-setup.sh. ollama, llama.cpp,
# whisper.cpp and voxtype from ferret-pkgs, with CUDA backends and cuDNN on
# -nvidia variants and Intel Level Zero/NPU runtimes on the others.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    case "${IMAGE_NAME}" in \
        *-ai|*-ai-*|*-ax|*-ax-*) bash /ctx/ai-setup.sh ;; \
        *) : ;; \
    esac

# ── /opt → immutable tree migration ───────────────────────────
# Move /opt contents into the immutable /usr tree and create
# tmpfiles.d entries to symlink them back at runtime.
RUN mkdir -p /usr/lib/opt && \
    mv /opt/* /usr/lib/opt/ 2>/dev/null || true && \
    for dir in /usr/lib/opt/*/; do \
        opt=$(basename "$dir"); \
        echo "L+?  \"/opt/${opt}\"  -  -  -  -  /usr/lib/opt/${opt}" > /usr/lib/tmpfiles.d/99-optfix-${opt}.conf; \
    done

# ── Remove Fedora-specific bloat ──────────────────────────────
RUN dnf remove -y \
    nano \
    htop \
    micro \
    toolbox \
    firefox \
    fdk-aac-free \
    firefox-langpacks \
    fedora-repos-archive \
    glibc-minimal-langpack \
    jack-audio-connection-kit \
    gstreamer1-plugins-bad-free \
    gstreamer1-plugins-bad-free-extras

# nvtop is the GPU monitor the AI images install; the others drop it.
RUN case "${IMAGE_NAME}" in \
        *-ai|*-ai-*|*-ax|*-ax-*) : ;; \
        *) ! rpm -q nvtop >/dev/null || dnf remove -y nvtop ;; \
    esac

# ── Package version lock ─────────────────────────────────────
# Lock all installed packages to their current versions/releases,
# making rebase/upgrade behavior deterministic for this image.
# (dnf5 writes this to /etc/dnf/versionlock.toml — part of the
# committed OS tree, not /var — so it persists correctly.)
RUN dnf versionlock add $(rpm -qa --qf '%{NAME}\n')

# ── Repository cleanup ───────────────────────────────────────
# Remove build-only repos so they don't ship in the final image.
RUN dnf config-manager setopt fedora-multimedia.enabled=0 && \
    dnf config-manager setopt fedora-cdrtools.enabled=0 && \
    dnf config-manager setopt ferret-kmods.enabled=0 && \
    dnf config-manager setopt ferret-pkgs.enabled=0 && \
    rm -f /etc/yum.repos.d/fedora-multimedia.repo && \
    rm -f /etc/yum.repos.d/fedora-cdrtools.repo && \
    rm -f /etc/yum.repos.d/ferret-kmods.repo && \
    rm -f /etc/yum.repos.d/ferret-pkgs.repo && \
    dnf5 autoremove -y && \
    dnf5 clean packages && \
    dnf5 clean all

# ── Directory fixes ──────────────────────────────────────────
# Replace /opt with a symlink into /var so it stays writable, and
# ensure other runtime-required directories exist with correct perms.
RUN rm -rf /opt && ln -s /var/opt /opt && \
    mkdir -p /var/roothome && \
    mkdir -p /var/tmp && \
    chmod -R 1777 /var/tmp

# ── OS release metadata ─────────────────────────────────────────
RUN sed -i 's/^NAME=.*/NAME="MinkOS"/' /usr/lib/os-release && \
    sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="MinkOS Linux"/' /usr/lib/os-release

# ── System files ─────────────────────────────────────────────
# system_files/ is split per flavor (mini, essentials, dx, gx, vx, ai). Layer the
# matching subfolders onto the rootfs using the SAME selection logic as
# the package-install steps above:
#   mini        -> ALL variants
#   essentials  -> all variants EXCEPT *-mx / *-mx-nvidia
#   dx          -> *-dx / *-vx / *-ax and their -nvidia variants
#   gx          -> *-gx / *-gx-nvidia variants only
#   vx          -> *-vx / *-ax and their -nvidia variants (layered on top of dx)
#   ai          -> *-ai / *-ax and their -nvidia variants (ax = vx + ai)
# `cp -a src/. /` merges directory contents onto root without clobbering
# the whole tree. Git keeps no read-only modes and sudo ignores a sudoers
# drop-in others can read, so the drop-ins are made 0440 and visudo fails the
# build on any rule sudo would reject.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    cp -a /ctx/system_files/mx/. / && \
    case "${IMAGE_NAME}" in \
        *-mx|*-mx-nvidia) : ;; \
        *) cp -a /ctx/system_files/essentials/. / ;; \
    esac && \
    case "${IMAGE_NAME}" in \
        *-dx|*-dx-*|*-vx|*-vx-*|*-ax|*-ax-*) cp -a /ctx/system_files/dx/. / ;; \
        *) : ;; \
    esac && \
    case "${IMAGE_NAME}" in \
        *-gx|*-gx-*) cp -a /ctx/system_files/gx/. / ;; \
        *) : ;; \
    esac && \
    case "${IMAGE_NAME}" in \
        *-vx|*-vx-*|*-ax|*-ax-*) cp -a /ctx/system_files/vx/. / ;; \
        *) : ;; \
    esac && \
    case "${IMAGE_NAME}" in \
        *-ai|*-ai-*|*-ax|*-ax-*) cp -a /ctx/system_files/ai/. / ;; \
        *) : ;; \
    esac && \
    chmod 0440 /etc/sudoers.d/* && \
    visudo -c -q

# ── Setup Zsh shell config sourcing ───────────────────────────
RUN test -f /etc/zshrc && \
    echo '[[ -r /usr/share/ferret-shell/ferret.zsh ]] && source /usr/share/ferret-shell/ferret.zsh' >> /etc/zshrc

# ── Disable broken/unwanted services ──────────────────────────
RUN systemctl disable flatpak-add-fedora-repos.service && \
    systemctl disable bootc-fetch-apply-updates.timer && \
    systemctl disable rpm-ostree-countme.service && \
    systemctl disable rpm-ostree-countme.timer && \
    systemctl mask flatpak-add-fedora-repos.service && \
    systemctl mask bootc-fetch-apply-updates.timer && \
    systemctl mask systemd-remount-fs.service && \
    systemctl mask rpm-ostree-countme.service && \
    systemctl mask rpm-ostree-countme.timer

# ── Enable Ferret/MinkOS services ─────────────────────────────
RUN systemctl enable ferret-libvirt-fix.service || true && \
    systemctl enable ferret-hostname.service && \
    systemctl enable ferret-flatpak.service && \
    systemctl enable ferret-groups.service && \
    systemctl enable ferret-groups.path && \
    systemctl enable ferret-rfkill.service

# ── Rootless docker + rootless nerdctl (*-dx / *-vx / *-ax variants only) ──
# Per-user daemons (system_files/dx/usr/lib/systemd/user/), started at login
# for every human user. Rootful docker/containerd are enabled in dx-setup.sh.
# BuildKit backs `nerdctl build`: socket-activated for rootful, and a user
# unit inside each user's rootless containerd for rootless.
RUN case "${IMAGE_NAME}" in \
        *-dx|*-dx-*|*-vx|*-vx-*|*-ax|*-ax-*) \
            systemctl enable buildkit.socket && \
            systemctl --global enable docker.service containerd.service buildkit.service ;; \
        *) : ;; \
    esac

# ── Shell defaults & Plymouth theme cleanup ───────────────────
RUN sed -i 's|^SHELL=.*|SHELL=/usr/bin/zsh|' /etc/default/useradd && \
    rm -rf /usr/share/plymouth/themes/charge && \
    rm -rf /usr/share/plymouth/themes/details && \
    rm -rf /usr/share/plymouth/themes/spinner && \
    rm -rf /usr/share/plymouth/themes/text && \
    rm -rf /usr/share/plymouth/themes/tribar

# Set Plymouth theme
RUN plymouth-set-default-theme zomac

# ── Remove unwanted desktop entries ───────────────────────────
RUN rm -rf /usr/share/applications/input-remapper-gtk.desktop && \
    rm -rf /usr/share/applications/envy24control.desktop && \
    rm -rf /usr/share/applications/hdajackretask.desktop && \
    rm -rf /usr/share/applications/hwmixvolume.desktop && \
    rm -rf /usr/share/applications/hdspmixer.desktop && \
    rm -rf /usr/share/applications/echomixer.desktop && \
    rm -rf /usr/share/applications/hdspconf.desktop && \
    rm -rf /usr/share/applications/btop.desktop && \
    rm -rf /usr/share/applications/nvim.desktop && \
    rm -rf /usr/share/applications/yazi.desktop

# ── Groups and system users, made at build time ────────────────
# groups.sh creates every group and user that system_files' ferret-*.conf
# (and the packages) declare in sysusers.d, in the image's /etc/group and
# /etc/passwd, and fails on conflicting declarations. The sysusers.d files
# stay as the backup: systemd-sysusers re-creates anything missing at every
# boot, which keeps the groups on machines whose /etc/group changed locally.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    bash /ctx/groups.sh

# ── Verify the image ────────────────────────────────────────────
# Fails the build on a missing group or system user, a service not enabled,
# a missing command, an AI backend library that doesn't resolve, or a
# system_files overlay that wasn't applied.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    bash /ctx/verify-image.sh /ctx

# ── Installed package count ──────────────────────────────────
# Just a quick sanity check/log of how many packages ended up
# in the image — no version locking applied.
RUN echo "📦 Total installed packages: $(rpm -qa | wc -l)"

# ── InitRAMFS build (ALL image variants) ───────────────────────
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    bash /ctx/initramfs.sh

# ── Image Cleanup (for Bootc compatibility) ──────────────────
RUN find /var/* -maxdepth 0 -type d ! -name cache ! -name log -exec rm -rf {} \; && \
    find /var/cache/* -maxdepth 0 -type d ! -name libdnf5 -exec rm -rf {} \; && \
    rm -rf /boot && mkdir -p /boot && \
    rm -rf /usr/etc

# ── Linting ──────────────────────────────────────────────────
# Verify final image and contents are correct.
RUN bootc container lint