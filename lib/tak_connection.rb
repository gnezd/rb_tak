require 'net/http'
require 'uri'
require 'json'
require 'openssl'
require 'socket'
require 'time'
require 'fileutils'
require 'nokogiri'
require_relative 'cot'

class TAKConnection
  attr_accessor :domain, :rest_port, :stream_port, :p12_file, :p12_pass, :uid_callsign_map

  def initialize(domain, p12_file, p12_pass, rest_port = 8443, stream_port = 8089)
    @domain = domain
    @p12_file = p12_file
    @p12_pass = p12_pass
    @rest_port = rest_port
    @stream_port = stream_port
    @uid_callsign_map = {}
    
    @p12 = OpenSSL::PKCS12.new(File.read(@p12_file), @p12_pass)
  end

  def get_http
    http = Net::HTTP.new(@domain, @rest_port)
    http.use_ssl = true
    http.verify_mode = OpenSSL::SSL::VERIFY_NONE
    http.cert = @p12.certificate
    http.key = @p12.key
    http
  end

  def test_login
    http = get_http
    req = Net::HTTP::Get.new("/Marti/api/clientEndPoints")
    req['Accept'] = 'application/json'
    begin
      res = http.request(req)
      return res.code == '200'
    rescue StandardError => e
      puts "Error connecting: #{e.message}"
      return false
    end
  end

  def list_users
    http = get_http
    req = Net::HTTP::Get.new("/Marti/api/clientEndPoints")
    req['Accept'] = 'application/json'
    res = http.request(req)
    if res.code == '200'
      data = JSON.parse(res.body)
      
      # Update UID -> Callsign map cache
      if data['data']
        data['data'].each do |user|
          uid = user['uid']
          callsign = user['callsign']
          @uid_callsign_map[uid] = callsign if uid && callsign
        end
      end
      
      return data['data']
    end
    nil
  end

  def list_assets
    http = get_http
    req = Net::HTTP::Get.new("/Marti/sync/search")
    req['Accept'] = 'application/json'
    res = http.request(req)
    if res.code == '200'
      data = JSON.parse(res.body)
      return data['results'] || []
    end
    nil
  end

  def list_missions
    http = get_http
    req = Net::HTTP::Get.new("/Marti/api/missions")
    req['Accept'] = 'application/json'
    res = http.request(req)
    if res.code == '200'
      data = JSON.parse(res.body)
      return data['data'] || []
    end
    nil
  end

  def list_groups
    http = get_http
    req = Net::HTTP::Get.new("/Marti/api/groups/all")
    req['Accept'] = 'application/json'
    res = http.request(req)
    if res.code == '200'
      data = JSON.parse(res.body)
      return data['data'] || []
    end
    nil
  end

  def video_feeds
    http = get_http
    req = Net::HTTP::Get.new("/Marti/vcm")
    req['Accept'] = 'application/xml'
    res = http.request(req)
    if res.code == '200'
      return res.body
    end
    nil
  end

  def cot_history(uid, start_time = nil, end_time = nil)
    http = get_http
    url = "/Marti/api/cot/xml/#{uid}/all"
    params = []
    params << "start=#{start_time}" if start_time
    params << "end=#{end_time}" if end_time
    url += "?" + params.join('&') unless params.empty?
    
    req = Net::HTTP::Get.new(url)
    req['Accept'] = 'application/xml'
    res = http.request(req)
    if res.code == '200'
      # Parse the raw XML stream of events
      doc = Nokogiri::XML("<events>#{res.body}</events>")
      cots = doc.xpath('//event').map do |event_node|
        CoT.parse(event_node.to_xml, injected_callsign: @uid_callsign_map[event_node['uid']])
      end
      return cots
    end
    nil
  end

  def download_asset(hash, filename = nil)
    filename ||= "asset_#{hash}.zip"
    http = get_http
    req = Net::HTTP::Get.new("/Marti/sync/content?hash=#{hash}")
    res = http.request(req)
    
    if res.code == '200'
      Dir.mkdir('downloads') unless Dir.exist?('downloads')
      path = File.join('downloads', filename)
      File.write(path, res.body)
      return path
    end
    nil
  end

  def post_cot(uid_or_cot, lat = nil, lon = nil, callsign = 'API-Bot', team = 'Cyan', role = 'Team Member')
    begin
      tcp_sock = Socket.tcp(@domain, @stream_port, connect_timeout: 5)
      ctx = OpenSSL::SSL::SSLContext.new
      ctx.cert = @p12.certificate
      ctx.key = @p12.key
      ctx.verify_mode = OpenSSL::SSL::VERIFY_NONE
      ssl_sock = OpenSSL::SSL::SSLSocket.new(tcp_sock, ctx)
      ssl_sock.sync_close = true
      ssl_sock.connect
      
      cot_xml = ""
      
      if uid_or_cot.is_a?(CoT)
        cot_xml = uid_or_cot.to_xml
        # Add XML declaration if not present
        cot_xml = %Q(<?xml version="1.0" encoding="UTF-8"?>\n#{cot_xml}) unless cot_xml.start_with?('<?xml')
      else
        now = Time.now.utc
        stale = now + 600 # 10 mins valid
        
        cot_xml = <<~XML
        <?xml version="1.0" encoding="UTF-8"?>
        <event version="2.0" uid="#{uid_or_cot}" type="a-f-G-U-C" how="h-g-i-g-o" time="#{now.iso8601}" start="#{now.iso8601}" stale="#{stale.iso8601}">
          <point lat="#{lat}" lon="#{lon}" hae="0.0" ce="9999999.0" le="9999999.0"/>
          <detail>
            <contact callsign="#{callsign}"/>
            <__group name="#{team}" role="#{role}"/>
          </detail>
        </event>
        XML
      end
      
      ssl_sock.puts(cot_xml)
      ssl_sock.close
      return true
    rescue StandardError => e
      puts "Error posting CoT: #{e.message}"
      return false
    end
  end

  def monitor_stream
    begin
      tcp_sock = Socket.tcp(@domain, @stream_port, connect_timeout: 5)
      ctx = OpenSSL::SSL::SSLContext.new
      ctx.cert = @p12.certificate
      ctx.key = @p12.key
      ctx.verify_mode = OpenSSL::SSL::VERIFY_NONE
      ssl_sock = OpenSSL::SSL::SSLSocket.new(tcp_sock, ctx)
      ssl_sock.sync_close = true
      ssl_sock.connect
      
      now = Time.now.utc
      ping_xml = %(<?xml version="1.0" encoding="UTF-8"?><event version="2.0" uid="api-bot-monitor" type="t-x-c-t" time="#{now.iso8601}" start="#{now.iso8601}" stale="#{(now+60).iso8601}" how="m-g"><point lat="0" lon="0" hae="0" ce="9999999" le="9999999" /></event>\n)
      ssl_sock.puts(ping_xml)
      
      buffer = ""
      loop do
        data = ssl_sock.readpartial(4096)
        buffer << data
        
        while (start_idx = buffer.index('<event')) && (end_idx = buffer.index('</event>', start_idx))
          end_tag_len = '</event>'.length
          event_xml = buffer[start_idx...(end_idx + end_tag_len)]
          buffer.slice!(0...(end_idx + end_tag_len))
          
          # Try parsing it to CoT object
          begin
            doc = Nokogiri::XML(event_xml)
            uid = doc.at_xpath('//event')&.[]('uid')
            cot = CoT.parse(event_xml, injected_callsign: @uid_callsign_map[uid])
            yield cot if block_given? && cot
          rescue StandardError => e
            puts "Warning: Failed to parse stream event: #{e.message}"
            yield event_xml if block_given? # fallback to yielding string
          end
        end
      end
    rescue EOFError
      puts "Stream disconnected by server."
    rescue StandardError => e
      puts "Error in stream: #{e.message}"
    ensure
      ssl_sock.close if ssl_sock && !ssl_sock.closed?
    end
  end

  # ---
  # PROTOBUF BLUEPRINT
  # ---
  # To operate TAKConnection in bandwidth-sensitive environments, 
  # the XML connection can be upgraded to Protobuf (takproto).
  #
  # Prerequisites:
  # 1. Compile the .proto files in `lib/takproto/` using the `grpc-tools` gem.
  # 2. Require the resulting ruby files here (e.g. `require 'takmessage_pb'`).
  #
  # Blueprint of the Binary Stream Loop:
  # def monitor_stream_protobuf
  #   # ... (Establish TLS socket identically to `monitor_stream`)
  #
  #   # Step 1: Wait for server to advertise `t-x-takp-v` (Support)
  #   # Step 2: Send `t-x-takp-q` (Request version 1)
  #   # Step 3: Wait for server to send `t-x-takp-r` (Response)
  #   
  #   # Step 4: The stream is now binary. Loop forever reading frames:
  #   loop do
  #     magic_byte = ssl_sock.read(1)&.ord
  #     break unless magic_byte
  #     
  #     if magic_byte == 191 # 0xBF
  #       # 1. Read Varint length (See model_notes/Protobuf_Ruby_Implementation_Guide.md)
  #       payload_len = decode_varint(ssl_sock)
  #       
  #       # 2. Read Protobuf payload
  #       payload = ssl_sock.read(payload_len)
  #       
  #       # 3. Decode into TakMessage (Requires google-protobuf gem)
  #       # tak_msg = Atakmap::Commoncommo::Protobuf::V1::TakMessage.decode(payload)
  #       # yield tak_msg.cotEvent if tak_msg.cotEvent
  #     end
  #   end
  # end
end
