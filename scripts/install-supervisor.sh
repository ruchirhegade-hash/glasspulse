#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

APP_NAME="GlassPulse"
LABEL="com.glasspulse.app"
DIST_APP="${REPO_ROOT}/dist/${APP_NAME}.app"
INSTALL_APP="/Applications/${APP_NAME}.app"
EXECUTABLE_PATH="${INSTALL_APP}/Contents/MacOS/${APP_NAME}"

LAUNCH_AGENTS_DIR="${HOME}/Library/LaunchAgents"
PLIST_PATH="${LAUNCH_AGENTS_DIR}/${LABEL}.plist"
LOGS_DIR="${HOME}/Library/Logs/${APP_NAME}"

USER_ID="$(id -u)"
DOMAIN_TARGET="gui/${USER_ID}"
SERVICE_TARGET="${DOMAIN_TARGET}/${LABEL}"

usage() {
    cat <<EOF
Usage: $(basename "$0") [--uninstall]

Installs or removes the user-level macOS Supervisor LaunchAgent (${LABEL})
without requiring sudo.

Options:
  --uninstall   Unload the LaunchAgent and remove ${PLIST_PATH}
  -h, --help    Show this help message
EOF
}

uninstall_supervisor() {
    echo "Stopping Supervisor LaunchAgent (${SERVICE_TARGET})..."
    launchctl bootout "${SERVICE_TARGET}" 2>/dev/null || true

    if [[ -f "${PLIST_PATH}" ]]; then
        rm -f "${PLIST_PATH}"
        echo "Removed ${PLIST_PATH}"
    else
        echo "No LaunchAgent plist found at ${PLIST_PATH}"
    fi

    echo "GlassPulse Supervisor uninstalled cleanly."
}

install_supervisor() {
    cd "${REPO_ROOT}"

    echo "Building ${APP_NAME}.app..."
    ./scripts/build-app.sh

    if [[ ! -d "${DIST_APP}" ]]; then
        echo "Error: expected app bundle at ${DIST_APP}" >&2
        exit 1
    fi

    echo "Installing ${APP_NAME}.app to ${INSTALL_APP}..."
    rm -rf "${INSTALL_APP}"
    cp -R "${DIST_APP}" "${INSTALL_APP}"

    if [[ ! -x "${EXECUTABLE_PATH}" ]]; then
        echo "Error: expected executable at ${EXECUTABLE_PATH}" >&2
        exit 1
    fi

    mkdir -p "${LAUNCH_AGENTS_DIR}" "${LOGS_DIR}"

    echo "Writing Supervisor LaunchAgent plist to ${PLIST_PATH}..."
    cat > "${PLIST_PATH}" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>${LABEL}</string>
    <key>ProgramArguments</key>
    <array>
        <string>${EXECUTABLE_PATH}</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>ProcessType</key>
    <string>Interactive</string>
    <key>StandardOutPath</key>
    <string>${LOGS_DIR}/stdout.log</string>
    <key>StandardErrorPath</key>
    <string>${LOGS_DIR}/stderr.log</string>
</dict>
</plist>
EOF

    plutil -lint "${PLIST_PATH}"

    echo "Loading Supervisor LaunchAgent (${SERVICE_TARGET})..."
    launchctl bootout "${SERVICE_TARGET}" 2>/dev/null || true
    launchctl bootstrap "${DOMAIN_TARGET}" "${PLIST_PATH}"

    echo ""
    echo "GlassPulse Supervisor installed and active."
    echo "  App:     ${INSTALL_APP}"
    echo "  Agent:   ${PLIST_PATH}"
    echo "  Logs:    ${LOGS_DIR}"
    echo "  Service: ${SERVICE_TARGET}"
    echo ""
    echo "To uninstall:"
    echo "  ./scripts/install-supervisor.sh --uninstall"
}

case "${1:-}" in
    "")
        install_supervisor
        ;;
    --uninstall)
        uninstall_supervisor
        ;;
    -h|--help)
        usage
        ;;
    *)
        echo "Error: unknown option '$1'" >&2
        usage >&2
        exit 1
        ;;
esac
