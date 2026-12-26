# Shared by build-app.sh and test.sh. Uses swiftc directly, so only the
# Command Line Tools are needed (SwiftPM needs a full Xcode on some setups).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
SWIFT_FLAGS=(-swift-version 5 -target "$(uname -m)-apple-macosx13.0" -sdk "$(xcrun --show-sdk-path)" -j "$(sysctl -n hw.ncpu)")
CORE_SOURCES=()
while IFS= read -r f; do CORE_SOURCES+=("$f"); done < <(find Sources/ArcmarkCore -name '*.swift' | sort)
