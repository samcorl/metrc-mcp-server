class SearchResource
  def initialize(database)
    @db = database
  end
  
  def search(query:, state: nil, topic: nil, limit: 20)
    # Sanitize and prepare the FTS query
    fts_query = prepare_fts_query(query)
    
    results = @db.search(fts_query, state: state, topic: topic, limit: limit)
    
    # Add relevance scoring and formatting
    results.map do |result|
      {
        id: result['id'],
        state: result['state'],
        topic: result['topic'],
        filename: result['filename'],
        title: result['title'],
        snippet: generate_snippet(result['content'], query),
        keywords: result['keywords'],
        http_methods: result['http_methods'],
        endpoints: result['endpoints'],
        url: "/section?state=#{result['state']}&filename=#{result['filename']}"
      }
    end
  end
  
  private
  
  def prepare_fts_query(query)
    # Clean and prepare query for FTS5
    words = query.strip.split(/\s+/).map do |word|
      # Remove special characters that could break FTS
      clean_word = word.gsub(/[^\w]/, '')
      next if clean_word.empty? || clean_word.length < 2
      
      # Add wildcard for partial matching
      "#{clean_word}*"
    end.compact
    
    return query if words.empty?
    words.join(' ')
  end
  
  def generate_snippet(content, query, max_length: 200)
    # Find the first occurrence of any query word
    query_words = query.downcase.split(/\s+/)
    content_lower = content.downcase
    
    # Find the best position to start the snippet
    best_pos = 0
    query_words.each do |word|
      pos = content_lower.index(word.gsub(/[^\w]/, ''))
      if pos && (best_pos == 0 || pos < best_pos)
        best_pos = [pos - 50, 0].max
      end
    end
    
    # Extract snippet
    snippet = content[best_pos, max_length * 2]
    
    # Find sentence boundaries to avoid cutting mid-sentence
    if snippet.length < content.length - best_pos
      last_period = snippet.rindex('.')
      snippet = snippet[0, last_period + 1] if last_period
    end
    
    # Trim to max length
    if snippet.length > max_length
      snippet = snippet[0, max_length - 3] + '...'
    end
    
    # Highlight query terms (simple version)
    query_words.each do |word|
      word_clean = word.gsub(/[^\w]/, '')
      next if word_clean.empty?
      
      snippet.gsub!(/\b#{Regexp.escape(word_clean)}\b/i) do |match|
        "**#{match}**"
      end
    end
    
    snippet.strip
  end
end