#!/bin/zsh
# Rewrites the generated documentation and the app's Help page.
set -e
cd ${0:h}/..
swift build --product ridegauge >/dev/null
.build/debug/ridegauge reference docs
python3 scripts/help-page.py docs docs/Guide.html
