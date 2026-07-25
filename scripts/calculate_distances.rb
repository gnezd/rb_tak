require_relative 'lib/tak_connection'
require 'json'

CONFIG_FILE = 'config/server-config.json'
config = JSON.parse(File.read(CONFIG_FILE))
P12_FILE = config['USER_CERT']
P12_PASS = config['CERT_PASSWORD']
tak = TAKConnection.new(config['DOMAIN'], P12_FILE, P12_PASS)

# Since clientEndPoints doesn't return coordinates directly, 
# we need to monitor the stream for a few seconds to capture the latest CoT markers 
# for all active users.

puts "Listening to stream for 10 seconds to collect latest coordinates..."

latest_positions = {}

begin
  # Use timeout to break the loop after 10 seconds
  require 'timeout'
  Timeout.timeout(10) do
    tak.monitor_stream do |data|
      # Parse CoT events
      data.scan(/<event.*?uid="([^"]+)".*?>.*?<point lat="([^"]+)" lon="([^"]+)".*?>(?:.*?<contact [^>]*?callsign="([^"]+)".*?)?/m).each do |match|
        uid, lat, lon, callsign = match
        # Store the latest position
        latest_positions[uid] = {
          callsign: callsign || uid,
          lat: lat.to_f,
          lon: lon.to_f
        }
      end
    end
  end
rescue Timeout::Error
  puts "Finished listening."
end

if latest_positions.empty?
  puts "No coordinates collected from stream in the last 10 seconds."
  exit
end

# Haversine formula to calculate distance between two points
def haversine_distance(lat1, lon1, lat2, lon2)
  rad_per_deg = Math::PI / 180
  rm = 6371000 # Earth radius in meters

  dlon_rad = (lon2 - lon1) * rad_per_deg
  dlat_rad = (lat2 - lat1) * rad_per_deg

  lat1_rad = lat1 * rad_per_deg
  lat2_rad = lat2 * rad_per_deg

  a = Math.sin(dlat_rad / 2)**2 + Math.cos(lat1_rad) * Math.cos(lat2_rad) * Math.sin(dlon_rad / 2)**2
  c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a))

  rm * c # Distance in meters
end

puts "\n--- Collected Coordinates ---"
latest_positions.values.each do |user|
  puts "#{user[:callsign]}: #{user[:lat]}, #{user[:lon]}"
end

puts "\n--- Pairwise Distances (Meters) ---"
users = latest_positions.values
if users.size < 2
  puts "Need at least 2 users to calculate distances."
else
  (0...users.size).each do |i|
    ((i + 1)...users.size).each do |j|
      u1 = users[i]
      u2 = users[j]
      dist = haversine_distance(u1[:lat], u1[:lon], u2[:lat], u2[:lon])
      puts format("%-15s <-> %-15s : %.2f m", u1[:callsign], u2[:callsign], dist)
    end
  end
end
