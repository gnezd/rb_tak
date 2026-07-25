require 'zip'

def extract_manifest(filepath)
  puts "=== Manifest for #{filepath} ==="
  begin
    Zip::File.open(filepath) do |zip_file|
      manifest_entry = zip_file.find { |entry| entry.name == 'MANIFEST/manifest.xml' }
      if manifest_entry
        puts manifest_entry.get_input_stream.read
      else
        puts "No manifest.xml found."
      end
    end
  rescue => e
    puts "Error: #{e.message}"
  end
  puts "\n"
end

def extract_cots(filepath)
  puts "=== CoTs for #{filepath} ==="
  begin
    Zip::File.open(filepath) do |zip_file|
      zip_file.each do |entry|
        if entry.name.end_with?('.cot')
          puts "--- #{entry.name} ---"
          puts entry.get_input_stream.read
        end
      end
    end
  rescue => e
    puts "Error: #{e.message}"
  end
  puts "\n"
end

extract_manifest('downloads/mission_alpha.zip')
extract_cots('downloads/mission_alpha.zip')
