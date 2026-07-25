# TAK API Project

A toolkit and Ruby library for interacting with TAK (Tactical Assault Kit) Servers via their REST and streaming mTLS APIs.

## Setup

Ensure your `config/server-config.json` contains your server credentials, and that you have a valid `user1.p12` client certificate (which can be generated using the enrollment script) in the root directory.

## CLI Toolkit (`tak_toolkit.rb`)

A command-line interface wrapper for quickly interacting with the TAK Server.

### Usage:
`ruby tak_toolkit.rb <command> [args]`

### Commands:
* `login` - Test mTLS authentication and login.
* `users` - List all connected and disconnected users on the server.
* `assets` - List all mission packages and synced data files.
* `download <hash> [filename]` - Download a specific asset by its SHA-256 hash.
* `cot <uid> <lat> <lon> [callsign]` - Post a one-off Cursor on Target (CoT) location marker.
* `missions` - List active collaborative missions/workspaces.
* `groups` - List available server groups and channels.
* `video` - List configured drone/video feeds from the Video Connection Manager (VCM).
* `history <uid>` - Fetch raw XML CoT/chat history for a specific UID.

---

## Ruby Library (`TAKConnection`)

The `TAKConnection` class located in `lib/tak_connection.rb` encapsulates all mTLS socket and HTTP operations to provide a clean interface.

### Initialization
```ruby
require_relative 'lib/tak_connection'

tak = TAKConnection.new('server.domain.com', 'client_cert.p12', 'cert_password')
```

### Available Methods

#### `test_login`
* **Returns:** `Boolean` (true if authentication succeeds).

#### `list_users`
* **Returns:** Array of Hashes containing user endpoints (e.g., `callsign`, `uid`, `team`, `lastStatus`).

#### `list_assets`
* **Returns:** Array of Hashes representing data sync packages (e.g., `Hash`, `Name`, `Size`, `MIMEType`).

#### `download_asset(hash, filename = nil)`
* **Args:**
  * `hash`: The SHA-256 hash of the asset.
  * `filename`: Optional filename to save as. Defaults to `asset_<hash>.zip`.
* **Returns:** String path to the downloaded file in the `./downloads/` directory.

#### `post_cot(uid, lat, lon, callsign = 'API-Bot', team = 'Cyan', role = 'Team Member')`
* **Description:** Posts a single CoT location marker to the streaming socket. Note: This will not maintain a "Connected" status as it closes the socket immediately.
* **Returns:** `Boolean` (true if sent successfully).

#### `monitor_stream`
* **Description:** Maintains an open connection and yields a block with raw XML CoT messages continuously as they arrive from the server.
* **Example:**
  ```ruby
  tak.monitor_stream do |xml_data|
    puts xml_data
  end
  ```

#### `list_missions`
* **Returns:** Array of Hashes representing active missions.

#### `list_groups`
* **Returns:** Array of Hashes representing server groups.

#### `video_feeds`
* **Returns:** Raw XML String of VCM video feeds.

#### `cot_history(uid, start_time = nil, end_time = nil)`
* **Args:**
  * `uid`: The target UID (user or chatroom).
  * `start_time`: Optional epoch milliseconds.
  * `end_time`: Optional epoch milliseconds.
* **Returns:** Raw XML String of historical CoT events.

---

## TODOs & Mysteries
* **TAK Server Time Filtering Issue:** When using the `start_time` and `end_time` epoch parameters in the `/Marti/api/cot/xml/{uid}/all` endpoint, the server consistently returned 0 points (even when valid points existed in the requested window). As a temporary workaround, scripts pull *all* points for a UID and filter them locally using Ruby's `Time` object. Need to investigate if the specific TAK Server version requires strings instead of epoch milliseconds, or if there is a timezone offset bug inside the Marti database layer.
