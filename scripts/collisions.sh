#!/bin/zsh
# Checks that no gauge's text touches other text or leaves its gauge, and lists any that do.
cd ${0:h}/..
swift test --skip-build --filter testTextNeverCollides 2>&1 | grep -E " \((metric|imperial|nautical) at|Executed 1|error:" | cut -c1-200 | sort -u
