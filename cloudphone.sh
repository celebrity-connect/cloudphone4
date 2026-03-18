#!/bin/sh

# ╔══════════════════════════════════════════════════════╗
# ║           CLOUD PHONE - iSH / Termux Edition         ║
# ║     Alpine Linux (iSH) or Android (Termux)           ║
# ╚══════════════════════════════════════════════════════╝
#
# Compatible with:
#   - iSH on iPhone/iPad (Alpine Linux x86)
#   - Termux on Android
#
# Usage: sh cloudphone.sh

GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BOLD='\033[1m'
NC='\033[0m'

CHROMIUM_PROFILE="$HOME/.config/chromium"
BACKUP_DIR="$HOME/cloudphone-backup"
LOG="$HOME/.cloudphone.log"
BROWSER_BIN=""

print_banner() {
  printf "${CYAN}${BOLD}"
  printf "\n  ╔══════════════════════════════════════════╗\n"
  printf   "  ║          ☁  CLOUD PHONE  ☁              ║\n"
  printf   "  ║     Share your browser via a link        ║\n"
  printf   "  ╚══════════════════════════════════════════╝\n"
  printf "${NC}\n"
}

step() { printf "\n${YELLOW}${BOLD}[$1/6] $2${NC}\n"; }
ok()   { printf "  ${GREEN}✔ $1${NC}\n"; }
err()  { printf "  ${RED}✘ $1${NC}\n"; }
info() { printf "  ${CYAN}→ $1${NC}\n"; }

# ─────────────────────────────────────────────
# DETECT ENVIRONMENT
# ─────────────────────────────────────────────
detect_env() {
  if command -v apk >/dev/null 2>&1; then
    ENV="ish"
    info "Detected: iSH — Alpine Linux on iPhone/iPad"
  elif command -v pkg >/dev/null 2>&1; then
    ENV="termux"
    info "Detected: Termux — Android"
  else
    err "Unknown environment. Supports iSH and Termux only."
    exit 1
  fi
}

# ─────────────────────────────────────────────
# STEP 1: Install packages
# ─────────────────────────────────────────────
install_packages() {
  step 1 "Installing required packages..."

  if [ "$ENV" = "ish" ]; then

    info "Updating Alpine package list..."
    apk update >> "$LOG" 2>&1

    # py3-xdg needed by openbox-xdg-autostart
    for p in xvfb x11vnc openbox python3 py3-pip py3-xdg openssh wget bash firefox-esr; do
      if ! apk info -e "$p" >/dev/null 2>&1; then
        info "Installing $p..."
        apk add --no-cache "$p" >> "$LOG" 2>&1
      fi
    done

    # websockify — try apk first (no timeout issues), fall back to pip
    if ! command -v websockify >/dev/null 2>&1; then
      info "Installing websockify..."
      apk add --no-cache py3-websockify >> "$LOG" 2>&1 || \
      pip3 install --quiet --timeout 120 websockify >> "$LOG" 2>&1
    fi

    # Download noVNC web files (needed for the browser interface)
    if [ ! -f "$HOME/novnc/vnc.html" ]; then
      info "Downloading noVNC web files..."
      mkdir -p "$HOME/novnc"
      wget -q "https://github.com/novnc/noVNC/archive/refs/heads/master.tar.gz" \
        -O /tmp/novnc.tar.gz >> "$LOG" 2>&1
      tar xzf /tmp/novnc.tar.gz -C /tmp >> "$LOG" 2>&1
      cp -r /tmp/noVNC-master/. "$HOME/novnc/" >> "$LOG" 2>&1
      rm -rf /tmp/novnc.tar.gz /tmp/noVNC-master
    fi

    # Detect browser
    for b in firefox-esr firefox chromium chromium-browser; do
      if command -v "$b" >/dev/null 2>&1; then
        BROWSER_BIN="$b"
        break
      fi
    done

    if [ -z "$BROWSER_BIN" ]; then
      err "No browser installed. Trying chromium..."
      apk add --no-cache chromium >> "$LOG" 2>&1
      BROWSER_BIN="chromium"
    fi

  else
    # Termux
    info "Updating Termux packages..."
    pkg update -y >> "$LOG" 2>&1

    if [ ! -f "$PREFIX/etc/apt/sources.list.d/x11.list" ]; then
      info "Adding x11 repository..."
      pkg install x11-repo -y >> "$LOG" 2>&1
      pkg update -y >> "$LOG" 2>&1
    fi

    for p in tigervnc openbox chromium python openssh xfce4 dbus; do
      if ! dpkg -l "$p" 2>/dev/null | grep -q "^ii"; then
        info "Installing $p..."
        pkg install "$p" -y >> "$LOG" 2>&1
      fi
    done

    if ! command -v websockify >/dev/null 2>&1; then
      pip install --quiet websockify >> "$LOG" 2>&1
    fi

    for b in chromium chromium-browser; do
      if command -v "$b" >/dev/null 2>&1; then
        BROWSER_BIN="$b"
        break
      fi
    done
  fi

  ok "All packages ready. Browser: $BROWSER_BIN"
}

