require 'sqlite3'
require 'json'

class MetrcDatabase
  DB_PATH = File.join(__dir__, '..', 'data', 'metrc.db')
  
  def initialize
    @db = SQLite3::Database.new(DB_PATH)
    @db.results_as_hash = true
    setup_schema
  end
  
  def setup_schema
    @db.execute <<-SQL
      CREATE TABLE IF NOT EXISTS sections (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        state TEXT NOT NULL,
        topic TEXT NOT NULL,
        filename TEXT NOT NULL,
        title TEXT,
        content TEXT,
        keywords TEXT, -- JSON array
        http_methods TEXT, -- JSON array
        endpoints TEXT, -- JSON array
        scraped_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        UNIQUE(state, filename)
      );
    SQL
    
    @db.execute <<-SQL
      CREATE VIRTUAL TABLE IF NOT EXISTS sections_fts USING fts5(
        title, content, keywords, 
        content='sections', content_rowid='id'
      );
    SQL
    
    setup_triggers
    create_indexes
  end
  
  def setup_triggers
    # Keep FTS table in sync
    @db.execute <<-SQL
      CREATE TRIGGER IF NOT EXISTS sections_ai AFTER INSERT ON sections BEGIN
        INSERT INTO sections_fts(rowid, title, content, keywords)
        VALUES (new.id, new.title, new.content, new.keywords);
      END;
    SQL
    
    @db.execute <<-SQL
      CREATE TRIGGER IF NOT EXISTS sections_ad AFTER DELETE ON sections BEGIN
        INSERT INTO sections_fts(sections_fts, rowid, title, content, keywords)
        VALUES('delete', old.id, old.title, old.content, old.keywords);
      END;
    SQL
    
    @db.execute <<-SQL
      CREATE TRIGGER IF NOT EXISTS sections_au AFTER UPDATE ON sections BEGIN
        INSERT INTO sections_fts(sections_fts, rowid, title, content, keywords)
        VALUES('delete', old.id, old.title, old.content, old.keywords);
        INSERT INTO sections_fts(rowid, title, content, keywords)
        VALUES (new.id, new.title, new.content, new.keywords);
      END;
    SQL
  end
  
  def create_indexes
    @db.execute "CREATE INDEX IF NOT EXISTS idx_sections_state ON sections(state);"
    @db.execute "CREATE INDEX IF NOT EXISTS idx_sections_topic ON sections(topic);"
    @db.execute "CREATE INDEX IF NOT EXISTS idx_sections_state_topic ON sections(state, topic);"
  end
  
  def insert_section(state:, topic:, filename:, title:, content:, keywords: [], http_methods: [], endpoints: [])
    @db.execute <<-SQL, [state, topic, filename, title, content, keywords.to_json, http_methods.to_json, endpoints.to_json]
      INSERT OR REPLACE INTO sections 
      (state, topic, filename, title, content, keywords, http_methods, endpoints)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?);
    SQL
  end
  
  def search(query, state: nil, topic: nil, limit: 50)
    sql = "SELECT * FROM sections s JOIN sections_fts fts ON s.id = fts.rowid WHERE sections_fts MATCH ?"
    params = [query]
    
    if state
      sql += " AND s.state = ?"
      params << state
    end
    
    if topic
      sql += " AND s.topic = ?"
      params << topic
    end
    
    sql += " ORDER BY rank LIMIT ?"
    params << limit
    
    @db.execute(sql, params).map { |row| format_row(row) }
  end
  
  def get_states
    @db.execute("SELECT DISTINCT state FROM sections ORDER BY state").map { |row| row['state'] }
  end
  
  def get_topics(state = nil)
    if state
      @db.execute("SELECT DISTINCT topic FROM sections WHERE state = ? ORDER BY topic", [state])
    else
      @db.execute("SELECT DISTINCT topic FROM sections ORDER BY topic")
    end.map { |row| row['topic'] }
  end
  
  def get_by_endpoint(endpoint_path)
    @db.execute(<<-SQL, ["%#{endpoint_path}%"]).map { |row| format_row(row) }
      SELECT * FROM sections 
      WHERE endpoints LIKE ?
      ORDER BY state, topic;
    SQL
  end
  
  def get_section(state, filename)
    rows = @db.execute("SELECT * FROM sections WHERE state = ? AND filename = ?", [state, filename])
    rows.empty? ? nil : format_row(rows.first)
  end

  def get_sections_by_state_topic(state, topic)
    @db.execute("SELECT * FROM sections WHERE state = ? AND topic = ? ORDER BY filename", [state, topic]).map { |row| format_row(row) }
  end
  
  def stats
    {
      total_sections: @db.execute("SELECT COUNT(*) as count FROM sections").first['count'],
      states: get_states.length,
      topics: get_topics.length
    }
  end
  
  private
  
  def format_row(row)
    row['keywords'] = JSON.parse(row['keywords'] || '[]')
    row['http_methods'] = JSON.parse(row['http_methods'] || '[]')
    row['endpoints'] = JSON.parse(row['endpoints'] || '[]')
    row
  end
  
  def close
    @db.close
  end
end