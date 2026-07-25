# TAK Server API Endpoints Extracted from ATAK Source Code

Based on a reverse engineering analysis of the ATAK Android app source code (`atak-civ-src`), the following REST API and stream endpoints have been identified. These are used by ATAK to communicate with the TAK server for mission packages, profiles, tracks, streaming CoT data, and other functionalities.

## 1. Mission Package (Sync) APIs
These endpoints are managed partly by ATAK’s HTTP REST operations and partly by the native `commoncommo` library to synchronize zip-based mission packages.

*   **`GET /sync/content`**
    *   **Purpose:** Downloads the contents of a mission package from the TAK server.
    *   **Parameters:**
        *   `hash` (string): The SHA-256 hash of the mission package.
        *   `offset` (integer, optional): The byte offset to resume downloading.
*   **`GET /sync/search`**
    *   **Purpose:** Queries/searches the TAK server for available mission packages.
    *   **Parameters:** 
        *   `keywords` (string): Usually set to `missionpackage`.
        *   `resultCount` (integer, optional).
*   **`GET /sync/missionquery`**
    *   **Purpose:** Checks if a specific mission package already exists on the TAK server before initiating an upload.
    *   **Parameters:** `hash` (SHA-256 string).
*   **`POST /sync/missionupload`**
    *   **Purpose:** Uploads a mission package to the TAK server via `multipart/form-data`.
    *   **Form Parameters:**
        *   `hash` (string): SHA-256 hash of the file.
        *   `filename` (string): The name of the zip file.
        *   `creatorUid` (string): The UID of the client uploading the file.
        *   `assetfile` (file): The actual zipped mission package payload.
*   **`PUT /api/sync/metadata/{hash}/tool`**
    *   **Purpose:** Updates the visibility or "tool" metadata on an uploaded mission package.
    *   **Path Variable:** `{hash}` is the SHA-256 hash of the package.
    *   **Payload:** Raw text body containing `public` or `private`.

## 2. Client & Server Group APIs
Used for retrieving network rosters and managing channel/group subscriptions.

*   **`GET /api/clientEndPoints`**
    *   **Purpose:** Retrieves a list of clients and endpoints currently connected to the TAK server.
*   **`GET /api/groups/all`**
    *   **Purpose:** Retrieves all server groups available on the connected TAK server.
    *   **Parameters:**
        *   `useCache` (boolean, typically `true`).
        *   `sendLatestSA` (boolean, optional).
*   **`PUT /api/groups/active`**
    *   **Purpose:** Sets or updates the active server groups for a given client.
    *   **Parameters:** `clientUid` (string).
    *   **Payload:** `application/json` containing a list of the active group names.

## 3. CoT (Cursor on Target) APIs
APIs for querying specific CoT events and history stored in the server's database.

*   **`GET /api/cot/xml/{uid}`**
    *   **Purpose:** Retrieves a specific CoT event in XML format by its UID.
*   **`GET /api/cot/xml/{uid}/all`**
    *   **Purpose:** Retrieves the CoT history for a specific UID within an optional time window.
    *   **Parameters:**
        *   `start` (long, optional): Epoch timestamp in milliseconds.
        *   `end` (long, optional): Epoch timestamp in milliseconds.

## 4. Device Profile & Certificate (TLS) APIs
Used for automatic enrollment, certificate provisioning, and syncing configuration profiles.

*   **`GET /api/tls/profile/enrollment`**
    *   **Purpose:** Enrolls a client and downloads its initial TLS certificate profile. 
    *   **Parameters:** `clientUid` (string). *Note: Allows Basic Auth over port 8446.*
*   **`GET /api/device/profile/connection`**
    *   **Purpose:** Retrieves a standard device connection profile.
    *   **Parameters:** `clientUid` (string), `syncSecago` (integer).
*   **`GET /api/tls/profile/tool/{tool}/file`**
    *   **Purpose:** Downloads a specific file associated with a tool in a TLS profile.
    *   **Parameters:** `relativePath` (string), `clientUid` (string), `syncSecago` (integer, optional).
*   **`GET /api/device/profile/tool/{tool}`**
    *   **Purpose:** Downloads a zipped device profile associated with a specific tool.
    *   **Parameters:** `clientUid` (string), `syncSecago` (integer, optional).

## 5. Track Management APIs
Used for syncing historical "breadcrumb" tracks for users.

*   **`GET /ExportMissionKML`**
    *   **Purpose:** Queries and downloads user tracks from the server in KMZ format.
    *   **Parameters:**
        *   `startTime` (string): Formatted KML date-time string.
        *   `endTime` (string): Formatted KML date-time string.
        *   `uid` (string): Target client UID.
        *   `multiTrackThreshold` (integer).
        *   `extendedData`, `format`, `optimizeExport`.
*   **`POST /TracksKML`**
    *   **Purpose:** Uploads local user tracks (KML) to the TAK server.
    *   **Parameters:** `uid`, `callsign`, `cotType`, `groupName`, `groupRole`.
    *   **Payload:** File entity of the local KML file.

## 6. Video Connection Manager (VCM) APIs
APIs to synchronize and share active video feeds across the network.

*   **`GET /vcm`**
    *   **Purpose:** Retrieves the current list of video streams and configurations from the Video Connection Manager.
*   **`POST /vcm`**
    *   **Purpose:** Posts a new video connection list to the VCM.
    *   **Payload:** XML representation of the video connection (`text/xml`).

## 7. Server Maintenance & Miscellaneous APIs
*   **`GET /api/version` and `GET /api/version/config`**
    *   **Purpose:** Retrieves the TAK server version and server configuration details.
*   **`POST /ErrorLog`**
    *   **Purpose:** Uploads client error and crash logs to the TAK server.
    *   **Parameters:** `platform` (e.g., ATAK), `uid`, `callsign`, `majorVersion`, `minorVersion`.
    *   **Payload:** Base64-encoded `text/plain` file containing the export error log.
