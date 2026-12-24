#!/bin/bash
set -euo pipefail

ROOT="$( cd "$( dirname "${BASH_SOURCE[0]}" )/.." >/dev/null 2>&1 && pwd )"
BUNDLE="$ROOT/build/linux/x64/release/bundle"
DIST="$ROOT/dist"
STAGING="$DIST/clavis-linux-x64"
FULL_VERSION="$(awk '$1 == "version:" {print $2; exit}' "$ROOT/pubspec.yaml")"
VERSION="${FULL_VERSION%%+*}"
if [[ ! "$FULL_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+$ ]] ||
   ! grep -Fq "set(FLUTTER_VERSION \"$FULL_VERSION\" " "$ROOT/linux/flutter/ephemeral/generated_config.cmake" ||
   [[ ! -x "$BUNDLE/clavis" || ! -f "$BUNDLE/lib/libapp.so" ]]; then
  echo "Missing or stale Linux bundle. Run python3 scripts/verify_linux.py" >&2
  exit 1
fi

echo "[+] Staging Linux package at $STAGING..."
rm -rf "$STAGING"
mkdir -p "$STAGING" "$DIST"

echo "[+] Copying application binaries and libraries..."
cp -r "$BUNDLE/clavis" "$BUNDLE/lib" "$BUNDLE/data" "$STAGING/"
chmod +x "$STAGING/clavis"

echo "[+] Copying application icon..."
cp "$ROOT/linux/runner/resources/clavis.png" "$STAGING/clavis.png"
mkdir -p "$STAGING/icons"
cp "$ROOT/linux/runner/resources"/clavis_*.png "$ROOT/linux/runner/resources/clavis.svg" "$STAGING/icons/"

echo "[+] Generating clavis.desktop..."
cat << 'EOF' > "$STAGING/clavis.desktop"
[Desktop Entry]
Name=Clavis
Comment=Fast, minimal, and secure desktop SSH, SFTP, and Tunnel manager
Exec=clavis %u
Icon=clavis
Terminal=false
Type=Application
Categories=Utility;Network;Development;
StartupNotify=true
StartupWMClass=clavis
EOF

echo "[+] Generating portable run.sh..."
cat << 'EOF' > "$STAGING/run.sh"
#!/bin/bash
DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null 2>&1 && pwd )"
if [ ! -d "$DIR/lib" ]; then
  if [ -d "$DIR/clavis-linux-x64/lib" ]; then
    DIR="$DIR/clavis-linux-x64"
  elif [ -d "$DIR/../clavis-linux-x64/lib" ]; then
    DIR="$( cd "$DIR/../clavis-linux-x64" >/dev/null 2>&1 && pwd )"
  fi
fi

# Auto-repair if files were extracted without subdirectories (flat extraction)
if [ ! -d "$DIR/lib" ] && [ -f "$DIR/libapp.so" ]; then
  echo "[!] Восстанавливаю структуру каталогов Clavis..."
  mkdir -p "$DIR/lib"
  mkdir -p "$DIR/data/flutter_assets/fonts"
  mkdir -p "$DIR/data/flutter_assets/shaders"
  mkdir -p "$DIR/data/flutter_assets/packages/cupertino_icons/assets"

  mv -f "$DIR"/lib*.so "$DIR/lib/" 2>/dev/null || true
  mv -f "$DIR/icudtl.dat" "$DIR/data/" 2>/dev/null || true
  mv -f "$DIR/MaterialIcons-Regular.otf" "$DIR/data/flutter_assets/fonts/" 2>/dev/null || true
  mv -f "$DIR/CupertinoIcons.ttf" "$DIR/data/flutter_assets/packages/cupertino_icons/assets/" 2>/dev/null || true
  mv -f "$DIR"/*.frag "$DIR/data/flutter_assets/shaders/" 2>/dev/null || true
  mv -f "$DIR"/AssetManifest.bin "$DIR"/FontManifest.json "$DIR"/NativeAssetsManifest.json "$DIR"/NOTICES.Z "$DIR"/version.json "$DIR/data/flutter_assets/" 2>/dev/null || true
fi

export LD_LIBRARY_PATH="$DIR/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
exec "$DIR/clavis" "$@"
EOF
chmod +x "$STAGING/run.sh"

echo "[+] Generating smart install.sh..."
cat << 'EOF' > "$STAGING/install.sh"
#!/bin/bash
set -e

DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null 2>&1 && pwd )"

echo "============================================="
echo "   Clavis SSH Manager - Linux Installer      "
echo "============================================="

SRC_DIR="$DIR"
if [ ! -d "$SRC_DIR/lib" ]; then
  if [ -d "$DIR/clavis-linux-x64/lib" ]; then
    SRC_DIR="$DIR/clavis-linux-x64"
  elif [ -d "$DIR/../clavis-linux-x64/lib" ]; then
    SRC_DIR="$( cd "$DIR/../clavis-linux-x64" >/dev/null 2>&1 && pwd )"
  fi
fi

# Auto-repair flat extraction (e.g. from Xarchiver / Thunar drag-and-drop)
if [ ! -d "$SRC_DIR/lib" ] && [ -f "$SRC_DIR/libapp.so" ]; then
  echo "[!] Обнаружена плоская распаковка архива. Автоматически восстанавливаю структуру папок..."
  mkdir -p "$SRC_DIR/lib"
  mkdir -p "$SRC_DIR/data/flutter_assets/fonts"
  mkdir -p "$SRC_DIR/data/flutter_assets/shaders"
  mkdir -p "$SRC_DIR/data/flutter_assets/packages/cupertino_icons/assets"

  mv -f "$SRC_DIR"/lib*.so "$SRC_DIR/lib/" 2>/dev/null || true
  mv -f "$SRC_DIR/icudtl.dat" "$SRC_DIR/data/" 2>/dev/null || true
  mv -f "$SRC_DIR/MaterialIcons-Regular.otf" "$SRC_DIR/data/flutter_assets/fonts/" 2>/dev/null || true
  mv -f "$SRC_DIR/CupertinoIcons.ttf" "$SRC_DIR/data/flutter_assets/packages/cupertino_icons/assets/" 2>/dev/null || true
  mv -f "$SRC_DIR"/*.frag "$SRC_DIR/data/flutter_assets/shaders/" 2>/dev/null || true
  mv -f "$SRC_DIR"/AssetManifest.bin "$SRC_DIR"/FontManifest.json "$SRC_DIR"/NativeAssetsManifest.json "$SRC_DIR"/NOTICES.Z "$SRC_DIR"/version.json "$SRC_DIR/data/flutter_assets/" 2>/dev/null || true
fi

if [ ! -d "$SRC_DIR/lib" ] || [ ! -d "$SRC_DIR/data" ] || [ ! -f "$SRC_DIR/clavis" ]; then
  echo "[-] Ошибка: Не найдены каталоги 'lib' и 'data' рядом с файлом clavis."
  echo "    Для работы Clavis нужны все файлы дистрибутива."
  echo "    Проверьте, что архив распакован полностью."
  echo "    Поиск производился в: $SRC_DIR"
  exit 1
fi

if [ "$EUID" -eq 0 ]; then
  INSTALL_DIR="/opt/clavis"
  BIN_DIR="/usr/local/bin"
  DESKTOP_DIR="/usr/share/applications"
  ICON_DIR="/usr/share/icons/hicolor/256x256/apps"
else
  INSTALL_DIR="$HOME/.local/share/clavis"
  BIN_DIR="$HOME/.local/bin"
  DESKTOP_DIR="$HOME/.local/share/applications"
  ICON_DIR="$HOME/.local/share/icons/hicolor/256x256/apps"
fi

mkdir -p "$INSTALL_DIR" "$BIN_DIR" "$DESKTOP_DIR" "$ICON_DIR"

echo "[1/3] Копирование файлов в $INSTALL_DIR..."
cp -r "$SRC_DIR/clavis" "$SRC_DIR/lib" "$SRC_DIR/data" "$INSTALL_DIR/"
chmod +x "$INSTALL_DIR/clavis"
ln -sf "$INSTALL_DIR/clavis" "$BIN_DIR/clavis"

echo "[2/3] Установка иконки приложения..."
if [ "$EUID" -eq 0 ]; then
  ICON_ROOT="/usr/share/icons/hicolor"
else
  ICON_ROOT="$HOME/.local/share/icons/hicolor"
fi
for sz in 16 24 32 48 64 128 256 512; do
  if [ -f "$SRC_DIR/icons/clavis_${sz}.png" ]; then
    mkdir -p "$ICON_ROOT/${sz}x${sz}/apps"
    cp "$SRC_DIR/icons/clavis_${sz}.png" "$ICON_ROOT/${sz}x${sz}/apps/clavis.png"
  fi
done
if [ -f "$SRC_DIR/icons/clavis.svg" ]; then
  mkdir -p "$ICON_ROOT/scalable/apps"
  cp "$SRC_DIR/icons/clavis.svg" "$ICON_ROOT/scalable/apps/clavis.svg"
fi
if [ -f "$SRC_DIR/clavis.png" ]; then
  cp "$SRC_DIR/clavis.png" "$INSTALL_DIR/clavis.png"
  mkdir -p "$ICON_DIR"
  cp "$SRC_DIR/clavis.png" "$ICON_DIR/clavis.png"
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -f -t "$ICON_ROOT" 2>/dev/null || true
fi

echo "[3/3] Регистрация ярлыка в меню..."
sed "s|Exec=clavis|Exec=$BIN_DIR/clavis|" "$SRC_DIR/clavis.desktop" > "$DESKTOP_DIR/clavis.desktop"
chmod +x "$DESKTOP_DIR/clavis.desktop"

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$DESKTOP_DIR" 2>/dev/null || true
fi

echo ""
echo "============================================="
echo "   Clavis успешно установлен!"
echo "   Запуск: введите 'clavis' или выберите в меню приложений"
echo "============================================="
EOF
chmod +x "$STAGING/install.sh"

echo "[+] Creating tar.gz and zip distribution archives..."
cd "$DIST"
tar --owner=0 --group=0 -czf "Clavis_v${VERSION}_linux_x64.tar.gz" clavis-linux-x64/
zip -rq -FS "Clavis_v${VERSION}_linux_x64.zip" clavis-linux-x64/

echo "[+] Building native Debian/Ubuntu .deb package..."
DEB_DIR=$(mktemp -d "${TMPDIR:-/tmp}/clavis-deb-XXXXXX")
RUN_HEADER=$(mktemp "${TMPDIR:-/tmp}/clavis-header-XXXXXX")
trap 'rm -rf "$DEB_DIR" "$RUN_HEADER"' EXIT
mkdir -p "$DEB_DIR/DEBIAN"
mkdir -p "$DEB_DIR/opt/clavis"
mkdir -p "$DEB_DIR/usr/bin"
mkdir -p "$DEB_DIR/usr/share/applications"
mkdir -p "$DEB_DIR/usr/share/icons/hicolor/256x256/apps"

chmod 0755 "$DEB_DIR" "$DEB_DIR/DEBIAN"

cat << EOF > "$DEB_DIR/DEBIAN/control"
Package: clavis
Version: $FULL_VERSION
Section: utils
Priority: optional
Architecture: amd64
Maintainer: Clavis <support@clavis.app>
Depends: libgtk-3-0 | libgtk-3-0t64, libsecret-1-0, openssh-client, util-linux, gnome-keyring | org.freedesktop.secrets
Description: Fast, minimal, and secure desktop SSH, SFTP, and Tunnel manager
 Clavis is a modern SSH terminal, SFTP client, and tunnel manager
 built with Flutter and Argon2id encrypted storage.
EOF

cp -r "$BUNDLE/clavis" "$BUNDLE/lib" "$BUNDLE/data" "$DEB_DIR/opt/clavis/"
chmod +x "$DEB_DIR/opt/clavis/clavis"
cp "$ROOT/linux/runner/resources/clavis.png" "$DEB_DIR/opt/clavis/clavis.png"
ln -sf /opt/clavis/clavis "$DEB_DIR/usr/bin/clavis"
for sz in 16 24 32 48 64 128 256 512; do
  mkdir -p "$DEB_DIR/usr/share/icons/hicolor/${sz}x${sz}/apps"
  cp "$ROOT/linux/runner/resources/clavis_${sz}.png" "$DEB_DIR/usr/share/icons/hicolor/${sz}x${sz}/apps/clavis.png"
done
mkdir -p "$DEB_DIR/usr/share/icons/hicolor/scalable/apps"
cp "$ROOT/linux/runner/resources/clavis.svg" "$DEB_DIR/usr/share/icons/hicolor/scalable/apps/clavis.svg"
sed "s|Exec=clavis|Exec=/opt/clavis/clavis|" "$STAGING/clavis.desktop" > "$DEB_DIR/usr/share/applications/clavis.desktop"
chmod +x "$DEB_DIR/usr/share/applications/clavis.desktop"

dpkg-deb --root-owner-group --build "$DEB_DIR" "$DIST/clavis_${VERSION}_amd64.deb"
rm -rf "$DEB_DIR"

echo "[+] Building single-file self-extracting installer (clavis-linux-installer.run)..."
RUN_INSTALLER="$DIST/clavis-linux-installer.run"
cat << 'EOF' > "$RUN_HEADER"
#!/bin/bash
set -e

echo "============================================="
echo "   Clavis SSH Manager - Linux Installer      "
echo "============================================="

TMP_DIR=$(mktemp -d /tmp/clavis-setup-XXXXXX)
trap 'rm -rf "$TMP_DIR"' EXIT

ARCHIVE_LINE=$(awk '/^__PAYLOAD_BELOW__/ {print NR + 1; exit 0; }' "$0")
tail -n +"$ARCHIVE_LINE" "$0" | tar -xz -C "$TMP_DIR"

if [ -d "$TMP_DIR/clavis-linux-x64" ]; then
  cd "$TMP_DIR/clavis-linux-x64"
else
  cd "$TMP_DIR"
fi

./install.sh "$@"
exit 0
__PAYLOAD_BELOW__
EOF

cat "$RUN_HEADER" "$DIST/Clavis_v${VERSION}_linux_x64.tar.gz" > "$RUN_INSTALLER"
chmod +x "$RUN_INSTALLER"
rm -f "$RUN_HEADER"

echo "============================================="
echo "       LINUX PACKAGING COMPLETE!             "
echo "============================================="
ls -lh Clavis_v"${VERSION}"_linux_x64.* "clavis_${VERSION}_amd64.deb"
sha256sum Clavis_v"${VERSION}"_linux_x64.* "clavis_${VERSION}_amd64.deb"
