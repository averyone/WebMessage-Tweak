#!/bin/bash
# Builds Cloudflare's tunnel program for iOS 14, so the device can serve the MCP
# server over HTTPS without another computer. Needs Go and Xcode. Never installs
# or connects anything.
#
# Usage: ./build-cloudflared-ios14.sh   ->  LatestBuild/cloudflared/cloudflared
#        and com.sgtaziz.webmessage.tunnel.plist, which keeps it running
set -euo pipefail
cd "$(dirname "$0")"

VERSION=2026.12.2
COMMIT=73fc76dfd2d2af8e9714d0b31fbb81b95e4f40df
OUT=$PWD/LatestBuild/cloudflared
SRC=$OUT/src
TARGET=arm64-apple-ios14.0
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
CC=$(xcrun --sdk iphoneos -f clang)
mkdir -p "$OUT"

[ -d "$SRC" ] || git clone -q --depth 1 -c advice.detachedHead=false -b "$VERSION" https://github.com/cloudflare/cloudflared "$SRC"
[ "$(git -C "$SRC" rev-parse HEAD)" = "$COMMIT" ] || { echo "Unexpected cloudflared source in $SRC" >&2; exit 1; }

# Go's certificate checks call SecTrustCopyCertificateChain, which is iOS 15+.
# This gives the same result using calls that iOS 14 has. iOS also limits daemons
# to 6 MB, so this raises the limit before Go starts, as main.swift does.
cat > "$OUT/shim.c" <<'C'
#include <Security/Security.h>
#include <stdio.h>
#include <unistd.h>
int memorystatus_control(uint32_t command, int32_t pid, uint32_t flags, void *buffer, size_t size);
__attribute__((constructor)) static void raiseMemoryLimit(void) {
  if (memorystatus_control(5 /* SET_JETSAM_HIGH_WATER_MARK */, getpid(), 200, NULL, 0) != 0) perror("Could not raise the memory limit");
}
__attribute__((visibility("hidden"))) CFArrayRef SecTrustCopyCertificateChain(SecTrustRef trust) {
  CFIndex count = SecTrustGetCertificateCount(trust);
  CFMutableArrayRef chain = CFArrayCreateMutable(NULL, count, &kCFTypeArrayCallBacks);
  for (CFIndex i = 0; i < count; i++) {
    SecCertificateRef certificate = SecTrustGetCertificateAtIndex(trust, i);
    if (certificate) CFArrayAppendValue(chain, certificate);
  }
  return chain;
}
C
"$CC" -isysroot "$SDK" -target $TARGET -O2 -w -c "$OUT/shim.c" -o "$OUT/shim.o"

cat > "$OUT/entitlements.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>platform-application</key>
	<true/>
	<key>com.apple.private.security.no-container</key>
	<true/>
</dict>
</plist>
P

cat > "$OUT/com.sgtaziz.webmessage.tunnel.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>KeepAlive</key>
	<true/>
	<key>Label</key>
	<string>com.sgtaziz.webmessage.tunnel</string>
	<key>ProgramArguments</key>
	<array>
		<string>/usr/bin/cloudflared</string>
		<string>tunnel</string>
		<string>--no-autoupdate</string>
		<string>run</string>
		<string>--token-file</string>
		<string>/Library/Application Support/WebMessage/tunnel-token</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>UserName</key>
	<string>root</string>
</dict>
</plist>
P

# readonly: the release's vendor folder doesn't match its go.mod, so use go.sum's checksummed modules
cd "$SRC"
rm -f "$OUT/cloudflared" # Go doesn't notice changes to shim.o, so make it link again
env GOPATH="$OUT/go" GOFLAGS="-mod=readonly -modcacherw" GOTOOLCHAIN=auto \
  GOOS=ios GOARCH=arm64 CGO_ENABLED=1 CC="$CC" \
  CGO_CFLAGS="-isysroot $SDK -target $TARGET" CGO_LDFLAGS="-isysroot $SDK -target $TARGET" \
  go build -trimpath -o "$OUT/cloudflared" \
  -ldflags "-s -w -X main.Version=$VERSION -linkmode=external -extldflags '$OUT/shim.o -framework Security -framework CoreFoundation'" \
  ./cmd/cloudflared

codesign -f -s - -i cloudflared --entitlements "$OUT/entitlements.plist" "$OUT/cloudflared"
echo "Built $OUT/cloudflared"
