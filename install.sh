#!/usr/bin/env bash
#
# Install forms-launcher for the current user, plus Java 8 and OpenWebStart
# from the distribution's package manager.
#
# Copyright (c) 2026 Arun Rawat and Sachin Aralapura
# SPDX-License-Identifier: MIT

set -euo pipefail

SRC_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
readonly SRC_DIR
readonly OWS_RELEASES=https://api.github.com/repos/karakun/OpenWebStart/releases/latest
readonly ADOPTIUM=https://packages.adoptium.net/artifactory
readonly OWS_DIR=/opt/OpenWebStart
readonly DESKTOP_ID=forms-launcher.desktop
readonly JNLP_MIME=application/x-java-jnlp-file

PREFIX=${PREFIX:-$HOME/.local}
INSTALL_DEPS=yes
ASSUME_YES=no
INSTANCE=

usage() {
    cat <<EOF
Usage: ./install.sh [options]

Installs forms-launcher into PREFIX/bin (default: ~/.local/bin), registers it
as the handler for Forms downloads, creates a config file and, unless told
otherwise, installs Java 8 and OpenWebStart with your package manager.

Options:
  --instance NAME=URL   add an EBS instance to the config, e.g.
                        --instance prod=https://ebs.example.com:8000/
  --prefix DIR          install under DIR instead of ~/.local
  --no-deps             do not install Java 8 or OpenWebStart
  -y, --yes             do not ask before installing packages
  -h, --help            show this help
EOF
}

step() { printf '\n==> %s\n' "$*"; }
info() { printf '    %s\n' "$*"; }
die()  { printf 'install.sh: %s\n' "$*" >&2; exit 1; }

confirm() {
    [[ $ASSUME_YES == yes ]] && return 0
    local reply
    read -rp "    $1 [Y/n] " reply
    [[ -z $reply || $reply == [yY]* ]]
}

as_root() {
    info "+ $*"
    if [[ $EUID -eq 0 ]]; then
        "$@"
    else
        sudo "$@"
    fi
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            --instance)
                [[ $# -ge 2 && $2 == ?*=?* ]] || die "--instance needs NAME=URL"
                INSTANCE=$2
                shift
                ;;
            --prefix)
                [[ $# -ge 2 ]] || die "--prefix needs a directory"
                PREFIX=$2
                shift
                ;;
            --no-deps) INSTALL_DEPS=no ;;
            -y | --yes) ASSUME_YES=yes ;;
            -h | --help)
                usage
                exit 0
                ;;
            *) die "unknown option: $1 (see --help)" ;;
        esac
        shift
    done
}

# Prints debian, arch, fedora or unknown.
distro_family() {
    local ids='' word
    if [[ -r /etc/os-release ]]; then
        # shellcheck source=/dev/null
        ids=$(. /etc/os-release && printf '%s %s' "${ID:-}" "${ID_LIKE:-}")
    fi
    for word in $ids; do
        case $word in
            debian | ubuntu) echo debian; return ;;
            arch) echo arch; return ;;
            fedora | rhel | centos) echo fedora; return ;;
        esac
    done
    echo unknown
}

have_java8() {
    local java version
    for java in /usr/lib/jvm/*8*/jre/bin/java /usr/lib/jvm/*8*/bin/java; do
        [[ -x $java ]] || continue
        version=$("$java" -version 2>&1 | head -n 1)
        [[ $version == *'"1.8'* ]] && return 0
    done
    return 1
}

apt_has() {
    grep -q '^ *Candidate: [^(]' < <(apt-cache policy "$1" 2>/dev/null)
}

temurin_hint() {
    info "To install it yourself, follow https://adoptium.net/installation/linux/"
    info "(the package is temurin-8-jre), then run ./install.sh again."
}

