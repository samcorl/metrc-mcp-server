class EndpointsResource
  def initialize(database)
    @db = database
  end
  
  def find_by_path(path)
    # Normalize the path
    normalized_path = normalize_path(path)
    
    results = @db.get_by_endpoint(normalized_path)
    
    results.map do |result|
      {
        id: result['id'],
        state: result['state'],
        topic: result['topic'],
        filename: result['filename'],
        title: result['title'],
        http_methods: result['http_methods'],
        endpoints: result['endpoints'],
        matching_endpoints: find_matching_endpoints(result['endpoints'], normalized_path),
        keywords: result['keywords'],
        url: "/section?state=#{result['state']}&filename=#{result['filename']}"
      }
    end.sort_by { |r| [r[:state], exact_match_score(r[:matching_endpoints], normalized_path)] }
  end
  
  def list_all_endpoints
    # Get all unique endpoints across all documentation
    all_sections = @db.search('*', limit: 10000) # Get all sections
    
    endpoints = {}
    all_sections.each do |section|
      section['endpoints'].each do |endpoint|
        normalized = normalize_path(endpoint)
        endpoints[normalized] ||= {
          path: normalized,
          states: Set.new,
          methods: Set.new,
          topics: Set.new,
          count: 0
        }
        
        endpoints[normalized][:states].add(section['state'])
        endpoints[normalized][:topics].add(section['topic'])
        section['http_methods'].each { |method| endpoints[normalized][:methods].add(method) }
        endpoints[normalized][:count] += 1
      end
    end
    
    # Convert sets to arrays and sort
    endpoints.values.map do |ep|
      {
        path: ep[:path],
        states: ep[:states].to_a.sort,
        methods: ep[:methods].to_a.sort,
        topics: ep[:topics].to_a.sort,
        count: ep[:count]
      }
    end.sort_by { |ep| ep[:path] }
  end
  
  private
  
  def normalize_path(path)
    # Remove leading/trailing slashes and normalize
    path.strip.gsub(/^\/+|\/+$/, '').downcase
  end
  
  def find_matching_endpoints(endpoints, search_path)
    endpoints.select do |endpoint|
      normalized_endpoint = normalize_path(endpoint)
      normalized_endpoint.include?(search_path) || search_path.include?(normalized_endpoint)
    end
  end
  
  def exact_match_score(matching_endpoints, search_path)
    # Return a score where exact matches get 0 (highest priority)
    return 0 if matching_endpoints.any? { |ep| normalize_path(ep) == search_path }
    return 1 if matching_endpoints.any? { |ep| normalize_path(ep).include?(search_path) }
    return 2 if matching_endpoints.any? { |ep| search_path.include?(normalize_path(ep)) }
    3 # Lowest priority
  end
end