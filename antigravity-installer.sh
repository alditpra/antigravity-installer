#!/usr/bin/env bash
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
WHITE='\033[1;37m'
GRAY='\033[0;90m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m'

SPINNER_CHARS=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
SPINNER_PID=""

BAR_FILLED='█'
BAR_PARTIAL='▓'
BAR_EMPTY='░'


print_header() {
  echo -e "\n${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo -e "${BOLD}${WHITE}  $1${NC}"
  echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}\n"
}

print_step() {
  echo -e "${BLUE}▶${NC} ${WHITE}$1${NC}"
}

print_substep() {
  echo -e "  ${GRAY}├─${NC} $1"
}

print_success() {
  echo -e "${GREEN}✔${NC} ${WHITE}$1${NC}"
}

print_error() {
  echo -e "${RED}✖${NC} ${WHITE}$1${NC}" >&2
}

print_warning() {
  echo -e "${YELLOW}⚠${NC} ${WHITE}$1${NC}"
}

print_info() {
  echo -e "${CYAN}ℹ${NC} ${GRAY}$1${NC}"
}


start_spinner() {
  local msg="$1"
  (
    local i=0
    while true; do
      printf "\r${PURPLE}${SPINNER_CHARS[$i]}${NC} ${WHITE}%s${NC}   " "$msg"
      i=$(( (i + 1) % ${#SPINNER_CHARS[@]} ))
      sleep 0.1
    done
  ) &
  SPINNER_PID=$!
}


stop_spinner() {
  local status="$1"
  local msg="$2"
  
  if [[ -n "$SPINNER_PID" ]]; then
    kill "$SPINNER_PID" 2>/dev/null || true
    wait "$SPINNER_PID" 2>/dev/null || true
    SPINNER_PID=""
  fi
  
  printf "\r"
  if [[ "$status" == "success" ]]; then
    echo -e "${GREEN}✔${NC} ${WHITE}$msg${NC}                    "
  elif [[ "$status" == "error" ]]; then
    echo -e "${RED}✖${NC} ${WHITE}$msg${NC}                    "
  else
    echo -e "${YELLOW}●${NC} ${WHITE}$msg${NC}                    "
  fi
}


format_bytes() {
  local bytes=$1
  if (( bytes >= 1073741824 )); then
    local gb=$((bytes / 1073741824))
    local gb_remainder=$(( (bytes % 1073741824) * 100 / 1073741824 ))
    printf "%d.%02d GB" $gb $gb_remainder
  elif (( bytes >= 1048576 )); then
    local mb=$((bytes / 1048576))
    local mb_remainder=$(( (bytes % 1048576) * 100 / 1048576 ))
    printf "%d.%02d MB" $mb $mb_remainder
  elif (( bytes >= 1024 )); then
    local kb=$((bytes / 1024))
    local kb_remainder=$(( (bytes % 1024) * 100 / 1024 ))
    printf "%d.%02d KB" $kb $kb_remainder
  else
    printf "%d B" $bytes
  fi
}


format_time() {
  local seconds=$1
  if (( seconds >= 3600 )); then
    printf "%dh %dm %ds" $((seconds/3600)) $((seconds%3600/60)) $((seconds%60))
  elif (( seconds >= 60 )); then
    printf "%dm %ds" $((seconds/60)) $((seconds%60))
  else
    printf "%ds" $seconds
  fi
}


download_with_progress() {
  local url="$1"
  local output="$2"
  local description="${3:-Downloading}"
  local max_retries=3
  local retry_delay=5
  local timeout=300
  local attempt=0
  local temp_file="${output}.tmp"
  
  cleanup_download() {
    rm -f "$temp_file" 2>/dev/null || true
    [[ -n "${bg_pid:-}" ]] && kill "$bg_pid" 2>/dev/null || true
  }
  
  trap 'cleanup_download; echo -e "\n${RED}✖${NC} Download cancelled"; exit 130' INT
  
  local total_size
  total_size=$(curl -sI --connect-timeout 10 "$url" 2>/dev/null | grep -i content-length | awk '{print $2}' | tr -d '\r' || echo "0")
  local human_size="Unknown"
  [[ -n "$total_size" && "$total_size" != "0" ]] && human_size=$(format_bytes "$total_size")
  
  echo -e "${BLUE}▶${NC} ${WHITE}$description${NC} ${DIM}(${human_size})${NC}"
  
  while (( attempt < max_retries )); do
    attempt=$((attempt + 1))
    (( attempt > 1 )) && { echo -e "  ${YELLOW}⟳ Retry $attempt/$max_retries...${NC}"; sleep "$retry_delay"; }
    
    local start_time=$(date +%s)
    rm -f "$temp_file" 2>/dev/null || true
    
    if [[ -n "$total_size" && "$total_size" != "0" ]]; then
      (
        while [[ -f "$temp_file" ]] || sleep 0.3; do
          [[ -f "$temp_file" ]] || continue
          local downloaded=$(stat -c%s "$temp_file" 2>/dev/null || echo "0")
          [[ "$downloaded" -gt 0 && "$total_size" -gt 0 ]] || continue
          
          local percent=$((downloaded * 100 / total_size))
          local filled=$((percent * 30 / 100))
          local elapsed=$(($(date +%s) - start_time + 1))
          local speed=$((downloaded / elapsed))
          
          local bar=""; for ((i=0; i<filled; i++)); do bar+="$BAR_FILLED"; done
          for ((i=filled; i<30; i++)); do bar+="$BAR_EMPTY"; done
          
          printf "\r  ${GREEN}%s${NC} ${WHITE}%3d%%${NC} ${DIM}│${NC} ${CYAN}%s${NC}${DIM}/${NC}${CYAN}%s${NC} ${DIM}│${NC} ${YELLOW}%s/s${NC}  " \
            "$bar" "$percent" "$(format_bytes $downloaded)" "$human_size" "$(format_bytes $speed)"
          sleep 0.3
        done
      ) &
      local bg_pid=$!
    fi
    
    local curl_exit_code=0
    curl -fL --connect-timeout 30 --max-time "$timeout" --retry 0 -o "$temp_file" "$url" 2>/dev/null || curl_exit_code=$?
    
    [[ -n "${bg_pid:-}" ]] && { kill "$bg_pid" 2>/dev/null || true; wait "$bg_pid" 2>/dev/null || true; bg_pid=""; }
    
    if [[ $curl_exit_code -eq 0 && -f "$temp_file" && -s "$temp_file" ]]; then
      mv "$temp_file" "$output"
      local total_time=$(($(date +%s) - start_time))
      local file_size=$(stat -c%s "$output" 2>/dev/null || echo "0")
      local avg_speed=$((file_size / (total_time + 1)))
      
      local bar=""; for ((i=0; i<30; i++)); do bar+="${BAR_FILLED}"; done
      printf "\r  ${GREEN}%s 100%%${NC} ${DIM}│${NC} ${GREEN}✔ Complete${NC} ${DIM}in $(format_time $total_time) @ $(format_bytes $avg_speed)/s${NC}     \n"
      echo ""
      trap - INT
      return 0
    fi
    
    local err_msg="Download failed"
    case $curl_exit_code in
      6)  err_msg="Could not resolve host" ;;
      7)  err_msg="Connection refused" ;;
      18) err_msg="Transfer interrupted" ;;
      22) err_msg="HTTP error (404/500)" ;;
      28) err_msg="Timeout (>${timeout}s)" ;;
      35|51|56) err_msg="SSL/TLS error" ;;
      52) err_msg="Empty response" ;;
    esac
    printf "\r  ${RED}✖ %s${NC}                                              \n" "$err_msg"
    rm -f "$temp_file" 2>/dev/null || true
  done
  
  echo ""
  print_error "Download failed after $max_retries attempts. Check your connection."
  trap - INT
  return 1
}


