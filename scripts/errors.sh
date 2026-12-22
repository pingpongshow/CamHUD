#!/bin/zsh
# Build and show only problems.
cd ${0:h}/.. && swift build $@ 2>&1 | sed 's/\x1b\[[0-9;]*m//g' | grep -E '\.swift:[0-9]+:[0-9]+:? |^error: (Build|link)|Build complete' | grep -v deprecated | sed "s|$PWD/||; s/: FixIt.*//" | sort -u | cut -c1-300 | head -40
