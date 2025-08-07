#!/usr/bin/env bash
set -euo pipefail

# Color codes
RED='\033[0;31m'
GREEN='\033[1;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# Big intro with ASCII art
echo -e "${GREEN}${BOLD}"
echo "########################################################"
echo "#                                                    #"
echo "#   CHROMIUM INSTALL SCRIPT BY SHAIR                 #"
echo "#                                                    #"
echo "########################################################"
echo -e "${NC}"
sleep 5

log() { echo -e "${CYAN}[INFO]${NC} $*"; }
err() { echo -e "${RED}[ERROR]${NC} $*"; }
success() { echo -e "${GREEN}[SUCCESS]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }

# 1. System update/upgrade
log "Updating and upgrading system packages..."
sudo apt update && sudo apt upgrade -y

# 2. Remove old Docker versions
log "Removing old Docker packages..."
for pkg in docker.io docker-doc docker-compose podman-docker containerd runc; do
    sudo apt-get remove -y $pkg || true
done

# 3. Install dependencies
log "Installing Docker dependencies..."
sudo apt-get install -y ca-certificates curl gnupg

# 4. Add Docker GPG key
log "Adding Docker GPG key..."
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | \
    sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
sudo chmod a+r /etc/apt/keyrings/docker.gpg

# 5. Add Docker repo
log "Adding Docker repository..."
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
  https://download.docker.com/linux/ubuntu \
  $(. /etc/os-release && echo \"$VERSION_CODENAME\") stable" | \
  sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

# 6. Install Docker Engine and plugins
log "Installing Docker Engine and plugins..."
sudo apt update -y && sudo apt install -y \
    docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 7. Detect system timezone
TZ=$(realpath --relative-to /usr/share/zoneinfo /etc/localtime | cut -d/ -f2-)
if [[ -z "$TZ" ]]; then
    warn "Could not detect system timezone. Defaulting to UTC."
    TZ="UTC"
fi
log "Detected system timezone: $TZ"

# 8. Bold green prompt for user input
echo -ne "${GREEN}${BOLD}Enter Chromium Username: ${NC}"
read CHROMIUM_USER
echo -ne "${GREEN}${BOLD}Enter Chromium Password: ${NC}"
read -s CHROMIUM_PASS
echo

# 9. Prepare chromium directory
log "Creating chromium directory..."
mkdir -p chromium
cd chromium

# 10. Generate docker-compose.yaml
cat > docker-compose.yaml <<EOF
services:
  chromium:
    image: lscr.io/linuxserver/chromium:latest
    container_name: chromium
    security_opt:
      - seccomp:unconfined
    environment:
      - CUSTOM_USER=${CHROMIUM_USER}
      - PASSWORD=${CHROMIUM_PASS}
      - PUID=1000
      - PGID=1000
      - TZ=${TZ}
      - CHROME_CLI=about:blank
    volumes:
      - /root/chromium/config:/config
    ports:
      - "3011:3001"  # HTTPS only
    shm_size: "2gb"
    restart: unless-stopped
EOF
success "docker-compose.yaml generated."

# 11. Add user to docker group
log "Adding current user to docker group..."
sudo usermod -aG docker $USER

# 12. Start Chromium container
log "Starting Chromium container..."
sudo docker compose up -d
success "Chromium container started."

# 13. Detect VPS Public IP
log "Detecting public VPS IP address..."
VPS_IP=$(curl -s ifconfig.me)
if [[ -z "$VPS_IP" ]]; then
    VPS_IP=$(curl -s ipinfo.io/ip)
fi
if [[ -z "$VPS_IP" ]]; then
    warn "Could not determine public IP. Using local IP."
    VPS_IP=$(hostname -I | awk '{print $1}')
fi

# 14. Show URLs
log "Access Chromium at:"
echo -e "${GREEN}https://${VPS_IP}:3011/${NC}"
echo -e "${CYAN}http://${VPS_IP}:3010/${NC} (if exposed)${NC}"

success "Setup complete."
