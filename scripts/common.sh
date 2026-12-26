# Shared by the build and test scripts. Uses swiftc directly, so only the
# Command Line Tools are needed (SwiftPM needs a full Xcode on some setups).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
SDK="$(xcrun --show-sdk-path)"
# swift_flags ARCH
swift_flags() {
  FLAGS=(-swift-version 5 -target "$1-apple-macosx13.0" -sdk "$SDK" -j "$(sysctl -n hw.ncpu)")
}
swift_flags "$(uname -m)"
CORE_SOURCES=()
while IFS= read -r f; do CORE_SOURCES+=("$f"); done < <(find Sources/ArcmarkCore -name '*.swift' | sort)
