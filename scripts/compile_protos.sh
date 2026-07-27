#!/bin/bash
# A helper script to compile the .proto schemas into Ruby classes
# Requires grpc-tools and google-protobuf gems.

echo "Compiling TAK Protobuf schemas..."
grpc_tools_ruby_protoc -I lib/takproto --ruby_out=lib/takproto lib/takproto/*.proto

if [ $? -eq 0 ]; then
  echo "Success! Compiled Ruby protobuf classes are in lib/takproto/"
else
  echo "Compilation failed. Ensure grpc-tools is installed (gem install grpc-tools)."
fi