show_step_progress() {
  local current=$1
  local total=$2
  local description=$3
  
  echo -e "${DIM}[${NC}${CYAN}$current${NC}${DIM}/${NC}${CYAN}$total${NC}${DIM}]${NC} ${WHITE}$description${NC}"
}

APT_BASE="https://us-central1-apt.pkg.dev/projects/antigravity-auto-updater-dev"
PKG_INDEX_URL="${APT_BASE}/dists/antigravity-debian/main/binary-amd64/Packages"

APP_DIR="/opt/antigravity"
BIN_LINK="/usr/local/bin/antigravity"
DESKTOP1="/usr/share/applications/antigravity.desktop"
DESKTOP2="/usr/share/applications/antigravity-url-handler.desktop"
ICON_PATH="/usr/share/pixmaps/antigravity.png"
WRAPPER_SCRIPT="$APP_DIR/antigravity-wrapper.sh"

get_pkg_manager() {
  if command -v paru >/dev/null 2>&1; then
    echo "paru -S"
  elif command -v yay >/dev/null 2>&1; then
    echo "yay -S"
  else
    echo "sudo pacman -S"
  fi
}

create_wrapper_script() {
  cat << 'WRAPPER_EOF'
#!/usr/bin/env bash

ELECTRON_FLAGS=()

if [[ "$XDG_SESSION_TYPE" == "wayland" ]] || [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
  ELECTRON_FLAGS+=(
    "--enable-features=UseOzonePlatform,WaylandWindowDecorations"
    "--ozone-platform=wayland"
  )
else
  ELECTRON_FLAGS+=(
    "--ozone-platform-hint=auto"
  )
fi

ELECTRON_FLAGS+=(
  "--enable-gpu-rasterization"
  "--enable-zero-copy"
  "--ignore-gpu-blocklist"
  "--enable-features=VaapiVideoDecoder,VaapiVideoEncoder"
  "--disable-software-rasterizer"
)

export ELECTRON_OZONE_PLATFORM_HINT="${ELECTRON_OZONE_PLATFORM_HINT:-auto}"

exec /opt/antigravity/antigravity "${ELECTRON_FLAGS[@]}" "$@"
WRAPPER_EOF
}

show_help() {
  echo "Antigravity Installer for CachyOS / Arch-based distributions"
  echo ""
  echo "Usage: $0 [OPTION]"
  echo ""
  echo "Options:"
  echo "  --help, -h      Show this help message"
  echo "  --install       Install or update to latest version"
  echo "  --uninstall     Remove Antigravity from the system"
  echo "  (no option)     Show interactive menu"
  echo ""
  echo "Features:"
  echo "  - Auto-detect Wayland/X11 and apply optimal flags"
  echo "  - GPU acceleration enabled by default"
  echo "  - VA-API hardware video decode/encode support"
  echo ""
  echo "Requirements: curl, bsdtar (libarchive), sha256sum, awk"
}

do_uninstall() {
  print_header "🗑️  Uninstalling Antigravity"
  
  start_spinner "Removing application files..."
  sudo rm -rf "$APP_DIR" 2>/dev/null || true
  stop_spinner "success" "Application files removed"
  
  start_spinner "Removing binary symlink..."
  sudo rm -f "$BIN_LINK" 2>/dev/null || true
  stop_spinner "success" "Binary symlink removed"
  
  start_spinner "Removing desktop entries..."
  sudo rm -f "$DESKTOP1" "$DESKTOP2" 2>/dev/null || true
  stop_spinner "success" "Desktop entries removed"
  
  start_spinner "Removing icon..."
  sudo rm -f "$ICON_PATH" 2>/dev/null || true
  stop_spinner "success" "Icon removed"
  
  echo ""
  echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo -e "${GREEN}✔${NC} ${BOLD}${WHITE}Antigravity has been completely removed.${NC}"
  echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
}

show_menu() {
  clear 2>/dev/null || true
  echo ""
  echo -e "${CYAN}╔═══════════════════════════════════════════════════════════════╗${NC}"
  echo -e "${CYAN}║${NC}                                                               ${CYAN}║${NC}"
  echo -e "${CYAN}║${NC}   ${BOLD}${WHITE}🚀 ANTIGRAVITY INSTALLER${NC}                                  ${CYAN}║${NC}"
  echo -e "${CYAN}║${NC}   ${DIM}For CachyOS / Arch-based distributions${NC}                     ${CYAN}║${NC}"
  echo -e "${CYAN}║${NC}                                                               ${CYAN}║${NC}"
  echo -e "${CYAN}╠═══════════════════════════════════════════════════════════════╣${NC}"
  
  if [[ -f "$APP_DIR/version" ]]; then
    local current_ver
    current_ver=$(cat "$APP_DIR/version")
    echo -e "${CYAN}║${NC}   ${GRAY}Status:${NC} ${GREEN}● Installed${NC}                                        ${CYAN}║${NC}"
    echo -e "${CYAN}║${NC}   ${GRAY}Version:${NC} ${CYAN}$current_ver${NC}                                          ${CYAN}║${NC}"
  else
    echo -e "${CYAN}║${NC}   ${GRAY}Status:${NC} ${YELLOW}○ Not installed${NC}                                   ${CYAN}║${NC}"
  fi
  
  echo -e "${CYAN}╠═══════════════════════════════════════════════════════════════╣${NC}"
  echo -e "${CYAN}║${NC}                                                               ${CYAN}║${NC}"
  echo -e "${CYAN}║${NC}   ${WHITE}[${GREEN}1${WHITE}]${NC}  ${WHITE}📦 Install / Update${NC}                                  ${CYAN}║${NC}"
  echo -e "${CYAN}║${NC}   ${WHITE}[${RED}2${WHITE}]${NC}  ${WHITE}🗑️  Uninstall${NC}                                        ${CYAN}║${NC}"
  echo -e "${CYAN}║${NC}   ${WHITE}[${GRAY}3${WHITE}]${NC}  ${WHITE}🚪 Exit${NC}                                              ${CYAN}║${NC}"
  echo -e "${CYAN}║${NC}                                                               ${CYAN}║${NC}"
  echo -e "${CYAN}╚═══════════════════════════════════════════════════════════════╝${NC}"
  echo ""
  echo -ne "${WHITE}  Select option ${CYAN}[1-3]${WHITE}:${NC} "
  read -r choice
  
  case "$choice" in
    1)
      ACTION="install"
      ;;
    2)
      do_uninstall
      exit 0
      ;;
    3|"")
      echo ""
      echo -e "${GRAY}👋 Goodbye!${NC}"
      exit 0
      ;;
    *)
      echo ""
      print_error "Invalid option. Please select 1, 2, or 3."
      exit 1
      ;;
  esac
}

