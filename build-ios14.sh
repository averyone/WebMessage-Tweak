#!/bin/bash
# Builds the WebMessage server binary for iOS 14 with a current Xcode, whose
# build system refuses deployment targets below iOS 15. Calls the compilers
# directly instead. Does not build libwebmessage or the preference bundle, and
# never installs anything.
#
# Usage: ./build-ios14.sh   ->  LatestBuild/ios14/WebMessage
set -euo pipefail
cd "$(dirname "$0")"

ROOT=$PWD
OUT=$ROOT/LatestBuild/ios14
DEPS=$OUT/deps
OBJ=$OUT/obj
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
TARGET=arm64-apple-ios14.0
rm -rf "$OBJ"
mkdir -p "$DEPS" "$OBJ"

# Same revisions as Package.resolved
fetch() {
  [ -d "$DEPS/$1" ] || git clone -q "$2" "$DEPS/$1"
  git -C "$DEPS/$1" checkout -q "$3"
}
fetch CocoaAsyncSocket https://github.com/robbiehanson/CocoaAsyncSocket.git 0e00c967a010fc43ce528bd633d032f17158d393
fetch HTTPParserC https://github.com/Building42/HTTPParserC.git 6fa23997359a65eccfc06808ab85f2e121a84290
fetch SQLite.swift https://github.com/stephencelis/SQLite.swift 0a9893ec030501a3956bee572d6b4fdd3ae158a1
fetch SwiftyJSON https://github.com/SwiftyJSON/SwiftyJSON 2b6054efa051565954e1d2b9da831680026cd768
fetch Telegraph https://github.com/Building42/Telegraph aeaffd106d23644f2a89a36c803c18d396031fdf
fetch MRYIPC https://github.com/Muirey03/MRYIPC 77ea5ede76ef7a8b462d9661aeaef7e15f2dfa8c

cc() { xcrun --sdk iphoneos clang -target $TARGET -isysroot "$SDK" -O2 -fobjc-arc -fmodules -w "$@"; }
swift() { xcrun --sdk iphoneos swiftc -target $TARGET -sdk "$SDK" -swift-version 5 -O -wmo -suppress-warnings -I "$OBJ" "$@"; }

# C and Objective-C packages, each with a module map so Swift can import it
c_module() { # name, header directory, sources...
  local name=$1 headers=$2; shift 2
  mkdir -p "$OBJ/$name"
  echo "module $name { umbrella \"$headers\" export * }" > "$OBJ/$name/module.modulemap"
  for src in "$@"; do
    cc -I "$headers" -c "$src" -o "$OBJ/$(basename "$src").o"
  done
}
c_module CocoaAsyncSocket "$DEPS/CocoaAsyncSocket/Source/GCD" "$DEPS"/CocoaAsyncSocket/Source/GCD/*.m
c_module HTTPParserC "$DEPS/HTTPParserC/Sources" "$DEPS/HTTPParserC/Sources/http_parser.c"
c_module SQLiteObjc "$DEPS/SQLite.swift/Sources/SQLiteObjc/include" "$DEPS/SQLite.swift/Sources/SQLiteObjc/SQLiteObjc.m"

swift_module() { # name, source directory
  local srcs=()
  while IFS= read -r f; do srcs+=("$f"); done < <(find "$2" -name '*.swift' | sort)
  swift -parse-as-library -D SWIFT_PACKAGE -module-name "$1" -emit-module -emit-module-path "$OBJ/$1.swiftmodule" \
    -emit-object -o "$OBJ/$1.o" "${srcs[@]}"
}
swift_module SQLite "$DEPS/SQLite.swift/Sources/SQLite" & sqlite=$!
swift_module SwiftyJSON "$DEPS/SwiftyJSON/Source/SwiftyJSON" & json=$!
swift_module Telegraph "$DEPS/Telegraph/Sources" & telegraph=$!
wait $sqlite; wait $json; wait $telegraph

# The server links libwebmessage but uses none of its symbols, and the real one
# is a Theos build product, so link against an empty library of the same name.
echo 'static int unused;' > "$OBJ/stub.c"
cc -dynamiclib -install_name /Library/MobileSubstrate/DynamicLibraries/libwebmessage.dylib \
  "$OBJ/stub.c" -o "$OBJ/libwebmessage.dylib"

# Newer SDKs have a WebSocket type of their own; make the name mean Telegraph's
echo 'import protocol Telegraph.WebSocket
public typealias WebSocket = Telegraph.WebSocket' > "$OBJ/WebSocketAlias.swift"

cc -I "$DEPS/MRYIPC" -c WebMessage/IPCSender.m -o "$OBJ/IPCSender.o"
swift -module-name WebMessage -import-objc-header WebMessage/WebMessage-Bridging-Header.h -Xcc -I"$DEPS/MRYIPC" \
  WebMessage/main.swift WebMessage/WebMessageServer.swift WebMessage/MCPServer.swift "$OBJ/WebSocketAlias.swift" "$OBJ"/*.o \
  -L WebMessage/Libraries -lmryipc -Xlinker -needed_library -Xlinker "$OBJ/libwebmessage.dylib" \
  -lsqlite3 -framework CFNetwork -framework Security \
  -o "$OUT/WebMessage"

codesign -f -s - -i WebMessage --entitlements WebMessage/webmessage.entitlements "$OUT/WebMessage"
echo "Built $OUT/WebMessage"
