#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

# Keep builds easy to reproduce on a Mac with the Command Line Tools.
swift build -c release -j 3 "$@"
