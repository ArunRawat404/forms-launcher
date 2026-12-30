#!/usr/bin/env bash
#
# Remove forms-launcher for the current user. Java 8 and OpenWebStart are left
# installed because other programs may use them.
#
# Copyright (c) 2026 Arun Rawat and Sachin Aralapura
# SPDX-License-Identifier: MIT

set -euo pipefail

PREFIX=${PREFIX:-$HOME/.local}
PURGE=no

usage() {
    cat <<EOF
Usage: ./uninstall.sh [--prefix DIR] [--purge]

  --prefix DIR   the prefix used for install.sh (default: ~/.local)
  --purge        also delete the config file and logs
EOF
}

while [[ $# -gt 0 ]]; do
    case $1 in
        --prefix)
            [[ $# -ge 2 ]] || { usage >&2; exit 1; }
            PREFIX=$2
            shift
            ;;
        --purge) PURGE=yes ;;
        -h | --help) usage; exit 0 ;;
        *) usage >&2; exit 1 ;;
    esac
    shift
done

config_dir=${XDG_CONFIG_HOME:-$HOME/.config}/forms-launcher
state_dir=${XDG_STATE_HOME:-$HOME/.local/state}/forms-launcher
apps=${XDG_DATA_HOME:-$HOME/.local/share}/applications
mimeapps=${XDG_CONFIG_HOME:-$HOME/.config}/mimeapps.list

mime=${XDG_DATA_HOME:-$HOME/.local/share}/mime

rm -f -- "$PREFIX/bin/forms-launcher" "$apps/forms-launcher.desktop" "$mime/packages/forms-launcher.xml"
command -v update-desktop-database >/dev/null && update-desktop-database "$apps" 2>/dev/null || true
if [[ -d $mime ]] && command -v update-mime-database >/dev/null; then
    update-mime-database "$mime"
fi

# Drop our entry from the user's default-application list.
if [[ -f $mimeapps ]]; then
    sed -i '/^application\/x-java-jnlp-file=forms-launcher\.desktop;\?$/d' "$mimeapps"
fi

if [[ $PURGE == yes ]]; then
    rm -rf -- "$config_dir" "$state_dir"
    echo "Removed forms-launcher, its config and logs."
else
    echo "Removed forms-launcher. Config kept in $config_dir (use --purge to delete it)."
fi
echo "Java 8 and OpenWebStart were not removed; uninstall them with your package manager if unused."
if [[ -f /opt/OpenWebStart/openwebstart.jar ]] && ! command -v dpkg >/dev/null && ! pacman -Qq openwebstart-bin >/dev/null 2>&1; then
    echo "OpenWebStart was unpacked by install.sh; remove it with: sudo rm -r /opt/OpenWebStart"
fi
for repo in /etc/apt/sources.list.d/adoptium.list /etc/yum.repos.d/adoptium.repo; do
    if [[ -f $repo ]]; then
        echo "The Adoptium package repository is still enabled; remove it with: sudo rm $repo"
    fi
done
