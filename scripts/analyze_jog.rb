require 'time'

def haversine_distance(lat1, lon1, lat2, lon2)
  rad_per_deg = Math::PI / 180
  rm = 6371000
  dlon_rad = (lon2 - lon1) * rad_per_deg
  dlat_rad = (lat2 - lat1) * rad_per_deg
  lat1_rad = lat1 * rad_per_deg
  lat2_rad = lat2 * rad_per_deg
  a = Math.sin(dlat_rad / 2)**2 + Math.cos(lat1_rad) * Math.cos(lat2_rad) * Math.sin(dlon_rad / 2)**2
  c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a))
  rm * c
end

log_data = File.read('cot_messages.log')
user_tracks = {}

# Maps UIDs back to names based on the most recent message that contains a callsign
uid_to_name = {}

# Pass 1: find callsigns
log_data.scan(/<event.*?(?:<\/event>|\/>)/m).each do |event_str|
  uid_match = event_str.match(/uid="([^"]+)"/)
  uid = uid_match ? uid_match[1] : "Unknown"

  callsign_match = event_str.match(/uid\s+Droid="([^"]+)"/) || event_str.match(/callsign="([^"]+)"/)
  if callsign_match
    uid_to_name[uid] = callsign_match[1]
  end
end

puts "Mapped Names:"
uid_to_name.each { |u, n| puts "  #{u} -> #{n}" }

# Let's override the unmapped ones manualy if they are in the log file
# REDACTED

# Match each event tag
log_data.scan(/<event.*?(?:<\/event>|\/>)/m).each do |event_str|
  time_match = event_str.match(/time="([^"]+)"/)
  next unless time_match
  time = Time.parse(time_match[1])

  uid_match = event_str.match(/uid="([^"]+)"/)
  uid = uid_match ? uid_match[1] : "Unknown"

  point_match = event_str.match(/<point[^>]*?lat="([^"]+)"[^>]*?lon="([^"]+)"/)
  # Some points might have lon before lat depending on XML attribute order
  unless point_match
    point_match_alt = event_str.match(/<point[^>]*?lon="([^"]+)"[^>]*?lat="([^"]+)"/)
    if point_match_alt
      lon = point_match_alt[1].to_f
      lat = point_match_alt[2].to_f
    else
      next
    end
  else
    lat = point_match[1].to_f
    lon = point_match[2].to_f
  end
  
  next if lat == 0.0 && lon == 0.0

  name = uid_to_name[uid] || uid

  next if lat == 0.0 || lon == 0.0

  user_tracks[name] ||= []
  user_tracks[name] << { time: time, lat: lat, lon: lon }
end

results = []

user_tracks.each do |name, track|
  # remove duplicate times or sort
  track.uniq! { |p| p[:time] }
  track.sort_by! { |p| p[:time] }
  
  total_distance = 0.0
  max_speed = 0.0
  
  (1...track.size).each do |i|
    p1 = track[i-1]
    p2 = track[i]
    dist = haversine_distance(p1[:lat], p1[:lon], p2[:lat], p2[:lon])
    
    time_diff = p2[:time] - p1[:time]
    
    # filter out insane speeds (e.g. > 15 m/s or 54 km/h) which indicates GPS teleportation/glitch, not jogging
    if time_diff > 0
      speed = dist / time_diff # meters per second
      if speed < 15
        total_distance += dist
        max_speed = speed if speed > max_speed
      end
    end
  end
  
  # Only care if they moved more than 20 meters (to filter out standard GPS wobble)
  if total_distance > 20
    results << { 
      name: name, 
      dist: total_distance, 
      max_speed: max_speed, 
      points: track.size, 
      start: track.first[:time], 
      end: track.last[:time] 
    }
  end
end

results.sort_by! { |r| -r[:dist] }

puts "=== Movement Analysis ==="
results.each do |r|
  # Skip output if we couldn't resolve a callsign and only have a raw uid
  # BUT allow if it matches typical uid formats just in case, wait no, let's just show the name.
  
  duration = r[:end] - r[:start]
  puts "#{r[:name]}:"
  puts "  Total Distance: #{r[:dist].round(2)} meters"
  puts "  Duration: #{duration.round} seconds (#{r[:start].strftime('%H:%M:%S')} to #{r[:end].strftime('%H:%M:%S')})"
  puts "  Average Speed: #{duration > 0 ? (r[:dist]/duration).round(2) : 0} m/s"
  puts "  Max Speed: #{r[:max_speed].round(2)} m/s (#{(r[:max_speed] * 3.6).round(2)} km/h)"
  puts ""
end

if results.empty?
  puts "No one seemed to move more than 20 meters (or there wasn't enough data)."
end