# Some distributions no longer package Java 8. Offer Eclipse Temurin 8, a free
# OpenJDK 8 build, from the package repository of its maintainers, Adoptium.
install_temurin() {
    local family=$1 url release
    info "Your distribution does not package Java 8, which Forms needs."
    case $family in
        debian)
            # shellcheck source=/dev/null
            release=$(. /etc/os-release && printf '%s' "${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}")
            url=$ADOPTIUM/deb/dists/$release/Release
            ;;
        fedora)
            # shellcheck source=/dev/null
            release=$(. /etc/os-release && printf '%s/%s' "$ID" "$VERSION_ID")
            url=$ADOPTIUM/rpm/$release/$(uname -m)/repodata/repomd.xml
            ;;
    esac
    if ! curl -fsSL -o /dev/null "$url"; then
        info "Eclipse Temurin 8 is not available for this release, or could not be reached."
        temurin_hint
        return 1
    fi
    if ! confirm "Add the Adoptium package repository and install Eclipse Temurin 8?"; then
        temurin_hint
        return 1
    fi

    local tmp status=0
    tmp=$(mktemp -d)
    "install_temurin_$family" "$tmp" "$release" || status=$?
    rm -rf -- "$tmp"
    [[ $status -eq 0 ]] || temurin_hint
    return "$status"
}

install_temurin_debian() {
    local tmp=$1 codename=$2 key=/etc/apt/keyrings/adoptium.asc
    if apt_has temurin-8-jre; then
        as_root apt-get install -y temurin-8-jre
        return
    fi
    curl -fsSL -o "$tmp/adoptium.asc" "$ADOPTIUM/api/gpg/key/public" || return 1
    printf 'deb [signed-by=%s] %s/deb %s main\n' "$key" "$ADOPTIUM" "$codename" >"$tmp/adoptium.list"
    as_root install -Dm644 "$tmp/adoptium.asc" "$key" &&
        as_root install -Dm644 "$tmp/adoptium.list" /etc/apt/sources.list.d/adoptium.list &&
        as_root apt-get update &&
        as_root apt-get install -y temurin-8-jre
}

install_temurin_fedora() {
    local tmp=$1 id=${2%%/*}
    # dnf expands $releasever and $basearch, so the repository survives upgrades.
    cat >"$tmp/adoptium.repo" <<EOF
[Adoptium]
name=Adoptium
baseurl=$ADOPTIUM/rpm/$id/\$releasever/\$basearch
enabled=1
gpgcheck=1
gpgkey=$ADOPTIUM/api/gpg/key/public
skip_if_unavailable=1
EOF
    as_root install -Dm644 "$tmp/adoptium.repo" /etc/yum.repos.d/adoptium.repo &&
        as_root dnf install -y temurin-8-jre
}

install_java8() {
    step "Java 8"
    if have_java8; then
        info "already installed"
        return
    fi

    case $1 in
        debian)
            if ! apt_has openjdk-8-jre; then
                install_temurin "$1"
                return
            fi
            confirm "Install openjdk-8-jre with apt?" || return 1
            as_root apt-get install -y openjdk-8-jre
            ;;
        arch)
            confirm "Install jre8-openjdk with pacman?" || return 1
            as_root pacman -S --needed --noconfirm jre8-openjdk
            ;;
        fedora)
            if ! dnf -q list --available java-1.8.0-openjdk >/dev/null 2>&1 &&
                ! rpm -q java-1.8.0-openjdk >/dev/null 2>&1; then
                install_temurin "$1"
                return
            fi
            confirm "Install java-1.8.0-openjdk with dnf?" || return 1
            as_root dnf install -y java-1.8.0-openjdk
            ;;
        *)
            info "Unknown distribution. Install an OpenJDK 8 runtime yourself,"
            info "then run ./install.sh --no-deps"
            return 1
            ;;
    esac
}

# Prints the download URL of the newest OpenWebStart .deb. It is the only
# Linux package OpenWebStart publishes.
ows_deb_url() {
    curl -fsSL "$OWS_RELEASES" |
        grep -o '"browser_download_url": *"[^"]*_linux_[^"]*\.deb"' |
        head -n 1 | sed 's/.*"\(https[^"]*\)"$/\1/'
}

# Download the OpenWebStart .deb into a new temporary directory and print its path.
download_ows_deb() {
    local url tmp
    url=$(ows_deb_url)
    if [[ -z $url ]]; then
        info "could not find an OpenWebStart package at $OWS_RELEASES" >&2
        return 1
    fi
    tmp=$(mktemp -d)
    # apt reads local packages as an unprivileged user, so the directory must be world-readable.
    chmod 755 "$tmp"
    info "downloading $url" >&2
    if ! curl -fL --progress-bar -o "$tmp/${url##*/}" "$url"; then
        rm -rf -- "$tmp"
        return 1
    fi
    chmod 644 "$tmp/${url##*/}"
    printf '%s\n' "$tmp/${url##*/}"
}

