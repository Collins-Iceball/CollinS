#!/bin/bash
# collins-apt.sh - the CollinS update repository. Run as your normal user (NOT with sudo).
#
#   bash tools/collins-apt.sh init               make the signing key and the repository (once)
#   bash tools/collins-apt.sh publish [x.deb..]  sign and upload it, with any new packages
#   bash tools/collins-apt.sh enable             after GitHub Pages is on: point CollinS at it
#
# The private key stays in ~/.gnupg on this computer. Never put it in a repository or a chat.
set -euo pipefail

KEYNAME="CollinS Archive Signing Key"
BASE=${COLLINS_APT_DIR:-$HOME/Me/Software/CollinS/apt-repo}      # outside the source folder
PUB=$BASE/public                                                  # only this folder is uploaded
REMOTE=${COLLINS_APT_REMOTE:-git@github.com:Collins-Iceball/collins-apt.git}
URL=${COLLINS_APT_URL:-https://collins-iceball.github.io/collins-apt}
SRC=$(cd "$(dirname "$0")/.." && pwd)

die() { echo "STOP: $*" >&2; exit 1; }
[ "$(id -u)" != 0 ] || die "run it without sudo, so the key belongs to you"
[ -f "$SRC/tools/iso/build.sh" ] || die "keep this script in your source folder's tools/ directory"
GPG_TTY=$(tty 2>/dev/null || true); export GPG_TTY

fingerprint() {
    gpg --batch --with-colons --list-secret-keys "=$KEYNAME" 2>/dev/null |
        awk -F: '/^fpr/ { print $10; exit }'
}

publish() {
    [ -f "$BASE/conf/distributions" ] || die "run 'init' first"
    for deb in "$@"; do
        [ -f "$deb" ] || die "no such package: $deb"
        reprepro -b "$BASE" --outdir "$PUB" includedeb stable "$deb"
    done
    reprepro -b "$BASE" --outdir "$PUB" export stable
    gpg --batch --yes --armor --export "$(fingerprint)" > "$PUB/collins-key.asc"
    touch "$PUB/.nojekyll"
    git -C "$PUB" add -A
    git -C "$PUB" diff --cached --quiet || git -C "$PUB" commit -qm "Update the CollinS repository"
    git -C "$PUB" push -q origin HEAD:main
    echo "Uploaded to $REMOTE"
}

case "${1:-}" in
init)
    if ! command -v reprepro >/dev/null || ! command -v gpg >/dev/null; then
        sudo apt-get install -y reprepro gnupg
    fi
    if [ -z "$(fingerprint)" ]; then
        echo "== creating your signing key: choose a strong passphrase and write it down"
        gpg --quick-generate-key "$KEYNAME" rsa4096 sign 5y
    fi
    FPR=$(fingerprint); [ -n "$FPR" ] || die "no signing key was created"

    BACKUP=$HOME/collins-signing-key-backup.asc
    if [ ! -f "$BACKUP" ]; then
        (umask 077; gpg --armor --export-secret-keys "$FPR" > "$BACKUP")
    fi

    mkdir -p "$BASE/conf" "$PUB"
    cat > "$BASE/conf/distributions" <<CONF
Origin: CollinS
Label: CollinS
Suite: stable
Codename: stable
Architectures: amd64
Components: main
Description: CollinS updates for Debian 13 (trixie)
DebIndices: Packages Release . .gz .xz
SignWith: $FPR
CONF
    if [ ! -d "$PUB/.git" ]; then
        git -C "$PUB" init -q -b main
        git -C "$PUB" remote add origin "$REMOTE"
    fi

    # the PUBLIC key goes into the OS (file names kept: the build already installs them)
    gpg --batch --yes --export "$FPR" > "$SRC/packaging/keys/lordos-archive-keyring.gpg"
    gpg --batch --yes --armor --export "$FPR" > "$SRC/packaging/keys/lordos-archive-keyring.asc"

    publish
    echo
    echo "Key fingerprint: $FPR"
    echo "PRIVATE KEY BACKUP: $BACKUP  -> move it to a USB stick you keep offline"
    echo "Next: turn on GitHub Pages for collins-apt, then run: bash tools/collins-apt.sh enable"
    ;;
publish)
    shift
    publish "$@"
    ;;
enable)
    t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
    curl -fsSL "$URL/dists/stable/InRelease" -o "$t/InRelease" ||
        die "$URL is not live yet (GitHub Pages can take a few minutes)"
    GNUPGHOME=$t gpg --batch -q --import "$SRC/packaging/keys/lordos-archive-keyring.gpg" 2>/dev/null
    GNUPGHOME=$t gpg --batch -q --verify "$t/InRelease" 2>/dev/null ||
        die "the published repository is not signed with the key in your source"
    cat > "$SRC/packaging/apt/lordos.sources" <<SOURCES
# CollinS updates. CollinS Store -> Updates and apt both read this file.
# Debian's own updates come from Debian's sources, as before.
Enabled: yes
Types: deb
URIs: $URL
Suites: stable
Components: main
Architectures: amd64
Signed-By: /usr/share/keyrings/lordos-archive-keyring.gpg
SOURCES
    echo "CollinS now points at $URL. Commit this change, then build the ISO."
    ;;
*)
    sed -n '2,8p' "$0"; exit 2 ;;
esac
