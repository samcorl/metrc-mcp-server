# METRC MCP Server Deployment

## Quick Deploy to EC2

1. **Run deployment script:**
   ```bash
   ./deploy.sh ubuntu@your-ec2-server.com
   ```

2. **Update Desktop Extension:**
   - Edit `metrc-mcp-connector.dxt` 
   - Replace `https://your-server.com/mcp` with `http://YOUR_EC2_IP:3333/mcp`

3. **Share with users:**
   - Send them the updated `.dxt` file
   - They drag & drop it into Claude Desktop
   - Done!

## Manual Steps (if needed)

```bash
# On your EC2 server:
sudo systemctl status metrc-mcp-server    # Check status
sudo systemctl restart metrc-mcp-server   # Restart
sudo journalctl -u metrc-mcp-server -f    # View logs
```

## Nginx Setup (optional)

Add to your nginx config for HTTPS:
```nginx
location /mcp {
    proxy_pass http://localhost:3333/mcp;
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
}
```