require 'json'
require_relative 'database'

class MetrcMcpServer
  def initialize
    @db = MetrcDatabase.new
  end

  def run
    STDERR.puts "🌿 Starting METRC MCP Server..."
    
    loop do
      input = STDIN.gets
      break if input.nil?
      
      begin
        request = JSON.parse(input.strip)
        response = handle_request(request)
        if response  # Don't output nil responses (for notifications)
          puts JSON.generate(response)
          STDOUT.flush
        end
      rescue JSON::ParserError => e
        error_response = {
          jsonrpc: "2.0",
          id: 1,
          error: {
            code: -32700,
            message: "Parse error: #{e.message}"
          }
        }
        puts JSON.generate(error_response)
        STDOUT.flush
      rescue => e
        error_response = {
          jsonrpc: "2.0", 
          id: request&.dig("id") || 1,
          error: {
            code: -32603,
            message: "Internal error: #{e.message}"
          }
        }
        puts JSON.generate(error_response)
        STDOUT.flush
      end
    end
  end

  private

  def handle_request(request)
    method = request["method"]
    id = request["id"]
    params = request["params"] || {}

    case method
    when "initialize"
      handle_initialize(id, params)
    when "notifications/initialized"
      # No response needed for notifications
      return nil
    when "resources/list"
      handle_resources_list(id)
    when "resources/read"
      handle_resources_read(id, params)
    when "tools/list"
      handle_tools_list(id)
    when "tools/call"
      handle_tools_call(id, params)
    when "prompts/list"
      handle_prompts_list(id)
    else
      {
        jsonrpc: "2.0",
        id: id || 1,
        error: {
          code: -32601,
          message: "Method not found: #{method}"
        }
      }
    end
  end

  def handle_initialize(id, params)
    {
      jsonrpc: "2.0",
      id: id,
      result: {
        protocolVersion: "2024-11-05",
        capabilities: {
          resources: {},
          tools: {}
        },
        serverInfo: {
          name: "metrc-mcp-server",
          version: "1.0.0"
        }
      }
    }
  end

  def handle_resources_list(id)
    resources = []
    
    # Add state resources
    @db.get_states.each do |state|
      resources << {
        uri: "metrc://states/#{state}",
        name: "State #{state}",
        description: "METRC documentation for #{state}",
        mimeType: "application/json"
      }
    end

    # Add topic resources for each state
    @db.get_states.each do |state|
      @db.get_topics(state).each do |topic|
        resources << {
          uri: "metrc://states/#{state}/topics/#{topic}",
          name: "#{state} - #{topic}",
          description: "#{topic} documentation for #{state}",
          mimeType: "text/markdown"
        }
      end
    end

    {
      jsonrpc: "2.0",
      id: id,
      result: {
        resources: resources
      }
    }
  end

  def handle_resources_read(id, params)
    uri = params["uri"]
    
    unless uri
      return {
        jsonrpc: "2.0",
        id: id,
        error: {
          code: -32602,
          message: "Missing required parameter: uri"
        }
      }
    end

    # Parse URI: metrc://states/CA/topics/packages
    if uri.match(/^metrc:\/\/states\/([A-Z]{2})\/topics\/(.+)$/)
      state = $1
      topic = $2
      
      sections = @db.get_sections_by_state_topic(state, topic)
      content = sections.map { |s| s['content'] }.join("\n\n---\n\n")
      
      {
        jsonrpc: "2.0",
        id: id,
        result: {
          contents: [
            {
              uri: uri,
              mimeType: "text/markdown",
              text: content
            }
          ]
        }
      }
    elsif uri.match(/^metrc:\/\/states\/([A-Z]{2})$/)
      state = $1
      topics = @db.get_topics(state)
      
      {
        jsonrpc: "2.0",
        id: id,
        result: {
          contents: [
            {
              uri: uri,
              mimeType: "application/json",
              text: JSON.pretty_generate({
                state: state,
                topics: topics,
                description: "Available METRC documentation topics for #{state}"
              })
            }
          ]
        }
      }
    else
      {
        jsonrpc: "2.0",
        id: id,
        error: {
          code: -32602,
          message: "Invalid URI format: #{uri}"
        }
      }
    end
  end

  def handle_prompts_list(id)
    {
      jsonrpc: "2.0",
      id: id,
      result: {
        prompts: []
      }
    }
  end

  def handle_tools_list(id)
    {
      jsonrpc: "2.0",
      id: id,
      result: {
        tools: [
          {
            name: "search_metrc_docs",
            description: "Search METRC cannabis compliance documentation across all states",
            inputSchema: {
              type: "object",
              properties: {
                query: {
                  type: "string",
                  description: "Search query (e.g., 'packages', 'harvest', 'lab tests')"
                },
                state: {
                  type: "string",
                  description: "Optional: Filter by specific state (e.g., 'CA', 'CO')",
                  pattern: "^[A-Z]{2}$"
                },
                topic: {
                  type: "string",
                  description: "Optional: Filter by topic (e.g., 'packages', 'plants', 'harvests')"
                },
                limit: {
                  type: "integer",
                  description: "Maximum number of results (default: 20)",
                  minimum: 1,
                  maximum: 100
                }
              },
              required: ["query"]
            }
          },
          {
            name: "get_metrc_endpoint",
            description: "Find documentation for a specific METRC API endpoint",
            inputSchema: {
              type: "object",
              properties: {
                path: {
                  type: "string",
                  description: "API endpoint path (e.g., '/packages/v1/active', '/harvests/v2')"
                }
              },
              required: ["path"]
            }
          },
          {
            name: "list_states",
            description: "Get list of all available states in the METRC documentation",
            inputSchema: {
              type: "object",
              properties: {},
              additionalProperties: false
            }
          }
        ]
      }
    }
  end

  def handle_tools_call(id, params)
    tool_name = params["name"]
    arguments = params["arguments"] || {}

    case tool_name
    when "search_metrc_docs"
      query = arguments["query"]
      return error_response(id, "Missing required argument: query") unless query

      results = @db.search(
        query,
        state: arguments["state"],
        topic: arguments["topic"],
        limit: arguments["limit"] || 20
      )

      {
        jsonrpc: "2.0",
        id: id,
        result: {
          content: [
            {
              type: "text",
              text: format_search_results(results, query)
            }
          ]
        }
      }

    when "get_metrc_endpoint"
      path = arguments["path"]
      return error_response(id, "Missing required argument: path") unless path

      results = @db.get_by_endpoint(path)
      
      {
        jsonrpc: "2.0",
        id: id,
        result: {
          content: [
            {
              type: "text",
              text: format_endpoint_results(results, path)
            }
          ]
        }
      }

    when "list_states"
      states = @db.get_states
      
      {
        jsonrpc: "2.0",
        id: id,
        result: {
          content: [
            {
              type: "text",
              text: "Available METRC states: #{states.join(', ')}\n\nTotal: #{states.length} states"
            }
          ]
        }
      }

    else
      error_response(id, "Unknown tool: #{tool_name}")
    end
  end

  def error_response(id, message)
    {
      jsonrpc: "2.0",
      id: id || 1,
      error: {
        code: -32602,
        message: message
      }
    }
  end

  def format_search_results(results, query)
    if results.empty?
      "No results found for query: '#{query}'"
    else
      output = "# Search Results for '#{query}'\n\n"
      output += "Found #{results.length} result(s):\n\n"
      
      results.each_with_index do |result, i|
        output += "## #{i + 1}. #{result['title']} (#{result['state']})\n"
        output += "**Topic:** #{result['topic']}\n"
        output += "**File:** #{result['filename']}\n\n"
        
        # Show first 300 chars of content
        content_preview = result['content'].to_s[0, 300]
        content_preview += "..." if result['content'].to_s.length > 300
        output += "#{content_preview}\n\n"
        
        if result['endpoints'] && !result['endpoints'].empty?
          output += "**Endpoints:** #{result['endpoints'].join(', ')}\n\n"
        end
        
        output += "---\n\n"
      end
      
      output
    end
  end

  def format_endpoint_results(results, path)
    if results.empty?
      "No documentation found for endpoint: #{path}"
    else
      output = "# METRC API Endpoint Documentation\n\n"
      output += "**Endpoint:** #{path}\n\n"
      output += "Found #{results.length} documentation section(s):\n\n"
      
      results.each_with_index do |result, i|
        output += "## #{i + 1}. #{result['title']} (#{result['state']})\n\n"
        output += result['content']
        output += "\n\n---\n\n"
      end
      
      output
    end
  end
end