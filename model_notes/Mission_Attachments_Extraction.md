# Extracted Files and Attachments in TAK Missions

When dealing with Missions (Data Sync Workspaces) in TAK, files and attachments can manifest in two different ways depending on how the user shared them (via explicit Chat or via the Mission workspace).

## 1. The Mission `contents` Array (Workspace Files)

If a user attaches an image, map layer, or document to the Mission itself, it bypassing the chat `uids` entirely. Instead, the server updates the `contents` array in the JSON response of the `/Marti/api/missions` endpoint.

Here is an example payload from the `xxxxxx-xxxx` mission showing a `.jpg` image and several `.xml` map layers appended to the workspace:

```json
"contents": [
  {
    "data": {
      "mimeType": "application/octet-stream",
      "name": "SOME_MAP.xml",
      "submitter": "USER",
      "uid": "00000000-0000-0000-0000-000000000000",
      "hash": "0000000000000000000000000000000000000000000000000000000000000000",
      "size": 000
    },
    "timestamp": "2026-00-00T00:00:00.000Z",
    "creatorUid": "ANDROID-0000000000000000"
  },
  {
    "data": {
      "mimeType": "image/jpeg",
      "name": "000.jpg",
      "submitter": "UserDelta",
      "uid": "00000000-0000-0000-0000-000000000000",
      "hash": "0000000000000000000000000000000000000000000000000000000000000000",
      "size": 0
    },
    "timestamp": "2026-00-00T00:00:00.000Z",
    "creatorUid": "ANDROID-0000000000000000"
  }
]
```

### How to Download These Files:
You can extract these files natively using the `TAKConnection` library by passing the **SHA-256 `hash`** to the asset downloader:

```ruby
# Downloads 684.jpg to your local ./downloads folder
tak.download_asset("0000000000000000000000000000000000000000000000000000000000000000", "000.jpg")
```

---

## 2. Inline Chat Attachments (`<__chatlinks>`)

If a user explicitly hits the "Attachment" paperclip inside an active Chat session (rather than just dropping a file into the Mission package), ATAK sends a standard `b-t-f` CoT message containing a proprietary `<__chatlinks>` XML node inside the `<detail>` section.

According to the `atak-civ/atak/ATAK/app/src/main/java/com/atakmap/android/chat/ChatDataPackageService.java` source code, the structure looks like this:

```xml
<event version="2.0" uid="GeoChat.ANDROID-..." type="b-t-f" ...>
  <detail>
    <__chat senderCallsign="UserBravo" chatroom="alpha-team" .../>
    <remarks>Check out this photo.</remarks>
    <__chatlinks>
       <item name="target_building.jpg" uid="file-uid-or-hash" />
    </__chatlinks>
  </detail>
</event>
```

### How to Handle Inline Links:
If your script comes across a chat message with a `<__chatlinks>` tag, you can parse the `name` and `uid` out using Nokogiri (`doc.xpath('//__chatlinks/item')`). You then take that UID/Hash and feed it to the standard Data Sync / Mission API to pull the actual bytes.
