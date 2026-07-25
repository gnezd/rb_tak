require 'zip'

def inspect_zip(filepath)
  puts "Inspecting #{filepath}:"
  begin
    Zip::File.open(filepath) do |zip_file|
      zip_file.each do |entry|
        puts "  - #{entry.name} (#{entry.size} bytes)"
      end
    end
  rescue => e
    puts "  Error reading zip: #{e.message}"
  end
  puts ""
end

inspect_zip('downloads/mission_alpha.zip')
inspect_zip('downloads/mission_bravo.zip')
inspect_zip('downloads/staff.zip')
inspect_zip('downloads/test123.zip')
