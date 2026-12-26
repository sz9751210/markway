#!/bin/bash
# Runs every test in Tests/ArcmarkTests without needing Xcode.
source "$(dirname "$0")/common.sh"
OBJ=build/obj/tests
mkdir -p "$OBJ/src"
python3 Tests/Support/generate_runner.py "$OBJ/src"
swiftc "${SWIFT_FLAGS[@]}" -parse-as-library -module-name XCTest -emit-library -static -emit-module \
  -emit-module-path "$OBJ/XCTest.swiftmodule" -o "$OBJ/libXCTest.a" Tests/Support/XCTestShim.swift &
SHIM=$!
swiftc "${SWIFT_FLAGS[@]}" -Onone -enable-testing -parse-as-library -module-name ArcmarkCore -emit-library -static -emit-module \
  -emit-module-path "$OBJ/ArcmarkCore.swiftmodule" -o "$OBJ/libArcmarkCore.a" "${CORE_SOURCES[@]}"
wait $SHIM
swiftc "${SWIFT_FLAGS[@]}" -Onone -parse-as-library -module-name ArcmarkTests -I "$OBJ" -L "$OBJ" -lArcmarkCore -lXCTest -lsqlite3 \
  -o "$OBJ/run-tests" "$OBJ"/src/*.swift
mkdir -p "$OBJ/Arcmark_ArcmarkCore.bundle"
cp -R Sources/ArcmarkCore/NoteEditor "$OBJ/Arcmark_ArcmarkCore.bundle/"
"$OBJ/run-tests"
