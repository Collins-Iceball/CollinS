#!/bin/bash
# build-branding-deb.sh - builds collins-branding_<version>_all.deb, the small CollinS settings update:
#   - the CollinS website in /usr/lib/os-release (HOME_URL)
#   - /etc/apt/preferences.d/collins-web.pref: lets the Store install CollinS's web engine (lordos-web and
#     its WebKit libraries) from lordos.org; every other LordOS OS package stays blocked
# Safe to install twice.
#
#   bash tools/build-branding-deb.sh [version] [output folder]
#   bash tools/collins-apt.sh publish collins-branding_<version>_all.deb
set -euo pipefail

VERSION=${1:-1.3.0}
OUT=${2:-.}
URL="https://collins-os.netlify.app/"
PKG=collins-branding

t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
mkdir -p "$t/$PKG/DEBIAN" "$t/$PKG/etc/apt/preferences.d"

cat > "$t/$PKG/DEBIAN/control" <<CONTROL
Package: $PKG
Version: $VERSION
Architecture: all
Maintainer: CollinS <noreply@collins-os.netlify.app>
Section: misc
Priority: optional
Depends: collins-osdrive (>= 1.0.0)
Homepage: $URL
Description: CollinS branding and app source settings
 Adds the CollinS website address to the system's os-release file and lets
 the CollinS Store install the web engine used by web apps.
CONTROL

# explicit package names beat the "block everything from lordos.org" rule in collins-apps.pref, in any file order
cat > "$t/$PKG/etc/apt/preferences.d/collins-web.pref" <<'PREF'
Explanation: the web engine for CollinS web apps comes from LordOS's repository; the OS packages stay blocked
Package: lordos-web libwpewebkit-2.0-1 librice0
Pin: origin lordos.org
Pin-Priority: 500
PREF
chmod 0644 "$t/$PKG/etc/apt/preferences.d/collins-web.pref"

cat > "$t/$PKG/DEBIAN/postinst" <<POSTINST
#!/bin/sh
set -e
f=/usr/lib/os-release
case "\$1" in
configure)
    if [ -f "\$f" ]; then
        if grep -q '^HOME_URL=' "\$f"; then
            sed -i 's|^HOME_URL=.*|HOME_URL="$URL"|' "\$f"
        else
            [ -z "\$(tail -c1 "\$f")" ] || echo >> "\$f"
            echo 'HOME_URL="$URL"' >> "\$f"
        fi
    fi
    ;;
esac
exit 0
POSTINST
chmod 0755 "$t/$PKG/DEBIAN/postinst"

mkdir -p "$OUT"
dpkg-deb --root-owner-group -Zxz -b "$t/$PKG" "$OUT/${PKG}_${VERSION}_all.deb" >/dev/null
echo "Built $OUT/${PKG}_${VERSION}_all.deb"
