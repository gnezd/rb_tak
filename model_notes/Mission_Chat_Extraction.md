# TAK Server Missions and Chat Extraction

During an exploration of the `TAK` server, feeds named `alpha-team`, `bravo-team`, and `common-info` were discovered. These feeds are natively modeled as **Missions** (collaborative workspaces) in the TAK Server architecture.

## 1. What are these Feeds?

In TAK, a **Mission** is an active workspace that syncs files, map layers, user presence, and group chats to all subscribed clients. 
When users open the "Missions" tool in ATAK and send a chat message inside `alpha-team`, the TAK server routes that message to all subscribers of the mission and stores a persistent reference to the message's UID within the Mission's metadata.

You can retrieve these feeds by hitting the `/Marti/api/missions` endpoint (or using `TAKConnection#list_missions`).

The JSON representation of the `alpha-team` mission looks like this:
```json
{
  "name": "alpha-team",
  "guid": "42c5bf7c-26c7-4cc4-a53d-9b73f16f2111",
  "uids": [
    {
      "data": "GeoChat.ANDROID-e47f2a4110af5166.your-tak-server.domain.com-8443-ssl-alpha-team.47fdd6d2-aa31-4473-bf8a-377fb2032699",
      "timestamp": "2026-07-25T02:12:42.948Z",
      "creatorUid": "ANDROID-e47f2a4110af5166"
    }
  ]
}
```

The `uids` array tracks all CoT events associated with this mission, including chat messages, user-drawn shapes, and uploaded data.

---

## 2. Anatomy of a Chat CoT Message

Chat messages in TAK are broadcast as Cursor on Target (CoT) events with the specific type `b-t-f` (Bits - Text - Freetext).

When a message is sent to a Mission chatroom, the UID follows a specific pattern:
`GeoChat.<sender_uid>.<chatroom_uid>.<msg_uuid>`

If we query the server's history endpoint (`/Marti/api/cot/xml/{uid}/all`) using that specific UID, it returns the raw XML of the chat event. Here is what an extracted chat message looks like:

```xml
<event version="2.0" uid="GeoChat.ANDROID-e47f2a41.your-tak-server.domain.com-8443-ssl-alpha-team.47fdd6d2" type="b-t-f" time="2026-07-25T02:12:42Z" start="2026-07-25T02:12:42Z" stale="2026-07-26T02:12:27Z" how="h-g-i-g-o">
  <point lat="25.033961" lon="121.545334" hae="46.652" ce="100.0" le="9999999.0"/>
  <detail>
    <__chat parent="DataSyncMissionsList" groupOwner="false" messageId="47fdd6d2" chatroom="alpha-team" id="your-tak-server.domain.com-8443-ssl-alpha-team" senderCallsign="UserAlpha">
      <chatgrp uid0="ANDROID-e47f2a41" uid1="your-tak-server.domain.com-8443-ssl-alpha-team" id="your-tak-server.domain.com-8443-ssl-alpha-team"/>
    </__chat>
    <link uid="ANDROID-e47f2a41" type="a-f-G-U-C" relation="p-p"/>
    <remarks source="BAO.F.ATAK.ANDROID-e47f2a41" to="your-tak-server.domain.com-8443-ssl-alpha-team" time="2026-07-25T02:12:27.757Z">Message received, moving out.</remarks>
    <marti>
      <dest mission="alpha-team"/>
    </marti>
  </detail>
</event>
```

### Key Fields for Data Extraction:
*   **Sender Callsign:** Found inside `<__chat senderCallsign="..."/>`.
*   **Message Body:** Found as the text node inside `<remarks>`.
*   **Timestamp:** The `time` attribute on the root `<event>` tag.
*   **Mission Binding:** `<marti><dest mission="alpha-team"/></marti>` binds it to the mission.

---

## 3. How to Extract the Chat Messages Programmatically

Using the `TAKConnection` library, we can programmatically dump the full chat history of any Mission by retrieving the mission metadata, extracting the GeoChat UIDs, and querying them.

### Ruby Extraction Script

```ruby
require 'json'
require 'nokogiri'
require_relative 'lib/tak_connection'

# 1. Initialize Connection
config = JSON.parse(File.read('config/server-config.json'))
tak = TAKConnection.new(config['DOMAIN'], config['USER_CERT'], config['CERT_PASSWORD'])

missions = tak.list_missions || []

['alpha-team', 'bravo-team', 'common-info'].each do |mission_name|
  puts "=== Mission: \#{mission_name} ==="
  mission = missions.find { |m| m['name'] == mission_name }
  next unless mission
  
  # 2. Extract UIDs associated with this Mission
  chat_uids = mission['uids'] || []
  
  # Sort chronologically by timestamp
  sorted_uids = chat_uids.sort_by { |u| u['timestamp'] }
  
  sorted_uids.each do |uid_info|
    msg_uid = uid_info['data']
    
    # Filter to only process GeoChat messages
    next unless msg_uid.start_with?('GeoChat.')
    
    # 3. Fetch the raw XML of the CoT event from the server database
    cots = tak.cot_history(msg_uid)
    next unless cots && cots.any?
    
    doc = Nokogiri::XML(cots.first.raw_xml)
    
    # 4. Extract Chat Data
    sender = doc.at_xpath('//__chat')&.[]('senderCallsign') || uid_info['creatorUid']
    message = doc.at_xpath('//remarks')&.text
    timestamp = doc.at_xpath('//event')&.[]('time')
    
    puts "[\#{timestamp}] \#{sender}: \#{message}"
  end
  puts ""
end
```

### Expected Output
When executed against the server, it will parse the Chinese-language chats correctly:
```text
=== Mission: alpha-team ===
[2026-07-25T02:12:42Z] UserAlpha: Message received, moving out.
[2026-07-25T02:34:15Z] UserAlpha: Fire report acknowledged.
[2026-07-25T02:35:53Z] UserBravo: Requesting fire support from commander.

=== Mission: bravo-team ===
[2026-07-25T02:10:27Z] UserAlpha: Ready to depart.
[2026-07-25T02:13:14Z] UserCharlie : I want to sleep a bit more.
[2026-07-25T02:16:00Z] UserDelta: See you at the main gate.
```

### Important Design Note for Toolkit Developers
When pulling XML strings through `TAKConnection#cot_history`, be sure to use `cot.raw_xml` and parse it via `Nokogiri`. Do **not** use `cot.to_xml`, as the internal CoT serialization builder forcefully truncates unknown child nodes inside `<detail>`, which will delete the `<remarks>` and `<__chat>` payloads!