install_ows_with_apt() {
    confirm "Download and install the OpenWebStart package with apt?" || return 1
    local pkg status=0
    pkg=$(download_ows_deb) || return 1
    as_root apt-get install -y "$pkg" || status=$?
    rm -rf -- "$(dirname -- "$pkg")"
    return "$status"
}

# Elsewhere, unpack the .deb into OWS_DIR. forms-launcher only uses the
# OpenWebStart engine, not the menu entries the package's own script creates.
install_ows_from_deb() {
    local family=$1
    if ! command -v bsdtar >/dev/null && ! command -v ar >/dev/null; then
        case $family in
            fedora)
                confirm "Install binutils with dnf to unpack OpenWebStart?" || return 1
                as_root dnf install -y binutils
                ;;
            arch)
                confirm "Install binutils with pacman to unpack OpenWebStart?" || return 1
                as_root pacman -S --needed --noconfirm binutils
                ;;
            *)
                info "Install bsdtar or binutils (for 'ar'), then run ./install.sh again."
                return 1
                ;;
        esac
    fi
    confirm "Download OpenWebStart and unpack it into $OWS_DIR?" || return 1

    local pkg tmp status=0
    pkg=$(download_ows_deb) || return 1
    tmp=$(dirname -- "$pkg")
    if command -v bsdtar >/dev/null; then
        bsdtar -xf "$pkg" -C "$tmp" || status=1
    else
        (cd -- "$tmp" && ar x "$pkg") || status=1
    fi
    local data
    data=$(find "$tmp" -maxdepth 1 -name 'data.tar*' | head -n 1)
    if [[ $status -eq 0 && -n $data ]] && tar -xf "$data" -C "$tmp" && [[ -f $tmp/opt/OpenWebStart/openwebstart.jar ]]; then
        as_root mkdir -p "$OWS_DIR"
        as_root cp -a "$tmp/opt/OpenWebStart/." "$OWS_DIR/" || status=1
    else
        info "could not unpack ${pkg##*/}"
        status=1
    fi
    rm -rf -- "$tmp"
    return "$status"
}

install_openwebstart() {
    step "OpenWebStart"
    if [[ -f $OWS_DIR/openwebstart.jar ]]; then
        info "already installed"
        return
    fi

    case $1 in
        debian) install_ows_with_apt ;;
        arch)
            local helper
            for helper in paru yay; do
                if command -v "$helper" >/dev/null; then
                    confirm "Install openwebstart-bin from the AUR with $helper?" || return 1
                    info "+ $helper -S --needed openwebstart-bin"
                    "$helper" -S --needed openwebstart-bin
                    return
                fi
            done
            install_ows_from_deb arch
            ;;
        *) install_ows_from_deb "$1" ;;
    esac
}

