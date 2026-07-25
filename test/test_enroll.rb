require 'net/http'
require 'uri'
require 'json'
require 'openssl'
require 'base64'
require 'securerandom'

config = JSON.parse(File.read('config/server-config.json'))
domain = config['DOMAIN']
user = config['USERNAME']
pass = config['PASSWORD']

# Step 1: Fetch Server CSR Configuration
uri = URI.parse("https://#{domain}:8446/Marti/api/tls/config")
http = Net::HTTP.new(uri.host, uri.port)
http.use_ssl = true
http.verify_mode = OpenSSL::SSL::VERIFY_NONE

req = Net::HTTP::Get.new(uri)
req.basic_auth(user, pass)
res = http.request(req)

puts "Config Response: #{res.code}"
puts res.body

# Parse XML to find nameEntries or just build a standard one.
# For simplicity, we just use /O=TAKServer/CN=user1
subject = "/O=TAKServer/CN=#{user}"
puts "Subject: #{subject}"

# Step 2: Generate CSR
key = OpenSSL::PKey::RSA.new(4096)
csr = OpenSSL::X509::Request.new
csr.version = 0
csr.subject = OpenSSL::X509::Name.parse(subject)
csr.public_key = key.public_key
csr.sign(key, OpenSSL::Digest::SHA256.new)

csr_pem = csr.to_pem
puts "CSR Generated"

# Step 3: Sign Client Cert
uuid = SecureRandom.uuid
uri_sign = URI.parse("https://#{domain}:8446/Marti/api/tls/signClient/v2?clientUid=#{uuid}&version=1.0")
req_sign = Net::HTTP::Post.new(uri_sign)
req_sign.basic_auth(user, pass)
req_sign['Accept'] = 'application/xml'
req_sign['Content-Type'] = 'application/octet-stream'
req_sign.body = csr_pem

res_sign = http.request(req_sign)
puts "Sign Response: #{res_sign.code}"
puts res_sign.body

if res_sign.code == '200'
  # Parse XML to get signedCert and ca
  xml = res_sign.body
  signed_cert_b64 = xml.match(/<signedCert>(.*?)<\/signedCert>/m)[1] if xml =~ /<signedCert>/
  ca_b64 = xml.match(/<ca>(.*?)<\/ca>/m)[1] if xml =~ /<ca>/

  signed_cert_pem = "-----BEGIN CERTIFICATE-----\n" + signed_cert_b64.scan(/.{1,64}/).join("\n") + "\n-----END CERTIFICATE-----\n"
  ca_pem = "-----BEGIN CERTIFICATE-----\n" + ca_b64.scan(/.{1,64}/).join("\n") + "\n-----END CERTIFICATE-----\n"
  
  cert = OpenSSL::X509::Certificate.new(signed_cert_pem)
  ca_cert = OpenSSL::X509::Certificate.new(ca_pem)

  p12 = OpenSSL::PKCS12.create(config['CERT_PASSWORD'], user, key, cert, [ca_cert])
  File.write("#{user}.p12", p12.to_der)
  puts "Created #{user}.p12 with password #{config['CERT_PASSWORD']}"
end
