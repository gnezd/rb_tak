require_relative 'lib/tak_connection'
require 'json'

CONFIG_FILE = 'config/server-config.json'
config = JSON.parse(File.read(CONFIG_FILE))
P12_FILE = config['USER_CERT']
P12_PASS = config['CERT_PASSWORD']
LOG_FILE = 'cot_messages.log'
tak = TAKConnection.new(config['DOMAIN'], P12_FILE, P12_PASS)

puts "Listening to CoT Stream at #{tak.domain}:#{tak.stream_port}..."
puts "Recording messages to #{LOG_FILE} (Press Ctrl+C to stop)"

File.open(LOG_FILE, 'a') do |log|
  tak.monitor_stream do |data|
    # Write raw XML to log
    log.puts(data.strip)
    log.flush
    
    # Try to parse and display summary in console
    data.scan(/<event.*?uid="([^"]+)".*?>.*?<point lat="([^"]+)" lon="([^"]+)".*?>(?:.*?<contact callsign="([^"]+)".*?)?/m).each do |match|
      uid, lat, lon, callsign = match
      display_name = callsign || uid
      puts "[#{Time.now}] Received CoT -> Name: #{display_name} | Lat: #{lat}, Lon: #{lon}"
    end
  end
end
