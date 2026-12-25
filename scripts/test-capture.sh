#!/bin/zsh
# Opt-in: needs an interactive Mac session, but only captures the test process's own window.
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p build
run_dir="$(mktemp -d "$PWD/build/live.XXXXXX")"
print "Test recordings: $run_dir"
# A distinct executable name isolates defaults, including the pending-session index.
runner="$run_dir/EasyRecChecks-${run_dir:t}"
sources=(Sources/EasyRec/**/*.swift)
swiftc -parse-as-library -j 2 -D EASYREC_CAPTURE_TEST \
    ${sources:#*/EasyRecApp.swift} Tests/LiveCaptureChecks.swift -o "$runner"
for scenario in record interrupt recover; do
    "$runner" "$scenario" -recordingOutputDirectory "$run_dir"
done
