#!/usr/bin/env ruby

require 'json'
require_relative '../lib/tak_connection'
require 'pry'

# TAK Configuration
CONFIG_FILE = 'config/server-config.json'

unless File.exist?(CONFIG_FILE)
  puts "Error: Missing #{CONFIG_FILE}"
  exit 1
end

config = JSON.parse(File.read(CONFIG_FILE))

P12_FILE = config['USER_CERT']
P12_PASS = config['CERT_PASSWORD']
REST_PORT = 8443
STREAM_PORT = 8089

unless File.exist?(P12_FILE)
  puts "Error: Missing #{P12_FILE}"
  exit 1
end

DOMAIN = config['DOMAIN']

tak = TAKConnection.new(DOMAIN, P12_FILE, P12_PASS, REST_PORT, STREAM_PORT)

binding.pry