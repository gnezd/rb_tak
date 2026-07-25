require_relative '../lib/tak_connection'
require 'json'
require 'net/http'

CONFIG_FILE = 'config/server-config.json'
config = JSON.parse(File.read(CONFIG_FILE))
P12_FILE = config['USER_CERT']
P12_PASS = config['CERT_PASSWORD']
tak = TAKConnection.new(config['DOMAIN'], P12_FILE, P12_PASS)
http = tak.get_http

endpoints = [
  "/Marti/api/groups/all",
  "/api/groups/all"
]

endpoints.each do |ep|
  req = Net::HTTP::Get.new(ep)
  res = http.request(req)
  puts "Testing: #{ep} -> #{res.code}"
end
