#!/bin/sh
# Runs the tests of the Design and Launcher packages. swift test finds Swift Testing's macros only through the
# plugin path below while just the Command Line Tools are installed.
set -eu

plugins=/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
root=$(cd "$(dirname "$0")/.." && pwd)

for package in design launcher; do
  echo "Testing configs/$package"
  echo "+ swift test --package-path $root/$package -Xswiftc -plugin-path -Xswiftc $plugins"
  swift test --package-path "$root/$package" -Xswiftc -plugin-path -Xswiftc "$plugins"
done
