require_relative 'lib/tak_connection'
require 'json'
require 'time'
require 'socket'

CONFIG_FILE = 'config/server-config.json'
config = JSON.parse(File.read(CONFIG_FILE))
P12_FILE = config['USER_CERT']
P12_PASS = config['CERT_PASSWORD']
tak = TAKConnection.new(config['DOMAIN'], P12_FILE, P12_PASS)

uid = "ANDROID-REDACTED_UUID"
callsign = "CLIENT_1"
team = "Cyan"
role = "Team Member"
lat = 25.0340 
lon = 121.5454

puts "Connecting to CoT Stream to keep #{callsign} online..."
begin
  tcp_sock = Socket.tcp(tak.domain, tak.stream_port, connect_timeout: 5)
  ctx = OpenSSL::SSL::SSLContext.new
  ctx.cert = tak.instance_variable_get(:@p12).certificate
  ctx.key = tak.instance_variable_get(:@p12).key
  ctx.verify_mode = OpenSSL::SSL::VERIFY_NONE
  ssl_sock = OpenSSL::SSL::SSLSocket.new(tcp_sock, ctx)
  ssl_sock.sync_close = true
  ssl_sock.connect
  
  puts "Connected! Sending initial position and heartbeat..."
  
  # We spawn a thread to read so the buffer doesn't fill up
  Thread.new do
    loop do
      begin
        ssl_sock.readpartial(4096)
      rescue EOFError
        break
      end
    end
  end

  # Keep sending CoT every 30 seconds
  loop do
    now = Time.now.utc
    stale = now + 600
    
    # We must format the CoT properly for the server to recognize the device type 
    # to appear fully in client endpoints. Let's make it look like an ATAK client.
    cot_xml = <<~XML
    <?xml version="1.0" encoding="UTF-8"?>
    <event version="2.0" uid="#{uid}" type="a-f-G-U-C" how="h-g-i-g-o" time="#{now.iso8601}" start="#{now.iso8601}" stale="#{stale.iso8601}">
      <point lat="#{lat}" lon="#{lon}" hae="0.0" ce="9999999.0" le="9999999.0"/>
      <detail>
        <contact callsign="#{callsign}" endpoint="*:-1:stcp"/>
        <__group name="#{team}" role="#{role}"/>
        <status battery="100"/>
        <takv device="API-Bot" platform="ATAK-CIV" os="36" version="5.6.0.12"/>
        <track speed="0.0" course="0.0"/>
      </detail>
    </event>
    XML
    
    ssl_sock.puts(cot_xml)
    puts "[#{Time.now}] Sent heartbeat for #{callsign} at #{lat}, #{lon}"
    sleep 30
  end
rescue StandardError => e
  puts "Connection error: #{e.message}"
ensure
  ssl_sock.close if ssl_sock && !ssl_sock.closed?
end
