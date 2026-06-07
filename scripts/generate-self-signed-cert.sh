#!/bin/bash
# ============================================================================
# Generate Self-Signed SSL Certificate for Archivematica
# ============================================================================
#
# Usage:
#   ./scripts/generate-self-signed-cert.sh
#   ./scripts/generate-self-signed-cert.sh archivematica.example.com 365
#
# This script generates a self-signed SSL certificate for testing and
# development. For production, use Let's Encrypt instead.
#

set -e

# Configuration
DOMAIN="${1:-archivematica.example.com}"
DAYS="${2:-365}"
CERTS_DIR="./secrets/certs"
KEY_FILE="$CERTS_DIR/server.key"
CERT_FILE="$CERTS_DIR/server.crt"

echo "=========================================="
echo "Self-Signed Certificate Generation"
echo "=========================================="
echo "Domain:       $DOMAIN"
echo "Duration:     $DAYS days"
echo "Key file:     $KEY_FILE"
echo "Cert file:    $CERT_FILE"
echo ""

# Create secrets directory if it doesn't exist
mkdir -p "$CERTS_DIR"

# Check if certificate already exists
if [ -f "$CERT_FILE" ] && [ -f "$KEY_FILE" ]; then
    read -p "Certificate already exists. Overwrite? (y/N) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "Aborted."
        exit 0
    fi
fi

# Generate self-signed certificate
echo "Generating self-signed certificate..."
openssl req -x509 -newkey rsa:4096 -keyout "$KEY_FILE" -out "$CERT_FILE" \
    -days "$DAYS" -nodes \
    -subj "/CN=$DOMAIN/O=Archivematica/C=US"

# Set proper permissions
chmod 600 "$KEY_FILE"
chmod 644 "$CERT_FILE"

echo ""
echo "✓ Certificate generated successfully!"
echo ""
echo "To use this certificate:"
echo "  1. Set in .env:"
echo "     NGINX_SSL_TYPE=self-signed"
echo "     NGINX_HTTPS_ENABLED=true"
echo "     NGINX_SERVER_NAME=$DOMAIN"
echo ""
echo "  2. Run: docker compose up -d"
echo ""
echo "  3. Access at: https://$DOMAIN"
echo ""
echo "⚠  WARNING: Self-signed certificates will trigger browser warnings!"
echo "⚠  For production, use Let's Encrypt instead."
echo ""

# Show certificate info
echo "Certificate details:"
openssl x509 -in "$CERT_FILE" -text -noout | grep -E "Subject:|Issuer:|Not Before|Not After|Public-Key"
