require_relative 'lib/tak_connection'
require 'json'

CONFIG_FILE = 'config/server-config.json'
config = JSON.parse(File.read(CONFIG_FILE))
P12_FILE = config['USER_CERT']
P12_PASS = config['CERT_PASSWORD']
tak = TAKConnection.new(config['DOMAIN'], P12_FILE, P12_PASS)

assets = tak.list_assets
if assets && !assets.empty?
  puts "Found #{assets.size} assets. Downloading..."
  Dir.mkdir('downloads') unless Dir.exist?('downloads')
  
  assets.each do |asset|
    hash = asset['Hash']
    name = asset['Name']
    
    # Safe filename
    filename = name.gsub(/[^0-9A-Za-z.\-]/, '_')
    
    # Some assets might not have extensions in Name but MIMEType tells us
    mime = asset['MIMEType']
    if mime == 'application/zip' || mime == 'application/x-zip-compressed'
      filename += '.zip' unless filename.downcase.end_with?('.zip')
    elsif mime == 'application/octet-stream' && asset['Keywords'] && asset['Keywords'].include?('CONTENTTYPE_External Native Data')
      filename += '.xml' unless filename.downcase.end_with?('.xml')
    end
    
    puts "Downloading #{name} (Hash: #{hash}) -> #{filename}"
    tak.download_asset(hash, filename)
  end
  puts "All downloads complete!"
else
  puts "No assets found or failed to fetch assets."
end