# ─────────────────────────────────────────────
# STEP 2: Configure browser
# ─────────────────────────────────────────────
configure_browser() {
  step 2 "Configuring browser (auto-save passwords, history, sessions)..."

  if echo "$BROWSER_BIN" | grep -q "firefox"; then
    # Firefox profile setup
    FF_DIR="$HOME/.mozilla/firefox"
    mkdir -p "$FF_DIR/cloudphone.default"

    if [ ! -f "$FF_DIR/profiles.ini" ]; then
      cat > "$FF_DIR/profiles.ini" << 'FFINI'
[Profile0]
Name=cloudphone
IsRelative=1
Path=cloudphone.default
Default=1

[General]
StartWithLastProfile=1
Version=2
FFINI
    fi

    cat > "$FF_DIR/cloudphone.default/user.js" << 'FFPREFS'
user_pref("browser.startup.page", 3);
user_pref("browser.sessionstore.resume_from_crash", true);
user_pref("signon.rememberSignons", true);
user_pref("signon.autofillForms", true);
user_pref("network.cookie.cookieBehavior", 0);
user_pref("network.cookie.lifetimePolicy", 0);
user_pref("privacy.clearOnShutdown.cookies", false);
user_pref("privacy.clearOnShutdown.history", false);
user_pref("privacy.clearOnShutdown.sessions", false);
user_pref("privacy.sanitize.sanitizeOnShutdown", false);
user_pref("browser.download.dir", "/root/Downloads");
user_pref("browser.download.useDownloadDir", true);
user_pref("browser.startup.homepage", "https://www.google.com");
user_pref("datareporting.healthreport.uploadEnabled", false);
FFPREFS
    ok "Firefox configured — sessions, history & passwords will be saved"

  else
    # Chromium profile setup
    mkdir -p "$CHROMIUM_PROFILE/Default"
    PREFS="$CHROMIUM_PROFILE/Default/Preferences"

    if [ ! -f "$PREFS" ]; then
      cat > "$PREFS" << 'CPREFS'
{
  "browser": { "check_default_browser": false },
  "credentials_enable_service": true,
  "profile": {
    "password_manager_enabled": true,
    "default_content_setting_values": { "cookies": 1 },
    "exit_type": "Normal",
    "exited_cleanly": true
  },
  "session": { "restore_on_startup": 1 },
  "privacy": { "clear_on_exit": false },
  "download": {
    "default_directory": "/root/Downloads",
    "prompt_for_download": false
  }
}
CPREFS
      ok "Chromium configured — sessions, history & passwords will be saved"
    else
      ok "Chromium config exists — keeping your saved data"
    fi
  fi

  mkdir -p "$HOME/Downloads"
  ok "Downloads folder ready: ~/Downloads"
}

