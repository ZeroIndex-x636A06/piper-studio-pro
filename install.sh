#!/usr/bin/env bash

# Ensure the script is NOT run as root initially (we handle sudo inside)
if [[ $EUID -eq 0 ]]; then
   echo "[!] Please run this script as a normal user, not root/sudo."
   exit 1
fi

fail() {
    echo "[!] Error: $1" >&2
    echo "[!] Piper Studio Pro was NOT installed." >&2
    exit 1
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 1
[ -f "$SCRIPT_DIR/piper-studio" ] || fail "'piper-studio' file missing from this folder."

# Piper is unpacked as root, so it is pinned to one release and checked.
PIPER_VERSION="2023.11.14-2"
case "$(uname -m)" in
    x86_64)
        PIPER_ASSET="piper_linux_x86_64.tar.gz"
        PIPER_SHA256="a50cb45f355b7af1f6d758c1b360717877ba0a398cc8cbe6d2a7a3a26e225992"
        ;;
    aarch64)
        PIPER_ASSET="piper_linux_aarch64.tar.gz"
        PIPER_SHA256="fea0fd2d87c54dbc7078d0f878289f404bd4d6eea6e7444a77835d1537ab88eb"
        ;;
    *)
        PIPER_ASSET=""
        ;;
esac

echo "======================================"
echo " 🚀 Piper Studio Pro: Full Installer"
echo "======================================"

# 1. DETECT DISTRO & INSTALL SYSTEM DEPS
ID=""
ID_LIKE=""
[ -f /etc/os-release ] && . /etc/os-release
# ID_LIKE covers derivatives: Linux Mint, Zorin, EndeavourOS, Nobara and so on.
case " $ID $ID_LIKE " in
    *" arch "*)
        echo "[*] Arch-based system detected. Installing dependencies..."
        sudo pacman -S --needed --noconfirm ffmpeg python-gobject gtk4 libadwaita wget tar ||
            fail "Could not install the dependencies. If packages were not found, update with 'sudo pacman -Syu' and try again."
        ;;
    *" fedora "*)
        echo "[*] Fedora-based system detected. Installing dependencies..."
        # By path, because the package is ffmpeg-free or, with RPM Fusion, ffmpeg.
        sudo dnf install -y /usr/bin/ffmpeg /usr/bin/ffplay python3-gobject gtk4 libadwaita wget tar ||
            fail "Could not install the dependencies."
        ;;
    *" debian "*|*" ubuntu "*)
        echo "[*] Debian-based system detected. Installing dependencies..."
        sudo apt update
        sudo apt install -y ffmpeg python3-gi gir1.2-gtk-4.0 gir1.2-adw-1 wget tar ||
            fail "Could not install the dependencies."
        ;;
    *)
        echo "[!] Unknown distribution. Checking that ffmpeg, wget, python-gobject and libadwaita are already installed..."
        ;;
esac

for cmd in ffmpeg python3 wget tar sha256sum; do
    command -v "$cmd" > /dev/null || fail "'$cmd' is not installed."
done
python3 - <<'PY' || fail "Piper Studio Pro needs GTK 4 and libadwaita 1.5 or newer (Ubuntu 24.04, Debian 13, Fedora 40 or later)."
import sys
try:
    import gi
    gi.require_version("Gtk", "4.0")
    gi.require_version("Adw", "1")
    from gi.repository import Adw
except (ImportError, ValueError) as e:
    sys.exit(f"[!] {e}")
found = (Adw.get_major_version(), Adw.get_minor_version())
if found < (1, 5):
    sys.exit("[!] This system has libadwaita %d.%d." % found)
PY

# 2. INSTALL PIPER BINARY (If missing from /opt/piper)
PIPER_BIN="/opt/piper/piper"
if [ ! -x "$PIPER_BIN" ]; then
    [ -n "$PIPER_ASSET" ] || fail "There is no Piper build for this processor ($(uname -m)). Install Piper as $PIPER_BIN and run this script again."
    echo "[*] Piper engine not found. Downloading standalone binary..."
    TEMP_DIR=$(mktemp -d) || fail "Could not create a temporary folder."
    trap 'rm -rf "$TEMP_DIR"' EXIT
    wget -O "$TEMP_DIR/piper.tar.gz" "https://github.com/rhasspy/piper/releases/download/$PIPER_VERSION/$PIPER_ASSET" ||
        fail "Could not download Piper. Check your internet connection."
    echo "$PIPER_SHA256  $TEMP_DIR/piper.tar.gz" | sha256sum --check --quiet ||
        fail "The Piper download is damaged or was changed."

    echo "[*] Extracting Piper to /opt/piper..."
    sudo mkdir -p /opt/piper &&
        sudo tar -xzf "$TEMP_DIR/piper.tar.gz" -C /opt/piper --strip-components=1 --no-same-owner &&
        [ -x "$PIPER_BIN" ] || fail "Could not unpack Piper to /opt/piper."
    echo "[✓] Piper engine installed successfully."
else
    echo "[✓] Piper engine already present at /opt/piper."
fi

# 3. INSTALL EXECUTABLE
echo "[*] Installing app to ~/.local/bin..."
install -Dm755 "$SCRIPT_DIR/piper-studio" "$HOME/.local/bin/piper-studio" || fail "Could not copy the app to ~/.local/bin."

# 4. INSTALL ICON
if [ -f "$SCRIPT_DIR/icon.png" ]; then
    echo "[*] Installing icon..."
    install -Dm644 "$SCRIPT_DIR/icon.png" "$HOME/.local/share/icons/com.zeroindex.piperstudio.png"
fi

# 5. GENERATE DESKTOP ENTRY
echo "[*] Creating desktop launcher..."
mkdir -p "$HOME/.local/share/applications"
cat << EOF > "$HOME/.local/share/applications/com.zeroindex.piperstudio.desktop"
[Desktop Entry]
Name=Piper Studio Pro
Comment=High-Fidelity AI Voice Generator
Exec="$HOME/.local/bin/piper-studio"
Icon=com.zeroindex.piperstudio
Terminal=false
Type=Application
Categories=AudioVideo;Audio;
StartupNotify=true
EOF

update-desktop-database "$HOME/.local/share/applications/" 2>/dev/null || true

echo "======================================"
echo " ✅ INSTALLATION COMPLETE"
echo " You can now launch Piper Studio Pro!"
echo "======================================"
