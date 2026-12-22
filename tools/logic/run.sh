#!/bin/bash
# Compiles the app's rules (Mastery100/Model) with the checks in main.swift and runs them against real data.
# Works wherever swiftc does, no Xcode needed:   tools/logic/run.sh ../data/data
set -e
cd "$(dirname "$0")/../.."
export MIMALLOC_DISABLE_REDIRECT=1  # the Windows toolchain does not start without it on Insider builds
OUT=$(mktemp -d)
swiftc -swift-version 5 -O Mastery100/Model/*.swift tools/logic/*.swift -o "$OUT/logic.exe"
"$OUT/logic.exe" "$1"
