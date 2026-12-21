#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
bridge=Sources/CGVirtualDisplayBridge
clang -fobjc-arc -I"$bridge/include" -c "$bridge/CGVirtualDisplayBridge.m" -o "$tmp/bridge.o"
echo "module CGVirtualDisplayBridge { header \"$PWD/$bridge/include/CGVirtualDisplayBridge.h\" export * }" > "$tmp/module.modulemap"
sources=()
for file in Sources/Upstager/*.swift; do
    [[ $file == */main.swift ]] || sources+=("$file")
done
swiftc -I "$tmp" "${sources[@]}" Tests/DisplayLifecycle/main.swift "$tmp/bridge.o" -o "$tmp/test-display"
"$tmp/test-display" -automationEnabled NO -setupDone YES -showPreview NO
"$tmp/test-display" -automationEnabled NO -setupDone YES -showPreview NO -window-test
