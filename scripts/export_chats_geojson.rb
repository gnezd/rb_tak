require 'json'
require 'nokogiri'
require 'time'
require_relative '../lib/tak_connection'

# Load config safely
config_file = 'config/server-config.json'
config = JSON.parse(File.read(config_file))
tak = TAKConnection.new(config['DOMAIN'], config['USER_CERT'], config['CERT_PASSWORD'])

missions = tak.list_missions || []

features = []

missions.each do |mission_name|
  mission = missions.find { |m| m['name'] == mission_name }
  next unless mission

  # Find all GeoChat UIDs
  chat_uids = (mission['uids'] || []).select { |u| u['data'].start_with?('GeoChat.') }
  
  chat_uids.each do |uid_info|
    msg_uid = uid_info['data']
    cots = tak.cot_history(msg_uid)
    next unless cots && cots.any?
    
    raw_xml = cots.first.raw_xml
    doc = Nokogiri::XML(raw_xml)
    
    # 1. Extract Geometry
    point = doc.at_xpath('//point')
    next unless point
    lat = point['lat'].to_f
    lon = point['lon'].to_f
    hae = point['hae'].to_f
    
    # Skip if the user had absolutely no GPS lock at the time of sending (0.0, 0.0)
    next if lat == 0.0 && lon == 0.0
    
    # 2. Extract Attributes
    sender = doc.at_xpath('//__chat')&.[]('senderCallsign') || "Unknown"
    text = doc.at_xpath('//remarks')&.text
    next if text.nil? || text.strip.empty?
    
    time_str = doc.at_xpath('//event')&.[]('time')
    next unless time_str
    
    # 3. Time bounds (give the message a 60-second lifespan so it lingers on the map)
    time_obj = Time.parse(time_str)
    end_time_obj = time_obj + 60 
    
    features << {
      type: "Feature",
      geometry: {
        type: "Point",
        coordinates: [lon, lat, hae]
      },
      properties: {
        mission: mission_name,
        callsign: sender,
        message: "#{sender}: #{text}",
        time: time_obj.iso8601,
        end_time: end_time_obj.iso8601,
        uid: msg_uid
      }
    }
  end
end

# Sort chronologically just to be clean
geojson = {
  type: "FeatureCollection",
  features: features.sort_by { |f| f[:properties][:time] }
}

File.write('mission_chats_temporal.geojson', JSON.pretty_generate(geojson))
puts "Successfully exported #{features.size} chat messages to mission_chats_temporal.geojson"
