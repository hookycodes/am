#!/bin/bash
# Initialize Storage Service database and ensure archivematica user has proper permissions
# This script is run automatically by MySQL on first startup

set -e

echo "Initializing Storage Service database and user permissions..."

# Create archivematica user and set up privileges
mysql -u root -p"$MYSQL_ROOT_PASSWORD" <<EOF
-- Create archivematica user if it doesn't exist
CREATE USER IF NOT EXISTS '${MYSQL_USER}'@'%' IDENTIFIED BY '${MYSQL_PASSWORD}';

-- Create Storage Service database with proper charset
CREATE DATABASE IF NOT EXISTS \`SS\` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- Grant privileges on MCP database (for MCPServer, MCPClient, Dashboard)
GRANT ALL PRIVILEGES ON \`${MYSQL_DATABASE:-MCP}\`.* TO '${MYSQL_USER}'@'%' WITH GRANT OPTION;

-- Grant privileges on Storage Service database
GRANT ALL PRIVILEGES ON \`SS\`.* TO '${MYSQL_USER}'@'%' WITH GRANT OPTION;

-- Flush privileges to ensure they take effect immediately
FLUSH PRIVILEGES;
EOF

echo "✓ Storage Service database initialized"
echo "✓ Archivematica user created/verified"
echo "✓ Privileges granted on MCP and SS databases"
