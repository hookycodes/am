#!/bin/bash
# ============================================================================
# Let's Encrypt SSL Certificate Setup for Archivematica
# ============================================================================
#
# This script sets up automatic SSL certificates from Let's Encrypt using
# Certbot. Requires:
#   - Domain name and DNS access
#   - Port 80 accessible from the internet (for ACME challenge)
#   - certbot installed: sudo apt-get install certbot
#
# Usage:
#   ./scripts/setup-letsencrypt.sh domain.example.com admin@example.com
#

set -e

DOMAIN="${1:-}"
EMAIL="${2:-}"
CERTS_DIR="./secrets/certs"

if [ -z "$DOMAIN" ] || [ -z "$EMAIL" ]; then
    echo "Usage: $0 <domain> <email>"
    echo ""
    echo "Example:"
    echo "  $0 archivematica.example.com admin@example.com"
    echo ""
    exit 1
fi

echo "=========================================="
echo "Let's Encrypt SSL Setup"
echo "=========================================="
echo "Domain:  $DOMAIN"
echo "Email:   $EMAIL"
echo ""

# Check if certbot is installed
if ! command -v certbot &> /dev/null; then
    echo "Error: certbot is not installed"
    echo "Install with: sudo apt-get install certbot"
    exit 1
fi

# Create certs directory
mkdir -p "$CERTS_DIR"

# Check if certificate already exists
if [ -f "$CERTS_DIR/server.crt" ] && [ -f "$CERTS_DIR/server.key" ]; then
    echo "Certificate already exists at $CERTS_DIR"
    read -p "Renew certificate? (y/N) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "Aborted."
        exit 0
    fi
    CERTBOT_CMD="renew"
else
    CERTBOT_CMD="certonly --standalone"
fi

echo "Requesting certificate from Let's Encrypt..."
echo ""

# Request certificate
sudo certbot "$CERTBOT_CMD" \
    --agree-tos \
    --non-interactive \
    --email "$EMAIL" \
    --domain "$DOMAIN"

if [ $? -ne 0 ]; then
    echo "Error: Failed to obtain certificate"
    exit 1
fi

# Copy certificates to our certs directory
LETSENCRYPT_CERTS="/etc/letsencrypt/live/$DOMAIN"

if [ ! -d "$LETSENCRYPT_CERTS" ]; then
    echo "Error: Certificate directory not found: $LETSENCRYPT_CERTS"
    exit 1
fi

echo ""
echo "Copying certificates..."
sudo cp "$LETSENCRYPT_CERTS/privkey.pem" "$CERTS_DIR/server.key"
sudo cp "$LETSENCRYPT_CERTS/fullchain.pem" "$CERTS_DIR/server.crt"
sudo chown "$USER:$USER" "$CERTS_DIR/server.key"
sudo chmod 600 "$CERTS_DIR/server.key"

echo ""
echo "=========================================="
echo "✓ Certificate setup completed!"
echo "=========================================="
echo ""
echo "Next steps:"
echo ""
echo "1. Update .env file:"
echo "   NGINX_SSL_TYPE=letsencrypt"
echo "   NGINX_HTTPS_ENABLED=true"
echo "   NGINX_SERVER_NAME=$DOMAIN"
echo "   LETSENCRYPT_EMAIL=$EMAIL"
echo ""
echo "2. Configure automatic renewal:"
echo "   sudo systemctl enable certbot.timer"
echo "   sudo systemctl start certbot.timer"
echo ""
echo "   Or manually renew with:"
echo "   sudo certbot renew"
echo ""
echo "3. Restart Archivematica:"
echo "   docker compose down"
echo "   docker compose up -d"
echo ""
echo "4. Access at: https://$DOMAIN"
echo ""

# Configure renewal hook
echo ""
echo "Setting up automatic renewal with Docker restart..."

RENEWAL_HOOK_DIR="/etc/letsencrypt/renewal-hooks/post"
RENEWAL_SCRIPT="$RENEWAL_HOOK_DIR/archivematica-restart.sh"

if [ -d "$RENEWAL_HOOK_DIR" ]; then
    sudo tee "$RENEWAL_SCRIPT" > /dev/null <<'EOF'
#!/bin/bash
# Restart Docker containers when certificate is renewed
cd /path/to/am-production
docker compose restart nginx
EOF
    
    # Update the path in the script
    SCRIPT_PATH="$(pwd)"
    sudo sed -i "s|/path/to/am-production|$SCRIPT_PATH|g" "$RENEWAL_SCRIPT"
    sudo chmod +x "$RENEWAL_SCRIPT"
    
    echo "✓ Renewal hook configured"
fi
