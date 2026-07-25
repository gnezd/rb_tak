#!/usr/bin/env ruby

require 'json'
require_relative 'lib/tak_connection'

# Check for args
if ARGV.empty?
  puts "Usage: ruby tak_toolkit.rb <command> [args]"
  puts "Commands:"
  puts "  login                              - Test if login works"
  puts "  users                              - List users and status"
  puts "  assets                             - List all updated assets"
  puts "  download <hash> [filename]         - Download asset by hash"
  puts "  cot <uid> <lat> <lon> [callsign]   - Post a CoT event"
  puts "  missions                           - List active missions"
  puts "  groups                             - List server groups/channels"
  puts "  video                              - List active video feeds (VCM)"
  puts "  history <uid>                      - Get CoT/chat history for a UID"
  exit 1
end

command = ARGV[0].downcase

# TAK Configuration
CONFIG_FILE = 'config/server-config.json'
config = JSON.parse(File.read(CONFIG_FILE))
P12_FILE = config['USER_CERT']
P12_PASS = config['CERT_PASSWORD']
REST_PORT = 8443
STREAM_PORT = 8089

unless File.exist?(CONFIG_FILE)
  puts "Error: Missing #{CONFIG_FILE}"
  exit 1
end
DOMAIN = config['DOMAIN']

tak = TAKConnection.new(DOMAIN, P12_FILE, P12_PASS, REST_PORT, STREAM_PORT)

case command
when 'login'
  puts "Testing login to #{DOMAIN}:#{REST_PORT}..."
  if tak.test_login
    puts "Login Successful! HTTP 200 OK"
  else
    puts "Login Failed."
  end

when 'users'
  users = tak.list_users
  if users
    puts format("%-20s %-10s %-15s %-20s %-15s", "CALLSIGN", "TEAM", "ROLE", "STATUS", "LAST EVENT")
    puts "-" * 85
    users.each do |user|
      callsign = user['callsign'] || 'Unknown'
      team = user['team'] || 'Unknown'
      role = user['role'] || 'Unknown'
      status = user['lastStatus'] || 'Unknown'
      last_event = user['lastEventTime'] || 'Unknown'
      puts format("%-20s %-10s %-15s %-20s %-15s", callsign, team, role, status, last_event)
    end
  else
    puts "Failed to fetch users."
  end

when 'assets'
  assets = tak.list_assets
  if assets
    puts "Found #{assets.size} assets:"
    puts format("%-65s %-30s %-10s", "HASH", "NAME", "SIZE")
    puts "-" * 110
    assets.each do |asset|
      hash = asset['Hash']
      name = asset['Name']
      size = asset['Size']
      puts format("%-65s %-30s %-10s", hash, name, size)
    end
  else
    puts "Failed to list assets."
  end

when 'download'
  hash = ARGV[1]
  if hash.nil?
    puts "Usage: ruby tak_toolkit.rb download <hash> [filename]"
    exit 1
  end
  filename = ARGV[2]
  
  puts "Downloading asset #{hash}..."
  path = tak.download_asset(hash, filename)
  if path
    puts "Successfully downloaded to #{path}"
  else
    puts "Failed to download."
  end

when 'cot'
  uid = ARGV[1]
  lat = ARGV[2]
  lon = ARGV[3]
  callsign = ARGV[4] || 'API-Bot'
  
  if uid.nil? || lat.nil? || lon.nil?
    puts "Usage: ruby tak_toolkit.rb cot <uid> <lat> <lon> [callsign]"
    exit 1
  end
  
  puts "Connecting to CoT Stream at #{DOMAIN}:#{STREAM_PORT}..."
  if tak.post_cot(uid, lat, lon, callsign)
    puts "CoT Posted successfully."
  else
    puts "Failed to post CoT."
  end

when 'missions'
  missions = tak.list_missions
  if missions
    puts "Found #{missions.size} active missions:"
    missions.each do |m|
      puts "- #{m['name']} (Creator UID: #{m['creatorUid']})"
    end
  else
    puts "Failed to fetch missions."
  end

when 'groups'
  groups = tak.list_groups
  if groups
    puts "Found #{groups.size} server groups/channels:"
    groups.each do |g|
      puts "- #{g['name']} (Direction: #{g['direction']})"
    end
  else
    puts "Failed to fetch groups."
  end

when 'video'
  feeds = tak.video_feeds
  if feeds
    puts feeds
  else
    puts "Failed to fetch video feeds."
  end

when 'history'
  uid = ARGV[1]
  if uid.nil?
    puts "Usage: ruby tak_toolkit.rb history <uid>"
    exit 1
  end
  puts "Fetching CoT history for UID: #{uid}..."
  # Cache users to populate the uid_callsign_map
  tak.list_users
  history = tak.cot_history(uid)
  if history && !history.empty?
    puts format("%-22s | %-15s | %-20s | %-25s | %-20s", "TIME (UTC)", "CALLSIGN", "TYPE", "COORDINATES (LAT, LON)", "HOW (SOURCE)")
    puts "-" * 110
    history.each do |cot|
      time = cot.time ? cot.time.strftime('%Y-%m-%d %H:%M:%S') : 'Unknown'
      callsign = cot.callsign || 'Unknown'
      type = cot.type || 'Unknown'
      coords = (cot.lat && cot.lon) ? format("%.5f, %.5f", cot.lat, cot.lon) : 'None'
      
      how_str = "Unknown"
      if cot.how.is_a?(Hash)
        method_str = cot.how[:method] ? cot.how[:method].to_s.capitalize : ''
        domain_str = cot.how[:domain] ? cot.how[:domain].to_s.capitalize : ''
        how_str = "#{method_str} / #{domain_str}".strip.sub(%r{^/\s*|\s*/$}, '')
        how_str = how_str.empty? ? 'Unknown' : how_str
      elsif cot.how.is_a?(String)
        how_str = cot.how
      end
      
      puts format("%-22s | %-15s | %-20s | %-25s | %-20s", time, callsign, type, coords, how_str)
    end
  else
    puts "Failed to fetch history or history is empty."
  end

else
  puts "Unknown command: #{command}"
end
