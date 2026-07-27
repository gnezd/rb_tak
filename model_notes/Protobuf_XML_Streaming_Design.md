# Protobuf vs XML Streaming in TAK Server

Based on an analysis of the ATAK-CIV source code (`takproto` and `commoncommo/core/impl/`), the streaming protocol mechanism relies on **seamless in-stream negotiation**, natively favoring XML as the baseline fallback.

## The Protocol Selection Mechanism

1.  **Initial Connection:** All connections begin as an XML stream.
2.  **Server Advertisement:** The TAK Server will send an XML CoT message containing a `<takControl>` node with `type="t-x-takp-v"` (`TakControlType::TYPE_SUPPORT`). This advertises the Protobuf versions and extensions the server supports.
3.  **Client Response:** If a client wishes to upgrade the connection, it sends back an XML CoT message with `type="t-x-takp-q"` (`TakControlType::TYPE_REQUEST`) requesting version 1.
4.  **Server Acknowledgment:** The server replies with `type="t-x-takp-r"` (`TakControlType::TYPE_RESPONSE`). 
5.  **The Switch:** Both client and server immediately switch to Protobuf. The framing switches from XML strings to a binary protocol prefixed by a magic byte `0xBF` (`191` in decimal), followed by a Varint length, and the Protobuf payload.
6.  **The Fallback (XML Only):** If the client ignores the `t-x-takp-v` support advertisement (or responds negatively), **the server safely defaults to keeping the entire connection in standard XML data streaming.**

---

## Evolving `TAKConnection` into a Fully Functional Client

Because of the graceful fallback to XML, we can build a fully featured client in Ruby without needing to bind to the complex binary `takproto` C++ library. 

Here are the architectural strategies to make `TAKConnection` fully capable:

### 1. Persistent Stream Listening
The script should maintain a persistent TCP/TLS reading thread that continuously yields incoming XML blocks. By simply ignoring (or dropping) any `t-x-takp-v` negotiation events, we guarantee all situational awareness data arrives as parseable XML text.

### 2. Participating in Chats (GeoChat)
Chat participation is managed by sending CoT events of `type="b-t-f"` (Remarks / Freetext). 
*   **UID Formatting:** Set the event UID to `GeoChat.<senderUid>.<conversationId>.<messageId>`.
*   **Detail Node:** A chat event populates the `<remarks>` node inside `<detail>`:
    ```xml
    <detail>
      <remarks source="BAO.F.ATAK.client_uid" to="target_uid">Hello World</remarks>
      <__chat parent="conversationId" groupOwner="false" chatroom="Room Name" />
    </detail>
    ```
*   **Method Idea:** `tak.send_chat(room_uid, message)` helper that constructs and flushes this XML via the socket.

### 3. Appearing Online & Updating Coordinates
To appear strictly online (and not as a disconnected dot), the client must periodically broadcast its own position and status before the `stale` threshold expires.
*   **Heartbeat Loop:** A background thread (`Thread.new`) that loops every 60 seconds.
*   **Status Event:** Push a CoT event of `type="a-f-G-U-C"` (or another defined profile type). The UID **must** match the CN (Common Name) of the mTLS certificate.
*   **Configurable Errors:** The `<point>` node allows setting `ce` (Circular Error) and `le` (Linear Error). 
    *   To appear online but indicate a spoofed/unknown location, `TAKConnection` can offer an `update_location(lat, lon, hae, ce, le)` method. 
    *   Setting `ce="9999999.0"` acts as an indicator that the device is online but lacks a GPS lock. Setting it to `3.0` indicates a highly accurate simulated coordinate.

### 4. Connection Keep-Alive (Ping/Pong)
Occasionally, servers will test dead connections by sending `t-x-c-t-r` (Ping/Pong) CoT messages. The client loop should intercept these and immediately bounce them back with the identical UID to maintain socket health.
