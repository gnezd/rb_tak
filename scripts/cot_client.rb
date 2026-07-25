require 'socket'
require 'openssl'
require 'json'
require 'uri'

config_path = File.join(__dir__, '..', 'config', 'server-config.json')
config = JSON.parse(File.read(config_path))

cert_path = File.join(__dir__, '..', 'certs', config['USER_CERT'])
p12 = OpenSSL::PKCS12.new(File.read(cert_path), config['CERT_PASSWORD'])

uri = URI.parse(config['COT_URL'])
host = uri.host
port = uri.port

puts "Connecting to CoT Stream at #{host}:#{port}..."

tcp_sock = Socket.tcp(host, port, connect_timeout: 5)
ctx = OpenSSL::SSL::SSLContext.new
ctx.cert = p12.certificate
ctx.key = p12.key
ctx.verify_mode = OpenSSL::SSL::VERIFY_NONE

ssl_sock = OpenSSL::SSL::SSLSocket.new(tcp_sock, ctx)
ssl_sock.sync_close = true
ssl_sock.connect

puts "mTLS Handshake Successful! Listening for CoT messages..."

ping_xml = '<?xml version="1.0" encoding="UTF-8"?><event version="2.0" uid="api-bot-ping" type="t-x-c-t" time="2023-01-01T00:00:00Z" start="2023-01-01T00:00:00Z" stale="2023-01-01T00:00:00Z" how="m-g"><point lat="0" lon="0" hae="0" ce="9999999" le="9999999" /></event>'
ssl_sock.puts(ping_xml)

loop do
  data = ssl_sock.readpartial(4096)
  puts "\n--- Received Data ---"
  puts data
end
