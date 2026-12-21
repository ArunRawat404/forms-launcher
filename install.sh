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

temurin_hint() {
    info "Your distribution does not package Java 8. Install Eclipse Temurin 8"
    info "(a free OpenJDK 8 build) from https://adoptium.net/installation/linux/"
    info "then run ./install.sh again."
}

install_java8() {
    step "Java 8"
    if have_java8; then
        info "already installed"
        return
    fi

    case $1 in
        debian)
            if ! grep -q '^ *Candidate: [^(]' < <(apt-cache policy openjdk-8-jre 2>/dev/null); then
                temurin_hint
                return 1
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
                temurin_hint
                return 1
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

# Prints the download URL of the newest OpenWebStart package with the given
# extension (deb or rpm).
ows_package_url() {
    command -v curl >/dev/null || die "curl is required to download OpenWebStart"
    curl -fsSL "$OWS_RELEASES" |
        grep -o '"browser_download_url": *"[^"]*_linux_[^"]*\.'"$1"'"' |
        head -n 1 | sed 's/.*"\(https[^"]*\)"$/\1/'
}

install_ows_package() {
    local ext=$1 url tmp
    url=$(ows_package_url "$ext")
    [[ -n $url ]] || die "could not find an OpenWebStart .$ext package at $OWS_RELEASES"
    confirm "Download and install ${url##*/}?" || return 1

    tmp=$(mktemp -d)
    # apt reads local packages as an unprivileged user, so the directory must be world-readable.
    chmod 755 "$tmp"
    local pkg=$tmp/${url##*/} status=0
    info "downloading $url"
    if curl -fL --progress-bar -o "$pkg" "$url"; then
        chmod 644 "$pkg"
        case $ext in
            deb) as_root apt-get install -y "$pkg" || status=$? ;;
            rpm) as_root dnf install -y "$pkg" || status=$? ;;
        esac
    else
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
        debian) install_ows_package deb ;;
        fedora) install_ows_package rpm ;;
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
            info "Install openwebstart-bin from the AUR, e.g. 'yay -S openwebstart-bin',"
            info "then run ./install.sh again."
            return 1
            ;;
        *)
            info "Unknown distribution. Install OpenWebStart from"
            info "https://openwebstart.com/ into $OWS_DIR, then run ./install.sh --no-deps"
            return 1
            ;;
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
