#!/usr/bin/env bash
set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_RAW_BASE="https://raw.githubusercontent.com/CJSloth/labpowerscript/refs/heads/main/lab_power/Linux"
INFO_ONLY=0

if [ "${1:-}" = "--info" ] || [ "${1:-}" = "info" ]; then
  INFO_ONLY=1
fi

print_network_info() {
  local phys_iface local_ip vpn_ip mac_addr
  phys_iface=$(ip -o link show | awk -F': ' '{print $2}' | grep -E '^(en|eth)' | grep -vE '(docker|veth|virbr|tailscale)' | head -n 1 || true)
  local_ip=$(ip -4 addr show | grep -vE '127\.0\.0\.1|docker|veth|virbr|tailscale' | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | head -n 1 || true)
  vpn_ip=$(ip -4 addr show tailscale0 2>/dev/null | grep -oP '(?<=inet\s)\d+(\.\d+){3}' || true)
  [ -z "$vpn_ip" ] && vpn_ip="None / Not Connected"
  [ -z "$local_ip" ] && local_ip="Not Assigned"

  if [ -n "$phys_iface" ]; then
    mac_addr=$(ip link show "$phys_iface" | awk '/link\/ether/ {print $2; exit}')
  else
    mac_addr=$(ip link show | awk '/state UP/{getline; if ($0 ~ /link\/ether/) {print $2; exit}}')
  fi
  [ -z "$mac_addr" ] && mac_addr="Not Found"

  echo ""
  echo "--------------------------------------------------------"
  echo "              DEVICE NETWORK DETAILS"
  echo "--------------------------------------------------------"
  echo -e " Interface        : ${phys_iface:-Auto}"
  echo -e " Local IP Address : \033[32m$local_ip\033[0m"
  echo -e " VPN IP Address   : \033[33m$vpn_ip\033[0m"
  echo -e " MAC Address      : \033[36m$mac_addr\033[0m"
  echo "--------------------------------------------------------"
  echo "Type these details directly into your app."
  echo ""
}

if [ "$INFO_ONLY" -eq 1 ]; then
  print_network_info
  exit 0
fi

if [ "$EUID" -ne 0 ]; then
  exec sudo "$0" "$@"
fi

echo "Installing Lab Power Listener & Configuring Wake-on-LAN..."

# 1. Strip Windows CRLF line endings from local scripts if present
sed -i 's/\r$//' "$SCRIPT_DIR/setup.sh" "$SCRIPT_DIR/listener.py" 2>/dev/null || true

# 2. Ensure listener.py is available locally or downloaded from GitHub
mkdir -p /opt/labpower
if [ -f "$SCRIPT_DIR/listener.py" ]; then
  cp "$SCRIPT_DIR/listener.py" /opt/labpower/listener.py
elif command -v curl >/dev/null 2>&1; then
  curl -fsSL "$REPO_RAW_BASE/listener.py" -o /opt/labpower/listener.py
elif command -v wget >/dev/null 2>&1; then
  wget -qO /opt/labpower/listener.py "$REPO_RAW_BASE/listener.py"
else
  echo "Error: listener.py not found locally and neither curl nor wget is installed."
  exit 1
fi
sed -i 's/\r$//' /opt/labpower/listener.py 2>/dev/null || true
chmod +x /opt/labpower/listener.py

# 3. Configure Wake-on-LAN on primary physical Ethernet interface
PHYS_IFACE=$(ip -o link show | awk -F': ' '{print $2}' | grep -E '^(en|eth)' | grep -vE '(docker|veth|virbr|tailscale)' | head -n 1 || true)
if [ -n "$PHYS_IFACE" ]; then
  if command -v apt-get >/dev/null 2>&1; then
    apt-get update -qq >/dev/null 2>&1 && apt-get install -y ethtool >/dev/null 2>&1 || true
  fi
  command -v ethtool >/dev/null 2>&1 && ethtool -s "$PHYS_IFACE" wol g >/dev/null 2>&1 || true

  cat << EOF > /etc/systemd/system/wol.service
[Unit]
Description=Enable Wake-on-LAN on $PHYS_IFACE
After=network.target

[Service]
Type=oneshot
ExecStart=/sbin/ethtool -s $PHYS_IFACE wol g

[Install]
WantedBy=basic.target
EOF
  systemctl daemon-reload
  systemctl enable wol.service >/dev/null 2>&1 || true
  systemctl start wol.service >/dev/null 2>&1 || true
fi

# 4. Allow passwordless shutdown commands for sudo users
cat << 'EOF' > /etc/sudoers.d/labpower-shutdown
%sudo ALL=(ALL) NOPASSWD: /sbin/poweroff, /sbin/shutdown, /usr/sbin/shutdown
EOF
chmod 0440 /etc/sudoers.d/labpower-shutdown

# 5. Create and start systemd background listener service
cat << 'EOF' > /etc/systemd/system/labpower-listener.service
[Unit]
Description=Lab Power Control Listener Service
After=network.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 /opt/labpower/listener.py
Restart=always
RestartSec=2
User=root

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable labpower-listener.service >/dev/null 2>&1
systemctl restart labpower-listener.service

# 6. Open port 8080 if UFW or firewalld is active
if command -v ufw >/dev/null 2>&1; then
  ufw allow 8080/tcp >/dev/null 2>&1 || true
fi
if command -v firewall-cmd >/dev/null 2>&1; then
  firewall-cmd --add-port=8080/tcp --permanent >/dev/null 2>&1 || true
  firewall-cmd --reload >/dev/null 2>&1 || true
fi

echo ""
echo "========================================================"
echo "Setup complete! Listener & WoL configured on Linux."
echo "Tip: Run 'sudo ./setup.sh --info' anytime to view IP/MAC."
echo "========================================================"
print_network_info
