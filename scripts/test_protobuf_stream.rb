require 'json'
require_relative '../lib/tak_connection'

# This script requires that you have compiled the protobuf classes first!
# Run: bash scripts/compile_protos.sh

config = JSON.parse(File.read('config/sercer-config.json'))
domain = config['DOMAIN']
p12_file = config['USER_CERT']
p12_pass = config['CERT_PASSWORD']

tak = TAKConnection.new(domain, p12_file, p12_pass)
tak.list_users

puts "Initiating Protobuf stream monitor against #{domain}..."
messages_received = 0

# Spawn a thread to send a test CoT message so we have something to receive
Thread.new do
  sleep 3
  puts "--> Triggering a broadcast CoT message to test binary reception..."
  tak2 = TAKConnection.new(domain, p12_file, p12_pass)
  tak2.post_cot("API-Protobuf-Test-#{rand(1000..9999)}", 35.0, -80.0, "ProtoTest")
end

# Monitor the stream (will negotiate XML -> Protobuf)
tak.monitor_stream_protobuf do |event|
  if event.is_a?(Atakmap::Commoncommo::Protobuf::V1::CotEvent)
    puts "[Protobuf CoT Rx] UID: #{event.uid}, Type: #{event.type}"
    messages_received += 1
  elsif event.is_a?(Atakmap::Commoncommo::Protobuf::V1::TakControl)
    puts "[Protobuf Control] #{event.inspect}"
  end
  
  break if messages_received >= 1
end

puts "Success! Total protobuf CoT messages successfully decoded: #{messages_received}"
