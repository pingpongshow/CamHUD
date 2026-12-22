#!/bin/zsh
# Takes pictures of the app's own window: scripts/pictures.sh <folder> [--open <project>]
cd ${0:h}/.. && .build/debug/RideGaugeApp --pictures "$@" & p=$!
for i in {1..90}; do kill -0 $p 2>/dev/null || exit 0; sleep 1; done; kill $p; echo "Took too long"; exit 1
