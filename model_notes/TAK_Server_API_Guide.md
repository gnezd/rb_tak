# TAK Server API & Protocol Interaction Guide

This document captures learnings, endpoint discoveries, and practical code snippets for interacting with a standard TAK (Tactical Assault Kit) Server (`your-tak-server.domain.com` was used as the reference implementation during testing). 

These notes are specifically designed to aid future automation or developer agents in building clients, scripts, or integrations that communicate directly with a TAK Server.

## 1. Authentication & Certificate Enrollment

TAK Servers enforce Mutual TLS (mTLS) for all secure communication on their primary data and streaming ports. Before a client can interact with the server's API or data streams, it must enroll and provision a client certificate (`.p12`).

### Quick Connect (Token Enrollment) Flow
The server provides a "Quick Connect" certificate enrollment API running on a dedicated port (usually `8446` or `8443` depending on configuration). This flow utilizes HTTP Basic Auth (or a Bearer Token) to dynamically generate and sign a client certificate.

#### Step 1: Fetch Server CSR Configuration
The server dictates the structure of the Distinguished Name (DN) required for the certificate.
* **Endpoint:** `GET https://<server>:8446/Marti/api/tls/config`
* **Auth:** HTTP Basic Auth (Username: `user`, Password: `<secret_token>`)
* **Response:** XML payload specifying `nameEntries` (e.g., `O=TAKServer`).

#### Step 2: Local CSR Generation
The client must locally generate an RSA 4096-bit private key. It then generates a Certificate Signing Request (CSR).
* **Important:** The client *must* append its own Common Name (`CN=<Username>`) to the DN rules supplied by the server. 
  * Example Subject: `/O=TAKServer/CN=user1`

#### Step 3: Sign the Client Certificate
The client POSTs the base64 PEM-encoded CSR to the server.
* **Endpoint:** `POST https://<server>:8446/Marti/api/tls/signClient/v2?clientUid=<UUID>&version=<ClientVersion>`
* **Auth:** HTTP Basic Auth (Username: `user`, Password: `<secret_token>`)
* **Headers:** 
  * `Accept: application/xml`
  * `Content-Type: application/octet-stream`
* **Payload:** Raw string of the `.pem` CSR.
* **Response:** XML payload containing `<signedCert>` and `<ca>` (Root CA).

#### Step 4: Construct the Keystore
The client takes the returned base64 certificates, wraps them in `-----BEGIN CERTIFICATE-----` footers, and bundles them with the local Private Key into a PKCS12 (`.p12`) file. This `.p12` file is then used as the client certificate for all subsequent mTLS HTTP and streaming connections.

*Reference Ruby Script snippet for this flow is stored in testing artifacts.*

---

## 2. TAK Server API Endpoints

Once a valid `.p12` client certificate is acquired, the client can query the TAK Server's REST API. These endpoints generally reside on port `8443` (or port `8089` for non-TLS/legacy setups, though `8443` is standard for HTTPS). 

* **Auth:** mTLS using the `.p12` keystore. HTTP Basic Auth is NO LONGER required for these endpoints; identity is asserted via the client cert.
* **Headers:** `Accept: application/json` or `application/xml` (Most modern endpoints support JSON).

### Discovered Endpoints:

#### A. Client Discovery & Presence
* **`GET /Marti/api/clientEndPoints`**
  * **Description:** Returns a JSON list of all registered clients, their callsigns, UIDs, Teams, Roles, and current connection status.
  * **Useful fields:** `callsign`, `uid`, `team`, `lastStatus` ("Connected" vs "Disconnected").

#### B. Mission Sync (Data Sync / Packages)
* **`GET /Marti/api/missions`**
  * **Description:** Returns metadata about active "Missions" (collaborative workspaces).
  * **Useful fields:** `name`, `groups` (who has access), `uids` (members), `contents` (files attached to the mission).
* **`GET /Marti/sync/search`**
  * **Description:** Returns a list of all raw Data Sync packages and files available on the server.
  * **Useful fields:** `UID`, `Name`, `Hash`, `Size`, `DownloadPath` (for downloading `.zip` mission packages or `.xml` external data files).

#### C. Video Connection Manager (VCM)
* **`GET /Marti/vcm`**
  * **Description:** Returns an XML list of configured video feeds being brokered by the TAK Server.
  * **Useful fields:** `<address>`, `<alias>`, `<port>`, `<protocol>`, `<path>`. This often contains embedded credentials for RTSP streams (e.g., `rtsp://user:pass@host:port/path`).

#### D. Contacts (Legacy)
* **`GET /Marti/api/contacts/all`**
  * **Description:** Returns a JSON array of active contacts. (Note: On our test server, this returned an empty array `[]` despite `clientEndPoints` returning rich data. Prefer `clientEndPoints` for roster enumeration).

---

## 3. General Implementation Notes

1. **Protocol Namespaces:** TAK heavily utilizes the `Marti` namespace in its URIs. This is a historical artifact from the original "Marti" backend that powered early ATAK deployments.
2. **TLS Verification:** TAK Servers frequently use Self-Signed Certificates or Internal PKI. When building clients, you will almost always need to configure your HTTP client to explicitly trust the `<ca>` returned during the Enrollment phase, or run with TLS Verification disabled (`VERIFY_NONE`) if just probing.
3. **Ruby `Net::HTTP` Quirks:** When passing the `.p12` certificate to Ruby's `Net::HTTP`, ensure you extract the `OpenSSL::PKCS12` object and set both `http.cert` and `http.key` explicitly.
4. **UID Generation:** A TAK client is uniquely identified by its `clientUid` (e.g., `REDACTED`). When writing scripts that impersonate a client, generate a persistent, unique ID (UUIDv4) and reuse it across sessions to avoid creating phantom disconnected users in the server's roster.