ACTION=""

case "${1-}" in
  --help|-h)
    show_help
    exit 0
    ;;
  --uninstall)
    do_uninstall
    exit 0
    ;;
  --install)
    ACTION="install"
    ;;
  "")
    show_menu
    ;;
  *)
    echo "Unknown option: $1"
    show_help
    exit 1
    ;;
esac

PKG_CMD=$(get_pkg_manager)

echo ""
show_step_progress 1 8 "Checking system dependencies"
echo ""

missing=()
for cmd in curl bsdtar sha256sum awk; do
  if command -v "$cmd" >/dev/null 2>&1; then
    print_success "$cmd found"
  else
    print_error "$cmd not found"
    missing+=("$cmd")
  fi
done

if (( ${#missing[@]} > 0 )); then
  echo ""
  print_error "Missing required commands: ${missing[*]}"
  echo -e "  ${GRAY}├─${NC} Install with: ${CYAN}$PKG_CMD curl libarchive coreutils gawk${NC}"
  exit 1
fi
echo ""

workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT
cd "$workdir"

show_step_progress 2 8 "Fetching package repository"
echo ""

start_spinner "Downloading APT Packages index..."
if curl -fsSL "$PKG_INDEX_URL" -o Packages 2>/dev/null; then
  stop_spinner "success" "Package index downloaded"
else
  stop_spinner "error" "Failed to download package index"
  print_error "Could not reach repository. Check your internet connection."
  exit 1
fi

show_step_progress 3 8 "Parsing package information"
echo ""

start_spinner "Finding latest Antigravity version..."
read -r DEBVER DEBFILENAME DEBSHA256 <<<"$(
  awk '
    function ver_cmp(a, b,    na, nb, pa, pb, i) {
      gsub(/[^0-9.]/, "", a);
      gsub(/[^0-9.]/, "", b);
      na = split(a, pa, ".");
      nb = split(b, pb, ".");
      for (i = 1; i <= (na > nb ? na : nb); i++) {
        if ((pa[i]+0) > (pb[i]+0)) return 1;
        if ((pa[i]+0) < (pb[i]+0)) return -1;
      }
      return 0;
    }
    function check_best() {
      if (pkg=="antigravity" && ver!="" && file!="" && sha!="") {
        if (best_ver == "" || ver_cmp(ver, best_ver) > 0) {
          best_ver=ver;
          best_file=file;
          best_sha=sha;
        }
      }
    }
    BEGIN{ best_ver=""; best_file=""; best_sha=""; pkg=""; }
    /^Package: antigravity$/ {
      check_best(); # Check previous entry before starting new one
      pkg="antigravity"; ver=""; file=""; sha=""; next;
    }
    pkg=="antigravity" && /^Version:/ { ver=$2 }
    pkg=="antigravity" && /^Filename:/ { file=$2 }
    pkg=="antigravity" && /^SHA256:/ { sha=$2 }
    NF==0 { check_best(); pkg=""; } # Check on empty lines
    END {
      check_best(); # FINAL CHECK for the last entry in the file
      if (best_ver && best_file && best_sha)
        print best_ver, best_file, best_sha;
    }
  ' Packages
)"

if [[ -z "${DEBVER:-}" || -z "${DEBFILENAME:-}" || -z "${DEBSHA256:-}" ]]; then
  stop_spinner "error" "Failed to parse package info"
  print_error "Could not find Antigravity in package repository"
  exit 1
fi
stop_spinner "success" "Found version $DEBVER"
echo ""


if [[ -f "$APP_DIR/version" ]]; then
  CURRENT_VER=$(cat "$APP_DIR/version")
  if [[ "$CURRENT_VER" == "$DEBVER" ]]; then
    echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${GREEN}✔${NC} ${BOLD}${WHITE}Already up-to-date!${NC}"
    echo -e "  ${GRAY}Current version:${NC} ${CYAN}$DEBVER${NC}"
    echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    exit 0
  fi
  echo -e "${YELLOW}⬆${NC}  ${WHITE}Update available!${NC}"
  echo -e "  ${GRAY}├─ Current:${NC} ${DIM}$CURRENT_VER${NC}"
  echo -e "  ${GRAY}└─ Latest:${NC}  ${GREEN}$DEBVER${NC}"
else
  echo -e "${CYAN}📦${NC} ${WHITE}Fresh installation${NC}"
  echo -e "  ${GRAY}└─ Version:${NC} ${CYAN}$DEBVER${NC}"
fi
echo ""


print_info "Package: $(basename "$DEBFILENAME")"
print_info "SHA256: ${DEBSHA256:0:16}...${DEBSHA256: -16}"
echo ""

show_step_progress 4 8 "Downloading Antigravity package"
echo ""

DEB_URL="${APT_BASE}/${DEBFILENAME}"
DEB_FILE="antigravity.deb"

download_with_progress "$DEB_URL" "$DEB_FILE" "Downloading Antigravity v${DEBVER}"

show_step_progress 5 8 "Verifying package integrity"
echo ""

start_spinner "Calculating SHA256 checksum..."
if echo "${DEBSHA256}  ${DEB_FILE}" | sha256sum -c - >/dev/null 2>&1; then
  stop_spinner "success" "Checksum verified successfully"
else
  stop_spinner "error" "Checksum verification failed!"
  print_error "Downloaded file is corrupted. Please try again."
  exit 1
fi
echo ""

show_step_progress 6 8 "Extracting package contents"
echo ""

start_spinner "Extracting DEB package..."
bsdtar -xf "$DEB_FILE"
stop_spinner "success" "DEB extracted"

start_spinner "Extracting application files..."
bsdtar -xf data.tar.xz
stop_spinner "success" "Application files extracted"

if [[ ! -d usr/share/antigravity ]]; then
  print_error "Unexpected DEB structure: usr/share/antigravity not found."
  exit 1
fi
echo ""

show_step_progress 7 8 "Installing application"
echo ""

STAGING_DIR="${APP_DIR}.staging.$$"
BACKUP_DIR="${APP_DIR}.backup.$$"

start_spinner "Preparing staging directory..."
sudo rm -rf "$STAGING_DIR" 2>/dev/null || true
sudo mkdir -p "$STAGING_DIR"
sudo cp -r usr/share/antigravity/* "$STAGING_DIR/"
stop_spinner "success" "Staging directory prepared"

if [[ -f "$STAGING_DIR/chrome-sandbox" ]]; then
  start_spinner "Setting chrome-sandbox permissions..."
  sudo chown root:root "$STAGING_DIR/chrome-sandbox" 2>/dev/null || true
  sudo chmod 4755 "$STAGING_DIR/chrome-sandbox" 2>/dev/null || true
  stop_spinner "success" "Sandbox permissions set"
fi

start_spinner "Creating optimized wrapper script..."
create_wrapper_script | sudo tee "$STAGING_DIR/antigravity-wrapper.sh" >/dev/null
sudo chmod +x "$STAGING_DIR/antigravity-wrapper.sh"
stop_spinner "success" "Wrapper script created (CachyOS optimized)"

start_spinner "Saving version info..."
echo "$DEBVER" | sudo tee "$STAGING_DIR/version" >/dev/null
stop_spinner "success" "Version info saved"

start_spinner "Activating installation (atomic replace)..."
if [[ -d "$APP_DIR" ]]; then
  sudo mv "$APP_DIR" "$BACKUP_DIR"
fi
sudo mv "$STAGING_DIR" "$APP_DIR"
sudo rm -rf "$BACKUP_DIR" 2>/dev/null || true
stop_spinner "success" "Installation activated"

start_spinner "Creating binary symlink..."
sudo mkdir -p "$(dirname "$BIN_LINK")"
sudo ln -sf "$WRAPPER_SCRIPT" "$BIN_LINK"
stop_spinner "success" "Binary symlink created → $BIN_LINK"

start_spinner "Installing desktop entries..."
if [[ -f usr/share/applications/antigravity.desktop ]]; then
  sed 's|^Exec=.*|Exec=/opt/antigravity/antigravity-wrapper.sh %U|g' \
    usr/share/applications/antigravity.desktop | sudo tee "$DESKTOP1" >/dev/null
  sudo chmod 644 "$DESKTOP1"
fi
if [[ -f usr/share/applications/antigravity-url-handler.desktop ]]; then
  sed 's|^Exec=.*|Exec=/opt/antigravity/antigravity-wrapper.sh %U|g' \
    usr/share/applications/antigravity-url-handler.desktop | sudo tee "$DESKTOP2" >/dev/null
  sudo chmod 644 "$DESKTOP2"
fi
stop_spinner "success" "Desktop entries installed"

if [[ -f usr/share/pixmaps/antigravity.png ]]; then
  start_spinner "Installing application icon..."
  sudo install -Dm644 usr/share/pixmaps/antigravity.png "$ICON_PATH"
  stop_spinner "success" "Application icon installed"
fi
echo ""

show_step_progress 8 8 "Installation complete!"
echo ""

echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${GREEN}┃${NC}                                                                  ${GREEN}┃${NC}"
echo -e "${GREEN}┃${NC}  ${BOLD}${WHITE}🎉 ANTIGRAVITY ${DEBVER} INSTALLED SUCCESSFULLY!${NC}                    ${GREEN}┃${NC}"
echo -e "${GREEN}┃${NC}                                                                  ${GREEN}┃${NC}"
echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${CYAN}📦 Installation Location${NC}"
echo -e "  ${GRAY}├─${NC} Application: ${DIM}$APP_DIR${NC}"
echo -e "  ${GRAY}├─${NC} Binary:      ${DIM}$BIN_LINK${NC}"
echo -e "  ${GRAY}└─${NC} Desktop:     ${DIM}$DESKTOP1${NC}"
echo ""
echo -e "${PURPLE}⚡ CachyOS Optimizations Applied${NC}"
echo -e "  ${GRAY}├─${NC} ${WHITE}Wayland native support${NC} ${DIM}(auto-detected)${NC}"
echo -e "  ${GRAY}├─${NC} ${WHITE}GPU rasterization enabled${NC}"
echo -e "  ${GRAY}├─${NC} ${WHITE}VA-API hardware acceleration${NC}"
echo -e "  ${GRAY}└─${NC} ${WHITE}Zero-copy video rendering${NC}"
echo ""
echo -e "${YELLOW}🚀 Quick Start${NC}"
echo -e "  ${GRAY}├─${NC} Run: ${GREEN}antigravity${NC}"
echo -e "  ${GRAY}└─${NC} Uninstall: ${DIM}$0 --uninstall${NC}"
echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"