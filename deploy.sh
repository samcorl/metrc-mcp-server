#!/bin/bash

# Deploy METRC MCP Server to metrc.ai
# Usage: ./deploy.sh

SERVER="ubuntu@metrc.ai"
REMOTE_DIR="/var/www/vhosts/metrc.ai"

echo "🚀 Deploying METRC MCP Server to $SERVER..."

# Create remote directory
ssh $SERVER "sudo mkdir -p $REMOTE_DIR/mcp && sudo chown ubuntu:www-data $REMOTE_DIR/mcp"

# Copy application files
echo "📁 Copying application files..."
scp -r bin/ lib/ config/ Gemfile Gemfile.lock $SERVER:$REMOTE_DIR/mcp/

# Copy data directory if it exists
if [ -d "data" ]; then
    echo "📊 Copying database..."
    scp -r data/ $SERVER:$REMOTE_DIR/mcp/
fi

# Install dependencies and setup service
ssh $SERVER << 'EOF'
cd /var/www/vhosts/metrc.ai/mcp

# Install Ruby and dependencies
sudo apt-get update
sudo apt-get install -y ruby ruby-dev build-essential sqlite3 libsqlite3-dev

# Install bundler and gems
sudo gem install bundler
bundle install --deployment --without development test

# Create systemd service
sudo tee /etc/systemd/system/metrc-mcp-server.service > /dev/null << 'SERVICE'
[Unit]
Description=METRC MCP HTTP Server
After=network.target

[Service]
Type=simple
User=www-data
WorkingDirectory=/var/www/vhosts/metrc.ai/mcp
ExecStart=/usr/bin/ruby bin/mcp_http_server
Restart=always
RestartSec=10
Environment=RACK_ENV=production

[Install]
WantedBy=multi-user.target
SERVICE

# Set permissions
sudo chown -R ubuntu:www-data /var/www/vhosts/metrc.ai/mcp

# Enable and start service
sudo systemctl daemon-reload
sudo systemctl enable metrc-mcp-server
sudo systemctl start metrc-mcp-server

echo "✅ Deployment complete!"
echo "📊 Service status:"
sudo systemctl status metrc-mcp-server --no-pager
echo ""
echo "🌐 Your MCP server URL: https://www.metrc.ai/mcp"
EOF

echo "🎉 Deployment finished! Update your .dxt file with the server URL."