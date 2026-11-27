#!/usr/bin/env bash
if [ "$EUID" -ne 0 ]; then
  echo "Please run with sudo (sudo ./setup.sh)"
  exit 1
fi

echo "Installing Lab Power Listener & Configuring Wake-on-LAN..."

# 1. Automatically strip Windows line endings (\r) from installer files
sed -i 's/\r$//' "$(dirname "$0")/setup.sh" 2>/dev/null
sed -i 's/\r$//' "$(dirname "$0")/listener.py" 2>/dev/null

# 2. Filter out Docker, veth, virbr, and Tailscale virtual interfaces to target physical Ethernet
PHYS_IFACE=$(ip -o link show | awk -F': ' '{print $2}' | grep -E '^(en|eth)' | grep -vE '(docker|veth|virbr|tailscale)' | head -n 1)

if [ -n "$PHYS_IFACE" ]; then
  if command -v apt-get > /dev/null 2>&1; then
    apt-get update -qq && apt-get install -y ethtool -qq > /dev/null 2>&1
  fi
  ethtool -s "$PHYS_IFACE" wol g 2>/dev/null

  # Create persistent systemd service so WoL settings persist across reboot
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
  systemctl enable wol.service > /dev/null 2>&1
  systemctl start wol.service > /dev/null 2>&1
fi

# 3. Create target directory and copy Python listener script
mkdir -p /opt/labpower
cp "$(dirname "$0")/listener.py" /opt/labpower/listener.py
chmod +x /opt/labpower/listener.py

# 4. Configure passwordless shutdown permissions in sudoers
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
User=root

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable labpower-listener.service
systemctl restart labpower-listener.service

# 6. Automatically configure active firewalls (UFW / Firewalld)
if command -v ufw > /dev/null 2>&1; then
  ufw allow 8080/tcp > /dev/null 2>&1
fi
if command -v firewall-cmd > /dev/null 2>&1; then
  firewall-cmd --add-port=8080/tcp --permanent > /dev/null 2>&1
  firewall-cmd --reload > /dev/null 2>&1
fi

echo ""
echo "========================================================"
echo "Setup complete! Listener & WoL configured on Linux."
echo "========================================================"
echo ""
echo "--------------------------------------------------------"
echo "              DEVICE NETWORK DETAILS"
echo "--------------------------------------------------------"

# Extract physical LAN IP by ignoring docker/veth/virbr/tailscale interfaces
LOCAL_IP=$(ip -4 addr show | grep -vE '127\.0\.0\.1|docker|veth|virbr|tailscale' | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | head -n 1)
VPN_IP=$(ip -4 addr show tailscale0 2>/dev/null | grep -oP '(?<=inet\s)\d+(\.\d+){3}' || echo "None / Not Connected")

if [ -n "$PHYS_IFACE" ]; then
  MAC_ADDR=$(ip link show "$PHYS_IFACE" | grep link/ether | awk '{print $2}')
else
  MAC_ADDR=$(ip link show | grep -A 1 'state UP' | grep link/ether | awk '{print $2}' | head -n 1)
fi

echo -e " Local IP Address : \033[32m$LOCAL_IP\033[0m"
echo -e " VPN IP Address   : \033[33m$VPN_IP\033[0m"
echo -e " MAC Address      : \033[36m$MAC_ADDR\033[0m"
echo "--------------------------------------------------------"
echo "Type these details directly into your app."
echo ""