# ─────────────────────────────────────────────
# STEP 3: Set up VNC password
# ─────────────────────────────────────────────
setup_vnc() {
  step 3 "Setting up VNC password..."

  mkdir -p "$HOME/.vnc"

  if [ -f "$HOME/.vnc/passwd" ]; then
    ok "VNC password already set"
    printf "  ${CYAN}To change it: x11vnc -storepasswd${NC}\n"
    return
  fi

  printf "\n  ${CYAN}Set a password — people enter this when they open your link:${NC}\n\n"

  if command -v x11vnc >/dev/null 2>&1; then
    x11vnc -storepasswd "$HOME/.vnc/passwd"
  else
    stty -echo 2>/dev/null
    printf "  Password (min 6 chars): "
    read VNCPW
    printf "\n  Confirm: "
    read VNCPW2
    stty echo 2>/dev/null
    printf "\n"

    if [ "$VNCPW" = "$VNCPW2" ] && [ ${#VNCPW} -ge 6 ]; then
      python3 -c "
import sys, os
pw = sys.argv[1][:8].ljust(8, chr(0)).encode('latin-1')
key = bytes([0x17,0x52,0x6b,0x06,0x23,0x4e,0x58,0x07])
result = bytes(p ^ k for p,k in zip(pw,key))
os.makedirs('$HOME/.vnc', exist_ok=True)
open('$HOME/.vnc/passwd','wb').write(result)
print('Password saved.')
" "$VNCPW"
      ok "VNC password set"
    else
      err "Passwords didn't match or too short. Run: x11vnc -storepasswd"
    fi
  fi
}

# ─────────────────────────────────────────────
# STEP 4: Configure desktop autostart
# ─────────────────────────────────────────────
setup_desktop() {
  step 4 "Configuring desktop..."

  mkdir -p "$HOME/.config/openbox"

  if echo "$BROWSER_BIN" | grep -q "firefox"; then
    BROWSER_CMD="$BROWSER_BIN"
  else
    BROWSER_CMD="$BROWSER_BIN --no-sandbox --disable-gpu --no-first-run --start-maximized --restore-last-session"
  fi

  cat > "$HOME/.config/openbox/autostart" << AUTOSTART
# Cloud Phone — auto-launch browser
sleep 2 && $BROWSER_CMD &
AUTOSTART

  ok "Desktop configured — browser auto-launches on connect"
}

# ─────────────────────────────────────────────
# STEP 5: Start servers
# ─────────────────────────────────────────────
start_server() {
  step 5 "Starting display, VNC & noVNC..."

  # Clean up old processes
  pkill -f "Xvfb :1"   2>/dev/null
  pkill -f x11vnc       2>/dev/null
  pkill -f websockify   2>/dev/null
  rm -f /tmp/.X1-lock /tmp/.X11-unix/X1 2>/dev/null
  sleep 1

  # 1. Start virtual display
  info "Starting virtual display (Xvfb)..."
  # +extension DPMS suppresses the harmless DPMS missing warning on iSH
  Xvfb :1 -screen 0 1280x720x24 -nolisten tcp +extension RANDR >> "$LOG" 2>&1 &
  sleep 3

  if ! pgrep -f "Xvfb" >/dev/null 2>&1; then
    err "Xvfb failed. Log: $LOG"
    tail -5 "$LOG"
    exit 1
  fi
  ok "Virtual display running (:1)"

  # 2. Start window manager (use plain openbox — openbox-session needs PyXDG on iSH)
  info "Starting window manager (openbox)..."
  if [ "$ENV" = "ish" ]; then
    DISPLAY=:1 openbox >> "$LOG" 2>&1 &
  else
    DISPLAY=:1 openbox-session >> "$LOG" 2>&1 &
  fi
  sleep 2

  # 3. Launch browser
  info "Launching browser..."
  if echo "$BROWSER_BIN" | grep -q "firefox"; then
    if [ "$ENV" = "ish" ]; then
      # iSH has no shared memory support — disable it to stop the shm warnings
      DISPLAY=:1 "$BROWSER_BIN" \
        --no-remote \
        --disable-shm \
        --profile "$HOME/.mozilla/firefox/cloudphone.default" \
        >> "$LOG" 2>&1 &
    else
      DISPLAY=:1 "$BROWSER_BIN" >> "$LOG" 2>&1 &
    fi
  else
    DISPLAY=:1 "$BROWSER_BIN" \
      --no-sandbox --disable-gpu --no-first-run \
      --start-maximized --restore-last-session >> "$LOG" 2>&1 &
  fi
  sleep 3
  ok "Browser launched"

  # 4. Start x11vnc
  info "Starting x11vnc on port 5901..."
  x11vnc \
    -display :1 \
    -rfbauth "$HOME/.vnc/passwd" \
    -rfbport 5901 \
    -forever \
    -shared \
    -bg \
    -quiet \
    -noxdamage \
    -noxfixes \
    -nopw \
    >> "$LOG" 2>&1
  sleep 2

  if ! pgrep -f x11vnc >/dev/null 2>&1; then
    err "x11vnc failed. Log:"
    tail -10 "$LOG"
    exit 1
  fi
  ok "x11vnc running on port 5901"

  # 5. Find noVNC web files
  NOVNC_WEB=""
  for loc in "$HOME/novnc" "/usr/share/novnc" "/usr/local/share/novnc"; do
    if [ -f "$loc/vnc.html" ]; then
      NOVNC_WEB="$loc"
      break
    fi
  done

  if [ -z "$NOVNC_WEB" ]; then
    err "noVNC web files not found. Check log: $LOG"
    exit 1
  fi

  # 6. Start noVNC
  info "Starting noVNC on port 6080..."
  websockify --web "$NOVNC_WEB" --heartbeat 30 6080 localhost:5901 >> "$LOG" 2>&1 &
  sleep 2

  if pgrep -f websockify >/dev/null 2>&1; then
    ok "noVNC running on port 6080"
  else
    err "noVNC failed. Log:"
    tail -10 "$LOG"
    exit 1
  fi
}

# ─────────────────────────────────────────────
# STEP 6: Create public link
# ─────────────────────────────────────────────
create_link() {
  step 6 "Creating your shareable link..."
  echo ""

  printf "  ${BOLD}Choose tunnel:${NC}\n"
  printf "  ${CYAN}1)${NC} serveo — instant, no account needed\n"
  printf "  ${CYAN}2)${NC} ngrok  — reliable, free account for fixed link\n\n"
  printf "  Enter 1 or 2 [default: 1]: "
  read CHOICE
  CHOICE=${CHOICE:-1}

  echo ""
  printf "${GREEN}${BOLD}"
  printf "  ╔═════════════════════════════════════════════════╗\n"
  printf "  ║  Link appears below — share it with anyone     ║\n"
  printf "  ║  They enter your VNC password to connect       ║\n"
  printf "  ║  Press Ctrl+C to stop                          ║\n"
  printf "  ╚═════════════════════════════════════════════════╝\n"
  printf "${NC}\n"

  if [ "$CHOICE" = "2" ]; then
    if ! command -v ngrok >/dev/null 2>&1; then
      info "Downloading ngrok for iSH (x86)..."
      wget -q "https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-linux-386.tgz" \
        -O /tmp/ngrok.tgz
      tar xzf /tmp/ngrok.tgz -C /usr/local/bin
      rm /tmp/ngrok.tgz
    fi
    info "Tip: ngrok config add-authtoken YOUR_TOKEN  (for a fixed permanent link)"
    echo ""
    ngrok http 6080
  else
    info "Connecting to serveo.net..."
    echo ""
    ssh -o StrictHostKeyChecking=no \
        -o ServerAliveInterval=30 \
        -o ExitOnForwardFailure=yes \
        -R 80:localhost:6080 serveo.net
  fi
}

# ─────────────────────────────────────────────
# AUTO BACKUP
# ─────────────────────────────────────────────
auto_backup() {
  mkdir -p "$BACKUP_DIR"
  [ -d "$HOME/.mozilla/firefox" ] && \
    cp -r "$HOME/.mozilla/firefox" "$BACKUP_DIR/firefox-$(date +%F)" 2>/dev/null
  [ -d "$CHROMIUM_PROFILE" ] && \
    cp -r "$CHROMIUM_PROFILE" "$BACKUP_DIR/chromium-$(date +%F)" 2>/dev/null
  ls -dt "$BACKUP_DIR"/firefox-*  2>/dev/null | tail -n +4 | xargs rm -rf 2>/dev/null
  ls -dt "$BACKUP_DIR"/chromium-* 2>/dev/null | tail -n +4 | xargs rm -rf 2>/dev/null
}

# ─────────────────────────────────────────────
# MAIN
# ─────────────────────────────────────────────
main() {
  clear
  print_banner
  printf "  ${CYAN}Log: $LOG${NC}\n\n"
  > "$LOG"

  detect_env
  install_packages
  configure_browser
  setup_vnc
  setup_desktop
  auto_backup
  start_server
  create_link
}

main
