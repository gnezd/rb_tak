require_relative '../lib/tak_connection'
require_relative '../lib/cot'
require 'json'
require 'time'

CONFIG_FILE = 'config/server-config.json'
unless File.exist?(CONFIG_FILE)
  puts "Missing config file!"
  exit 1
end
config = JSON.parse(File.read(CONFIG_FILE))

P12_FILE = config['USER_CERT']
P12_PASS = config['CERT_PASSWORD']

unless File.exist?(P12_FILE)
  puts "Missing cert file!"
  exit 1
end

tak = TAKConnection.new(config['DOMAIN'], P12_FILE, P12_PASS)

puts "Fetching active roster to extract all UIDs..."
users = tak.list_users

if users && !users.empty?
  puts "Found #{users.size} users on the server roster."
else
  puts "No users found on the server."
  exit 1
end

# Define our target time window locally
start_time_target = Time.parse("2026-07-25 02:15:00 UTC")
end_time_target   = Time.parse("2026-07-25 03:37:50 UTC")

all_cots = []

puts "\nQuerying complete history for all users and filtering locally..."
users.each do |user|
  uid = user['uid']
  callsign = user['callsign'] || 'Unknown'
  
  print "Querying #{callsign} (#{uid})... "
  
  # Fetch all history without server-side time filters to bypass the epoch parameter issue
  history = tak.cot_history(uid)
  
  if history && !history.empty?
    # Filter the history locally in Ruby
    filtered_history = history.select do |cot|
      cot.time && cot.time >= start_time_target && cot.time <= end_time_target
    end
    
    if filtered_history.any?
      puts "Found #{filtered_history.size} points in time window (out of #{history.size} total)."
      all_cots.concat(filtered_history)
    else
      puts "0 points in window (out of #{history.size} total)."
    end
  else
    puts "No points."
  end
end

puts "\nTotal CoTs retrieved across all users: #{all_cots.size}"

if all_cots.empty?
  puts "No track data found for the specified time range. Exiting."
  exit 0
end

puts "\nCleaning data (Removing invalid GPS locks & high velocity spikes > 100m/s)..."
original_count = all_cots.size
clean_cots = CoT.clean_tracks(all_cots, max_velocity_mps: 100) # 100 m/s is ~360 km/h
puts "Removed #{original_count - clean_cots.size} anomalous points."

puts "\nGenerating comprehensive GeoJSON..."
geojson = CoT.to_geojson(clean_cots)
output_file = 'all_users_tracks_cleaned.geojson'
File.write(output_file, geojson)
puts "Saved to #{output_file}."
