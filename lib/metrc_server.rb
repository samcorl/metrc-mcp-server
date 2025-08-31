require 'sinatra/base'
require 'json'
require_relative 'database'
require_relative 'resources/search'
require_relative 'resources/states'
require_relative 'resources/endpoints'

class MetrcServer < Sinatra::Base
  set :port, 3333
  set :bind, '0.0.0.0'
  
  def initialize
    super
    @db = MetrcDatabase.new
    @search_resource = SearchResource.new(@db)
    @states_resource = StatesResource.new(@db)
    @endpoints_resource = EndpointsResource.new(@db)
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
  
  # MCP Server Status
  get '/' do
    stats = @db.stats
    {
      name: 'METRC MCP Server',
      version: '1.0.0',
      description: 'Model Context Protocol server for METRC cannabis compliance documentation',
      stats: stats,
      resources: [
        'GET /search?q=query&state=XX&topic=topic',
        'GET /states',
        'GET /topics?state=XX',
        'GET /endpoint?path=/packages/v1/active',
        'GET /section?state=XX&filename=file'
      ]
    }.to_json
  end
  
  # Search across all documentation
  get '/search' do
    query = params[:q] || params[:query]
    halt 400, { error: 'Query parameter required' }.to_json unless query
    
    results = @search_resource.search(
      query: query,
      state: params[:state],
      topic: params[:topic],
      limit: (params[:limit] || 20).to_i
    )
    
    {
      query: query,
      filters: {
        state: params[:state],
        topic: params[:topic]
      },
      results: results,
      count: results.length
    }.to_json
  end
  
  # List all available states
  get '/states' do
    states = @states_resource.list_states
    {
      states: states,
      count: states.length
    }.to_json
  end
  
  # List topics for a state (or all topics)
  get '/topics' do
    topics = @states_resource.list_topics(params[:state])
    {
      state: params[:state],
      topics: topics,
      count: topics.length
    }.to_json
  end
  
  # Find documentation for specific API endpoint
  get '/endpoint' do
    path = params[:path]
    halt 400, { error: 'Path parameter required' }.to_json unless path
    
    results = @endpoints_resource.find_by_path(path)
    {
      endpoint: path,
      results: results,
      count: results.length
    }.to_json
  end
  
  # Get specific section
  get '/section' do
    state = params[:state]
    filename = params[:filename]
    
    halt 400, { error: 'State and filename required' }.to_json unless state && filename
    
    section = @db.get_section(state, filename)
    halt 404, { error: 'Section not found' }.to_json unless section
    
    section.to_json
  end
  
  # Health check
  get '/health' do
    {
      status: 'ok',
      timestamp: Time.now.iso8601,
      database: File.exist?(MetrcDatabase::DB_PATH) ? 'connected' : 'missing'
    }.to_json
  end
  
  # Database stats
  get '/stats' do
    @db.stats.to_json
  end
  
  # Handle 404s
  not_found do
    {
      error: 'Not found',
      available_endpoints: [
        'GET /',
        'GET /search?q=query',
        'GET /states',
        'GET /topics',
        'GET /endpoint?path=endpoint',
        'GET /section?state=XX&filename=file',
        'GET /health',
        'GET /stats'
      ]
    }.to_json
  end
  
  # Handle errors
  error do
    {
      error: 'Internal server error',
      message: env['sinatra.error'].message
    }.to_json
  end
end