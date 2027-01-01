#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:-0.1.0}"
BUNDLE_DIR="${2:-build/linux/x64/release/bundle}"
OUT_DIR="${3:-release}"
APPDIR="build/AppDir"

if [ ! -d "${BUNDLE_DIR}" ]; then
  echo "Bundle directory not found: ${BUNDLE_DIR}" >&2
  exit 1
fi

rm -rf "${APPDIR}"
mkdir -p "${APPDIR}/usr/bin" "${APPDIR}/usr/share/applications" "${APPDIR}/usr/share/icons/hicolor/512x512/apps" "${OUT_DIR}"

cp -a "${BUNDLE_DIR}/." "${APPDIR}/usr/bin/"
cp "assets/icons/gitstore_icon.png" "${APPDIR}/gitstore.png"
cp "assets/icons/gitstore_icon.png" "${APPDIR}/usr/share/icons/hicolor/512x512/apps/gitstore.png"

cat > "${APPDIR}/gitstore.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Gitstore
Comment=Browse, install, verify, and update apps from self-hosted Gitea servers
Exec=gitstore
Icon=gitstore
Terminal=false
Categories=Utility;System;
EOF
cp "${APPDIR}/gitstore.desktop" "${APPDIR}/usr/share/applications/gitstore.desktop"

cat > "${APPDIR}/AppRun" <<'EOF'
#!/usr/bin/env bash
HERE="$(dirname "$(readlink -f "${0}")")"
export LD_LIBRARY_PATH="${HERE}/usr/bin/lib:${LD_LIBRARY_PATH:-}"
exec "${HERE}/usr/bin/gitstore" "$@"
EOF
chmod +x "${APPDIR}/AppRun" "${APPDIR}/usr/bin/gitstore"

CI_CACHE="/opt/ci-cache"
if [ ! -d "${CI_CACHE}" ] || [ ! -w "${CI_CACHE}" ]; then
  CI_CACHE="${HOME}/.cache/gitstore-ci"
fi
mkdir -p "${CI_CACHE}/tools"
APPIMAGETOOL="${CI_CACHE}/tools/appimagetool-x86_64.AppImage"
if [ ! -x "${APPIMAGETOOL}" ]; then
  echo "Downloading appimagetool..."
  curl -fsSL -o "${APPIMAGETOOL}" \
    "https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage"
  chmod +x "${APPIMAGETOOL}"
fi

OUT_APPIMAGE="${OUT_DIR}/Gitstore-${VERSION}-linux-x86_64.AppImage"
ARCH=x86_64 APPIMAGE_EXTRACT_AND_RUN=1 "${APPIMAGETOOL}" --no-appstream "${APPDIR}" "${OUT_APPIMAGE}"
chmod +x "${OUT_APPIMAGE}"
echo "Packaged ${OUT_APPIMAGE}"
