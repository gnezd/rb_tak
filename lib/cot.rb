require 'nokogiri'
require 'time'
require 'json'

class CoT
  attr_accessor :uid, :type, :callsign, :time, :start, :stale, :how,
                :lat, :lon, :hae, :ce, :le, :raw_xml

  # Parses 'how' string like "m-g" into a hash e.g., { method: :machine, domain: :gps }
  # Based on MIL-STD-2525 and common TAK usage.
  def self.parse_how(how_str)
    return {} unless how_str
    
    parts = how_str.split('-')
    how_hash = {}
    
    how_hash[:method] = case parts[0]
                        when 'm' then :machine
                        when 'h' then :human
                        else parts[0]
                        end
                        
    if parts.size > 1
      how_hash[:domain] = case parts[1]
                          when 'g' then :gps
                          when 'e' then :estimated
                          when 'c' then :calculated
                          else parts[1]
                          end
    end
    
    # Store remaining parts if any
    how_hash[:details] = parts[2..-1] if parts.size > 2
    
    how_hash
  end

  # Parse XML string to create a CoT object.
  def self.parse(xml_string, injected_callsign: nil)
    doc = Nokogiri::XML(xml_string)
    event = doc.at_xpath('//event')
    return nil unless event

    cot = new
    cot.raw_xml = xml_string
    cot.uid = event['uid']
    cot.type = event['type']
    
    cot.time = parse_time(event['time'])
    cot.start = parse_time(event['start'])
    cot.stale = parse_time(event['stale'])
    
    cot.how = parse_how(event['how'])

    point = doc.at_xpath('//event/point')
    if point
      cot.lat = point['lat']&.to_f
      cot.lon = point['lon']&.to_f
      cot.hae = point['hae']&.to_f
      cot.ce = point['ce']&.to_f
      cot.le = point['le']&.to_f
    end

    contact = doc.at_xpath('//event/detail/contact')
    extracted_callsign = contact ? contact['callsign'] : nil
    
    cot.callsign = injected_callsign || extracted_callsign || "Unknown-#{cot.uid}"
    
    cot
  end
  
  # Generates an XML string from the CoT object.
  def to_xml
    # If the user sets the callsign, we should inject it
    now = Time.now.utc
    time_str = (time || now).iso8601
    start_str = (start || now).iso8601
    stale_str = (stale || (now + 600)).iso8601
    
    how_str = "h-g-i-g-o"
    if how.is_a?(Hash)
      parts = []
      parts << (how[:method] == :machine ? 'm' : (how[:method] == :human ? 'h' : how[:method].to_s))
      if how[:domain]
        parts << (how[:domain] == :gps ? 'g' : (how[:domain] == :estimated ? 'e' : (how[:domain] == :calculated ? 'c' : how[:domain].to_s)))
      end
      if how[:details]
        parts.concat(how[:details])
      end
      how_str = parts.join('-') unless parts.empty?
    elsif how.is_a?(String)
      how_str = how
    end

    builder = Nokogiri::XML::Builder.new(encoding: 'UTF-8') do |xml|
      xml.event(version: "2.0", uid: uid, type: type || "a-f-G-U-C", how: how_str, time: time_str, start: start_str, stale: stale_str) do
        xml.point(lat: lat || 0.0, lon: lon || 0.0, hae: hae || 0.0, ce: ce || 9999999.0, le: le || 9999999.0)
        xml.detail do
          xml.contact(callsign: callsign)
        end
      end
    end
    builder.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML | Nokogiri::XML::Node::SaveOptions::NO_DECLARATION).strip
  end

  # Cleans an array of CoTs by removing points without GPS lock and 
  # points that represent an impossibly high velocity jump from the previous point.
  # Returns the cleaned array.
  def self.clean_tracks(cots_array, max_velocity_mps: 100)
    cleaned_cots = []
    
    # Process user by user to calculate velocity correctly
    grouped_cots = cots_array.group_by(&:uid)
    
    grouped_cots.each do |uid, cots|
      sorted = cots.sort_by { |c| c.time || Time.at(0) }
      
      # Step 1: Filter out those without valid GPS locks
      gps_locked = sorted.select(&:valid_gps?)
      
      # Step 2: Filter out unrealistic velocity spikes
      last_valid_cot = nil
      gps_locked.each do |cot|
        if last_valid_cot.nil?
          cleaned_cots << cot
          last_valid_cot = cot
        else
          vel = last_valid_cot.velocity_to(cot)
          if vel && vel <= max_velocity_mps
            cleaned_cots << cot
            last_valid_cot = cot
          else
            # Skipping this point because it's a ridiculous jump
          end
        end
      end
    end
    
    cleaned_cots
  end

  # Generates a GeoJSON FeatureCollection from an array of CoTs.
  # Creates a LineString for each user's track, plus Point features for individual reports.
  def self.to_geojson(cots_array)
    features = []

    # Group CoTs by UID
    grouped_cots = cots_array.group_by(&:uid)

    grouped_cots.each do |uid, cots|
      # Sort chronologically
      sorted_cots = cots.sort_by { |c| c.time || Time.at(0) }
      
      # Filter out CoTs missing lat/lon
      valid_cots = sorted_cots.select { |c| c.lat && c.lon }
      next if valid_cots.empty?
      
      callsign = valid_cots.first.callsign

      # 1. Generate the LineString Track (only if > 1 point)
      if valid_cots.size > 1
        line_coords = valid_cots.map { |c| [c.lon, c.lat, c.hae || 0.0] }
        
        features << {
          type: "Feature",
          geometry: {
            type: "LineString",
            coordinates: line_coords
          },
          properties: {
            uid: uid,
            callsign: callsign,
            feature_type: "track",
            start_time: valid_cots.first.time&.iso8601,
            end_time: valid_cots.last.time&.iso8601,
            point_count: valid_cots.size
          }
        }
      end

      # 2. Generate individual Points
      valid_cots.each do |cot|
        how_str = "Unknown"
        if cot.how.is_a?(Hash)
          method_str = cot.how[:method] ? cot.how[:method].to_s.capitalize : ''
          domain_str = cot.how[:domain] ? cot.how[:domain].to_s.capitalize : ''
          how_str = "#{method_str} / #{domain_str}".strip.sub(%r{^/\s*|\s*/$}, '')
        elsif cot.how.is_a?(String)
          how_str = cot.how
        end

        features << {
          type: "Feature",
          geometry: {
            type: "Point",
            coordinates: [cot.lon, cot.lat, cot.hae || 0.0]
          },
          properties: {
            uid: uid,
            callsign: cot.callsign,
            feature_type: "point",
            type: cot.type,
            time: cot.time&.iso8601,
            stale: cot.stale&.iso8601,
            how: how_str,
            ce: cot.ce,
            le: cot.le
          }
        }
      end
    end

    JSON.pretty_generate({
      type: "FeatureCollection",
      features: features
    })
  end

  # Haversine distance in meters between this CoT and another CoT
  def distance_to(other_cot)
    return nil unless lat && lon && other_cot.lat && other_cot.lon

    rad_per_deg = Math::PI / 180.0
    r = 6371000.0 # Earth radius in meters

    dlat_rad = (other_cot.lat - lat) * rad_per_deg
    dlon_rad = (other_cot.lon - lon) * rad_per_deg

    lat1_rad, lon1_rad = lat * rad_per_deg, lon * rad_per_deg
    lat2_rad, lon2_rad = other_cot.lat * rad_per_deg, other_cot.lon * rad_per_deg

    a = Math.sin(dlat_rad / 2)**2 + Math.cos(lat1_rad) * Math.cos(lat2_rad) * Math.sin(dlon_rad / 2)**2
    c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a))

    r * c
  end

  # Velocity in meters per second from this CoT to another CoT
  def velocity_to(other_cot)
    return nil unless time && other_cot.time
    dist = distance_to(other_cot)
    return nil unless dist

    time_diff = (other_cot.time - time).abs
    return 0.0 if time_diff == 0

    dist / time_diff
  end

  # True if the point is likely derived from a valid GPS lock
  def valid_gps?
    # Reject if CE (Circular Error) is the default 9999999.0
    return false if ce && ce >= 9999999.0
    
    # Reject if HOW domain is estimated
    if how.is_a?(Hash)
      return false if how[:domain] == :estimated
    elsif how.is_a?(String)
      return false if how.include?('e') # crude fallback for "h-e" or "m-e"
    end
    
    true
  end

  private

  def self.parse_time(time_str)
    return nil unless time_str
    Time.parse(time_str) rescue nil
  end
end
