#!/usr/bin/env bash
# Installs a Swift 6 toolchain for Ubuntu 24.04 into /opt/swift if `swift` is missing.
# 1. Tries the official tarball from download.swift.org.
# 2. If that host is blocked, falls back to the official swift Docker image and
#    writes /opt/swift/bin/swift as a small wrapper that runs swift inside it with
#    the current directory mounted at the same path.
set -uo pipefail
VERSION="${SWIFT_VERSION_LINUX:-6.2.4}"
IMAGE="${SWIFT_IMAGE:-swift:6.2-noble}"
PREFIX=/opt/swift

if command -v swift >/dev/null 2>&1; then
  echo "swift is already installed: $(command -v swift)"; swift --version 2>/dev/null | head -1; exit 0
fi

URL="https://download.swift.org/swift-${VERSION}-release/ubuntu2404/swift-${VERSION}-RELEASE/swift-${VERSION}-RELEASE-ubuntu24.04.tar.gz"
TMP="$(mktemp -d)"
if curl -fsSL --max-time 600 -o "$TMP/swift.tgz" "$URL"; then
  mkdir -p "$PREFIX"
  tar xzf "$TMP/swift.tgz" -C "$PREFIX" --strip-components=2   # swift-X-RELEASE-ubuntu24.04/usr/... -> /opt/swift/...
  apt-get install -y -q binutils git gnupg2 libc6-dev libcurl4-openssl-dev libedit2 libgcc-13-dev \
    libncurses-dev libpython3-dev libsqlite3-0 libstdc++-13-dev libxml2-dev libz3-dev pkg-config tzdata unzip zlib1g-dev >/dev/null 2>&1 || true
  echo "Installed Swift ${VERSION} to ${PREFIX}. Add ${PREFIX}/bin to PATH."
  exit 0
fi
echo "download.swift.org isn't reachable; trying the Docker image ${IMAGE}."

if ! command -v docker >/dev/null 2>&1; then
  echo "Docker isn't available either. Rely on CI for the core tests."; exit 1
fi
if ! docker info >/dev/null 2>&1; then
  (dockerd >/tmp/dockerd.log 2>&1 &)
  for _ in $(seq 1 30); do docker info >/dev/null 2>&1 && break; sleep 1; done
fi
docker image inspect "$IMAGE" >/dev/null 2>&1 || docker pull "$IMAGE" || { echo "Couldn't pull ${IMAGE}."; exit 1; }
mkdir -p "$PREFIX/bin"
cat > "$PREFIX/bin/swift" <<WRAP
#!/usr/bin/env bash
# Runs swift from the ${IMAGE} Docker image with the current directory mounted.
docker info >/dev/null 2>&1 || { (dockerd >/tmp/dockerd.log 2>&1 &); sleep 5; }
exec docker run --rm -v "\$PWD":"\$PWD" -w "\$PWD" ${IMAGE} swift "\$@"
WRAP
chmod +x "$PREFIX/bin/swift"
echo "Installed a Docker-backed swift wrapper at ${PREFIX}/bin/swift. Add ${PREFIX}/bin to PATH."
