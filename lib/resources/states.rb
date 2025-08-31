class StatesResource
  def initialize(database)
    @db = database
  end
  
  def list_states
    states = @db.get_states
    states.map do |state|
      topic_count = @db.get_topics(state).length
      {
        code: state,
        name: state_name(state),
        topics: topic_count,
        url: "/topics?state=#{state}"
      }
    end.sort_by { |s| s[:name] }
  end
  
  def list_topics(state = nil)
    topics = @db.get_topics(state)
    topics.map do |topic|
      {
        name: topic,
        title: topic.split('_').map(&:capitalize).join(' '),
        url: state ? "/search?topic=#{topic}&state=#{state}" : "/search?topic=#{topic}"
      }
    end.sort_by { |t| t[:title] }
  end
  
  private
  
  def state_name(code)
    STATE_NAMES[code] || code
  end
  
  STATE_NAMES = {
    'AK' => 'Alaska',
    'AZ' => 'Arizona', 
    'CA' => 'California',
    'CO' => 'Colorado',
    'CT' => 'Connecticut',
    'DC' => 'District of Columbia',
    'DE' => 'Delaware',
    'FL' => 'Florida',
    'HI' => 'Hawaii',
    'IL' => 'Illinois',
    'IN' => 'Indiana',
    'LA' => 'Louisiana',
    'MA' => 'Massachusetts',
    'MD' => 'Maryland',
    'ME' => 'Maine',
    'MI' => 'Michigan',
    'MN' => 'Minnesota',
    'MO' => 'Missouri',
    'MT' => 'Montana',
    'NV' => 'Nevada',
    'NM' => 'New Mexico',
    'NY' => 'New York',
    'OH' => 'Ohio',
    'OK' => 'Oklahoma',
    'OR' => 'Oregon',
    'PA' => 'Pennsylvania',
    'RI' => 'Rhode Island',
    'UT' => 'Utah',
    'VA' => 'Virginia',
    'WA' => 'Washington',
    'WV' => 'West Virginia'
  }.freeze
end