install_launcher() {
    step "forms-launcher"
    install -Dm755 "$SRC_DIR/bin/forms-launcher" "$PREFIX/bin/forms-launcher"
    info "installed $PREFIX/bin/forms-launcher"

    local apps=${XDG_DATA_HOME:-$HOME/.local/share}/applications
    mkdir -p "$apps"
    # Quote the path only when it needs it: xdg-mime's own Exec parser does not
    # strip quotes, and treats a quoted path as a missing program.
    local exec=$PREFIX/bin/forms-launcher
    [[ $exec == *[[:space:]]* ]] && exec="\"$exec\""
    sed "s|@EXEC@|$exec|" "$SRC_DIR/share/$DESKTOP_ID.in" >"$apps/$DESKTOP_ID"
    command -v update-desktop-database >/dev/null && update-desktop-database "$apps" 2>/dev/null || true

    # Real EBS downloads start with a long comment header, so they are detected
    # as plain XML. Teach the desktop to recognise them by file name.
    local mime=${XDG_DATA_HOME:-$HOME/.local/share}/mime
    install -Dm644 "$SRC_DIR/share/forms-launcher-mime.xml" "$mime/packages/forms-launcher.xml"
    if command -v update-mime-database >/dev/null; then
        update-mime-database "$mime"
    else
        info "update-mime-database not found; install shared-mime-info so frmservlet files are recognised"
    fi

    if ! command -v xdg-mime >/dev/null; then
        info "xdg-mime not found; set forms-launcher as the handler for $JNLP_MIME manually"
        return
    fi
    xdg-mime default "$DESKTOP_ID" "$JNLP_MIME"
    local handler
    handler=$(xdg-mime query default "$JNLP_MIME" 2>/dev/null || true)
    if [[ $handler == "$DESKTOP_ID" ]]; then
        info "Forms downloads ($JNLP_MIME) now open with forms-launcher"
    else
        info "warning: Forms downloads still open with '${handler:-nothing}'."
        info "Choose 'Forms Launcher' in your file manager's 'Open With' for a frmservlet file."
    fi
}

install_config() {
    step "Configuration"
    local dir=${XDG_CONFIG_HOME:-$HOME/.config}/forms-launcher
    local file=$dir/config

    if [[ -f $file ]]; then
        info "keeping existing $file"
    else
        install -Dm644 "$SRC_DIR/config.example" "$file"
        info "created $file"
    fi

    if [[ -z $INSTANCE && -t 0 && $ASSUME_YES != yes ]] && ! grep -q '^FL_INSTANCES=' "$file"; then
        local url
        read -rp "    EBS login URL (e.g. https://ebs.example.com:8000/), blank to skip: " url
        [[ -n $url ]] && INSTANCE=prod=$url
    fi

    if [[ -n $INSTANCE ]]; then
        if grep -q '^FL_INSTANCES=' "$file"; then
            info "FL_INSTANCES is already set in $file; edit it to add $INSTANCE"
        else
            printf '\nFL_INSTANCES="%s"\n' "$INSTANCE" >>"$file"
            info "added instance ${INSTANCE%%=*}"
        fi
    elif ! grep -q '^FL_INSTANCES=' "$file"; then
        info "no instance configured yet: set FL_INSTANCES in $file"
    fi
}

main() {
    parse_args "$@"
    [[ $EUID -ne 0 ]] || die "run as your normal user; sudo is used only for packages"

    local family deps_ok=yes
    family=$(distro_family)
    printf 'forms-launcher installer (distribution family: %s)\n' "$family"

    if [[ $INSTALL_DEPS == yes ]]; then
        command -v curl >/dev/null || die "curl is required; install it with your package manager and run ./install.sh again"
        install_java8 "$family" || deps_ok=no
        install_openwebstart "$family" || deps_ok=no
    fi

    install_launcher
    install_config

    case :$PATH: in
        *:"$PREFIX/bin":*) ;;
        *) step "Note"; info "$PREFIX/bin is not in your PATH; add it to your shell profile" ;;
    esac

    step "Checking the installation"
    "$PREFIX/bin/forms-launcher" doctor || true

    if [[ $deps_ok == no ]]; then
        printf '\nSome dependencies are missing; see the messages above.\n'
        exit 1
    fi
    printf '\nDone. Run: forms-launcher\n'
}

main "$@"
