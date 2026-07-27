# Implementing Protobuf in Ruby (`TAKConnection`)

While the TAK Server allows a graceful fallback to XML-only streaming (by simply ignoring the server's protocol negotiation messages), bandwidth-sensitive deployments may require the client to speak the binary `takproto` protocol. 

This guide outlines exactly how a Ruby developer can upgrade `TAKConnection` to support Protobuf.

## Step 1: Compiling the `.proto` Files
The official `takproto` definitions are included in this project under `lib/takproto/`. 
To use them in Ruby, you must have the `grpc-tools` or `google-protobuf` gems installed on your system.

```bash
gem install google-protobuf grpc-tools

# Compile the protos into Ruby classes
mkdir -p lib/proto_ruby
grpc_tools_ruby_protoc -I lib/takproto --ruby_out=lib/proto_ruby lib/takproto/*.proto
```
This generates files like `takmessage_pb.rb`, `cotevent_pb.rb`, etc.

## Step 2: The XML Negotiation Phase
Before switching to binary, the client and server negotiate via standard XML CoT messages over the TLS socket.

1. **Server Advertises (`TYPE_SUPPORT`)**: The TAK server will send a CoT event with `type="t-x-takp-v"`. Inside its `<detail>` node, it will contain:
   ```xml
   <TakControl><TakProtocolSupport version="1"/></TakControl>
   ```
2. **Client Requests (`TYPE_REQUEST`)**: The Ruby client must respond with a CoT event of `type="t-x-takp-q"` requesting version 1.
3. **Server Approves (`TYPE_RESPONSE`)**: The server replies with `type="t-x-takp-r"`. If `<TakResponse status="true"/>`, the connection immediately transitions to binary.

## Step 3: Binary Framing (Magic Byte & Varint)
Once the protocol is upgraded, the stream drops XML entirely. Every incoming and outgoing message is framed identically:
1. **Magic Byte**: The 8-bit hex `0xBF` (Decimal 191).
2. **Varint Length**: A Google Base 128 Varint indicating the byte size of the payload.
3. **Protobuf Payload**: The serialized bytes of an `atakmap.commoncommo.protobuf.v1.TakMessage`.

### Ruby Varint Decoder Example
Because Protobuf length prefixes are Base 128 Varints, here is a pure Ruby snippet to decode the length from the socket:

```ruby
def read_varint(socket)
  shift = 0
  result = 0
  loop do
    byte = socket.read(1).ord
    result |= (byte & 0x7f) << shift
    break if (byte & 0x80) == 0
    shift += 7
  end
  result
end
```

### Reading the Protobuf Stream Example
```ruby
require_relative 'proto_ruby/takmessage_pb'

def read_takproto(socket)
  magic = socket.read(1)
  if magic.ord == 191 # 0xBF
    len = read_varint(socket)
    payload = socket.read(len)
    
    # Parse the root TakMessage
    tak_msg = Atakmap::Commoncommo::Protobuf::V1::TakMessage.decode(payload)
    
    if tak_msg.cotEvent
      puts "Received CoT Event: \#{tak_msg.cotEvent.uid}"
    end
  end
end
```

## Step 4: Writing Binary Protobuf
To send your own location or a chat message:
1. Construct the `CotEvent` using the generated Protobuf classes.
2. Wrap it in a `TakMessage`.
3. Encode it to bytes.
4. Prepend `0xBF` and the encoded Varint length.
5. Write it to the socket.

```ruby
def encode_varint(int)
  bytes = []
  while int > 127
    bytes << ((int & 0x7F) | 0x80)
    int >>= 7
  end
  bytes << (int & 0x7F)
  bytes.pack('C*')
end

def send_takproto(socket, tak_message)
  payload = Atakmap::Commoncommo::Protobuf::V1::TakMessage.encode(tak_message)
  socket.write([191].pack('C')) # Magic Byte
  socket.write(encode_varint(payload.bytesize))
  socket.write(payload)
  socket.flush
end
```

By following this architecture, `TAKConnection` can act as a fully compliant, bandwidth-optimized `takproto` client.
