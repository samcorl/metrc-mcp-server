require_relative '../database'
require 'json'

class MarkdownImporter
  STATES = %w[
    AK AZ CA CO CT DC DE FL HI IL IN LA MA MD ME MI MN MO MT NV NM NY OH OK OR PA RI UT VA WA WV
  ]
  
  def initialize(source_dir)
    @source_dir = source_dir
    @db = MetrcDatabase.new
    @imported = 0
    @skipped = 0
    @errors = 0
  end
  
  def import_all
    puts "🌿 Starting METRC documentation import from #{@source_dir}"
    
    STATES.each do |state|
      import_state(state)
    end
    
    print_summary
  end
  
  def import_state(state)
    state_dir = File.join(@source_dir, state)
    sections_dir = File.join(state_dir, 'sections')
    
    unless Dir.exist?(sections_dir)
      puts "⚠️  No sections directory found for #{state}"
      return
    end
    
    puts "📂 Processing #{state}..."
    
    Dir.glob(File.join(sections_dir, '*.md')).each do |file_path|
      import_file(state, file_path)
    end
  end
  
  def import_file(state, file_path)
    filename = File.basename(file_path, '.md')
    
    begin
      content = File.read(file_path)
      
      # Skip if content is too small
      if content.strip.length < 200
        @skipped += 1
        return
      end
      
      # Extract metadata
      title = extract_title(content)
      topic = extract_topic(filename)
      keywords = extract_keywords(content)
      http_methods = extract_http_methods(content)
      endpoints = extract_endpoints(content)
      
      @db.insert_section(
        state: state,
        topic: topic,
        filename: filename,
        title: title,
        content: content,
        keywords: keywords,
        http_methods: http_methods,
        endpoints: endpoints
      )
      
      @imported += 1
      
      if @imported % 100 == 0
        puts "  ✓ Imported #{@imported} sections..."
      end
      
    rescue => e
      puts "  ❌ Error importing #{filename}: #{e.message}"
      @errors += 1
    end
  end
  
  private
  
  def extract_title(content)
    # Look for first H1 or H2 heading
    lines = content.split("\n")
    lines.each do |line|
      if match = line.match(/^##?\s+(.+)/)
        return match[1].strip
      end
    end
    'Untitled'
  end
  
  def extract_topic(filename)
    # Extract topic from filename pattern: topic__method__endpoint
    if filename.include?('__')
      filename.split('__').first
    else
      # For files without __ pattern, try to guess from filename
      %w[packages items harvests plants sales transfers locations employees facilities].each do |topic|
        return topic if filename.downcase.include?(topic)
      end
      'general'
    end
  end
  
  def extract_keywords(content)
    keywords = Set.new
    
    # Extract from JSON code blocks
    content.scan(/```json\n(.*?)\n```/m) do |json_block|
      begin
        json = JSON.parse(json_block.first)
        extract_json_keys(json, keywords)
      rescue JSON::ParserError
        # Skip invalid JSON
      end
    end
    
    # Extract API-related terms
    content.scan(/\b([A-Z][a-zA-Z0-9]*(?:Id|Name|Number|Date|Type|State))\b/) do |match|
      keywords.add(match.first) if match.first.length > 3
    end
    
    # Extract from headers
    content.scan(/^#+\s+(.+)$/) do |match|
      words = match.first.split(/\s+/)
      words.each { |word| keywords.add(word) if word.length > 3 && word.match?(/^[A-Z]/) }
    end
    
    # Filter out common words
    stopwords = %w[Server HTTP GET POST PUT DELETE Section Word Count Source Example Request Response]
    keywords.reject { |k| stopwords.include?(k) }.take(20)
  end
  
  def extract_json_keys(obj, keywords, depth = 0)
    return if depth > 3 # Avoid deep recursion
    
    case obj
    when Hash
      obj.keys.each { |key| keywords.add(key.to_s) if key.to_s.length > 2 }
      obj.values.each { |value| extract_json_keys(value, keywords, depth + 1) }
    when Array
      obj.each { |item| extract_json_keys(item, keywords, depth + 1) }
    end
  end
  
  def extract_http_methods(content)
    methods = []
    %w[GET POST PUT DELETE PATCH].each do |method|
      methods << method if content.include?("### #{method} ") || content.include?("## #{method} ")
    end
    methods
  end
  
  def extract_endpoints(content)
    endpoints = []
    # Match patterns like /packages/v1/active, /items/v2/{id}
    content.scan(%r{/[a-z-]+/v[12]/[a-z-/{}\w]*}) do |endpoint|
      endpoints << endpoint.strip
    end
    endpoints.uniq
  end
  
  def print_summary
    puts "\n" + "=" * 50
    puts "📊 IMPORT COMPLETE"
    puts "=" * 50
    puts "Imported: #{@imported}"
    puts "Skipped: #{@skipped}"
    puts "Errors: #{@errors}"
    puts "Database: #{MetrcDatabase::DB_PATH}"
    
    stats = @db.stats
    puts "\nDatabase Stats:"
    puts "  Total sections: #{stats[:total_sections]}"
    puts "  States: #{stats[:states]}"
    puts "  Topics: #{stats[:topics]}"
    puts "\n🎉 Ready for MCP server!"
  end
end