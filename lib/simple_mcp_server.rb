require 'json'
require 'sinatra/base'
require_relative 'database'

class SimpleMcpServer < Sinatra::Base
  set :port, 3333
  set :bind, '0.0.0.0'
  
  def initialize
    super
    @db = MetrcDatabase.new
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
  
  post '/mcp' do
    request_body = request.body.read
    
    begin
      mcp_request = JSON.parse(request_body)
      mcp_response = handle_mcp_request(mcp_request)
      
      if mcp_response
        mcp_response.to_json
      else
        status 204
      end
    rescue JSON::ParserError => e
      status 400
      { error: "Parse error: #{e.message}" }.to_json
    rescue => e
      status 500
      { error: "Internal error: #{e.message}" }.to_json
    end
  end
  
  get '/health' do
    { status: 'ok', timestamp: Time.now.iso8601 }.to_json
  end
  
  private
  
  def handle_mcp_request(request)
    method = request["method"]
    id = request["id"]
    params = request["params"] || {}

    case method
    when "initialize"
      {
        jsonrpc: "2.0",
        id: id,
        result: {
          protocolVersion: "2024-11-05",
          capabilities: { tools: {} },
          serverInfo: { name: "metrc-mcp-server", version: "1.0.0" }
        }
      }
    when "notifications/initialized"
      nil
    when "tools/list"
      {
        jsonrpc: "2.0",
        id: id,
        result: {
          tools: [{
            name: "search_metrc_docs",
            description: "Search METRC cannabis compliance documentation",
            inputSchema: {
              type: "object",
              properties: {
                query: { type: "string", description: "Search query" }
              },
              required: ["query"]
            }
          }]
        }
      }
    when "tools/call"
      query = params.dig("arguments", "query")
      return error_response(id, "Missing query") unless query
      
      results = @db.search(query, limit: 10)
      content = results.map { |r| "**#{r['title']}** (#{r['state']})\n#{r['content'][0, 200]}..." }.join("\n\n")
      
      {
        jsonrpc: "2.0",
        id: id,
        result: {
          content: [{ type: "text", text: content }]
        }
      }
    else
      error_response(id, "Method not found: #{method}")
    end
  end
  
  def error_response(id, message)
    {
      jsonrpc: "2.0",
      id: id || 1,
      error: { code: -32601, message: message }
    }
  end
end