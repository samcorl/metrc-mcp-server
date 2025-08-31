require 'sinatra/base'
require 'json'
require_relative 'mcp_server'

class MetrcMcpHttpServer < Sinatra::Base
  set :port, 3333
  set :bind, '0.0.0.0'
  
  def initialize
    super
    @mcp_server = MetrcMcpServer.new
  end
  
  before do
    content_type :json
    headers['Access-Control-Allow-Origin'] = '*'
    headers['Access-Control-Allow-Methods'] = 'GET, POST, OPTIONS'
    headers['Access-Control-Allow-Headers'] = 'Content-Type'
  end
  
  options '*' do
    200
  end
  
  # MCP over HTTP endpoint
  post '/mcp' do
    request_body = request.body.read
    
    begin
      mcp_request = JSON.parse(request_body)
      mcp_response = @mcp_server.send(:handle_request, mcp_request)
      
      if mcp_response
        mcp_response.to_json
      else
        status 204 # No content for notifications
      end
    rescue JSON::ParserError => e
      status 400
      {
        jsonrpc: "2.0",
        id: 1,
        error: {
          code: -32700,
          message: "Parse error: #{e.message}"
        }
      }.to_json
    rescue => e
      status 500
      {
        jsonrpc: "2.0",
        id: 1,
        error: {
          code: -32603,
          message: "Internal error: #{e.message}"
        }
      }.to_json
    end
  end
  
  # SSE endpoint for MCP over Server-Sent Events
  get '/sse' do
    content_type 'text/event-stream'
    headers['Cache-Control'] = 'no-cache'
    headers['Connection'] = 'keep-alive'
    
    stream do |out|
      out << "data: {\"type\":\"connection\",\"status\":\"connected\"}\n\n"
      loop do
        sleep 30
        out << "data: {\"type\":\"heartbeat\",\"timestamp\":\"#{Time.now.iso8601}\"}\n\n"
      end
    end
  end

  # Health check
  get '/health' do
    { status: 'ok', timestamp: Time.now.iso8601 }.to_json
  end
end