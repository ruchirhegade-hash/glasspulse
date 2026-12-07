#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

APP_NAME="GlassPulse"
BUNDLE_ID="com.glasspulse.app"
VERSION="1.0.0"
BUILD_NUMBER="1"

DIST_DIR="${REPO_ROOT}/dist"
APP_BUNDLE="${DIST_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
PLIST_PATH="${CONTENTS_DIR}/Info.plist"
ICON_PATH="${RESOURCES_DIR}/AppIcon.icns"

TMP_ICON_DIR=""
cleanup() {
    if [[ -n "${TMP_ICON_DIR}" && -d "${TMP_ICON_DIR}" ]]; then
        rm -rf "${TMP_ICON_DIR}"
    fi
}
trap cleanup EXIT

echo "Building ${APP_NAME} (release)..."
cd "${REPO_ROOT}"
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
BINARY_PATH="${BIN_DIR}/${APP_NAME}"

if [[ ! -x "${BINARY_PATH}" ]]; then
    echo "Error: expected executable at ${BINARY_PATH}" >&2
    exit 1
fi

echo "Assembling ${APP_BUNDLE}..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp "${BINARY_PATH}" "${MACOS_DIR}/${APP_NAME}"
chmod +x "${MACOS_DIR}/${APP_NAME}"

echo "Generating monochrome AppIcon.icns..."
TMP_ICON_DIR="$(mktemp -d)"
ICONSET_DIR="${TMP_ICON_DIR}/AppIcon.iconset"
ICON_GEN_SWIFT="${TMP_ICON_DIR}/generate_icon.swift"
mkdir -p "${ICONSET_DIR}"

cat > "${ICON_GEN_SWIFT}" <<'SWIFT'
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let iconsetPath = CommandLine.arguments[1]
let iconsetURL = URL(fileURLWithPath: iconsetPath, isDirectory: true)

let entries: [(name: String, pixels: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

func renderIcon(pixels: Int) -> CGImage {
    let s = CGFloat(pixels)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Failed to create CGContext")
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // macOS HIG squircle inset (~9.8% margin, ~22.4% corner radius of icon body)
    let inset = s * 0.098
    let bodyRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = bodyRect.width * 0.224
    let squirclePath = CGPath(
        roundedRect: bodyRect,
        cornerWidth: cornerRadius,
        cornerHeight: cornerRadius,
        transform: nil
    )

    // Dark graphite monochrome squircle fill
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.clip()

    let baseColors = [
        CGColor(red: 0.065, green: 0.068, blue: 0.074, alpha: 1.0),
        CGColor(red: 0.145, green: 0.150, blue: 0.160, alpha: 1.0),
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: baseColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: bodyRect.midX, y: bodyRect.minY),
            end: CGPoint(x: bodyRect.midX, y: bodyRect.maxY),
            options: []
        )
    }

    // Subtle frosted top sheen (neutral monochrome, zero glow)
    let sheenColors = [
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.0),
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.085),
    ] as CFArray
    if let sheen = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: [0.48, 1.0]) {
        ctx.drawLinearGradient(
            sheen,
            start: CGPoint(x: bodyRect.midX, y: bodyRect.minY),
            end: CGPoint(x: bodyRect.midX, y: bodyRect.maxY),
            options: []
        )
    }
    ctx.restoreGState()

    // Crisp monochrome hairline squircle border
    let borderWidth = max(1.0, s * 0.014)
    let borderRect = bodyRect.insetBy(dx: borderWidth * 0.5, dy: borderWidth * 0.5)
    let borderPath = CGPath(
        roundedRect: borderRect,
        cornerWidth: max(1.0, cornerRadius - borderWidth * 0.5),
        cornerHeight: max(1.0, cornerRadius - borderWidth * 0.5),
        transform: nil
    )
    ctx.saveGState()
    ctx.addPath(borderPath)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.22))
    ctx.setLineWidth(borderWidth)
    ctx.strokePath()
    ctx.restoreGState()

    // Frosted circular ring track + crisp monochrome progress arc
    let center = CGPoint(x: s * 0.5, y: s * 0.5)
    let ringRadius = bodyRect.width * 0.315
    let ringLineWidth = max(1.4, bodyRect.width * 0.068)

    ctx.saveGState()
    ctx.setLineWidth(ringLineWidth)
    ctx.setLineCap(.round)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.18))
    ctx.addArc(center: center, radius: ringRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.strokePath()

    // 72% clockwise arc starting from 12 o'clock (in CG bottom-left coordinates, 12 o'clock is +pi/2)
    let startAngle = CGFloat.pi * 0.5
    let endAngle = startAngle - CGFloat.pi * 2.0 * 0.72
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.92))
    ctx.addArc(center: center, radius: ringRadius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
    ctx.strokePath()
    ctx.restoreGState()

    // Crisp white pulse waveform centered inside the ring
    let waveWidth = ringRadius * 1.18
    let waveHeight = ringRadius * 0.52
    let leftX = center.x - waveWidth * 0.5
    let midY = center.y

    let wavePoints: [(CGFloat, CGFloat)] = [
        (0.00, 0.00),
        (0.24, 0.00),
        (0.36, -0.22),
        (0.49, 0.85),
        (0.62, -0.70),
        (0.74, 0.24),
        (0.84, 0.00),
        (1.00, 0.00),
    ]

    let wavePath = CGMutablePath()
    for (idx, pt) in wavePoints.enumerated() {
        let p = CGPoint(x: leftX + pt.0 * waveWidth, y: midY + pt.1 * waveHeight)
        if idx == 0 {
            wavePath.move(to: p)
        } else {
            wavePath.addLine(to: p)
        }
    }

    ctx.saveGState()
    ctx.addPath(wavePath)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.96))
    ctx.setLineWidth(max(1.2, bodyRect.width * 0.048))
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.strokePath()
    ctx.restoreGState()

    guard let image = ctx.makeImage() else {
        fatalError("Failed to render CGImage")
    }
    return image
}

for entry in entries {
    let image = renderIcon(pixels: entry.pixels)
    let destURL = iconsetURL.appendingPathComponent(entry.name)
    guard let destination = CGImageDestinationCreateWithURL(
        destURL as CFURL,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else {
        fatalError("Failed to create PNG destination for \(entry.name)")
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        fatalError("Failed to finalize PNG for \(entry.name)")
    }
}
SWIFT

swift "${ICON_GEN_SWIFT}" "${ICONSET_DIR}"
iconutil -c icns "${ICONSET_DIR}" -o "${ICON_PATH}"

if [[ ! -s "${ICON_PATH}" ]]; then
    echo "Error: failed to generate ${ICON_PATH}" >&2
    exit 1
fi

cat > "${PLIST_PATH}" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

plutil -lint "${PLIST_PATH}"

echo "Applying ad-hoc code signature..."
codesign --force --sign - "${APP_BUNDLE}"
codesign --verify --deep --strict "${APP_BUNDLE}"

echo ""
echo "Built ${APP_BUNDLE}"
echo "Launch with:"
echo "  open dist/${APP_NAME}.app"
echo ""
echo "Optional — install to /Applications:"
echo "  cp -R dist/${APP_NAME}.app /Applications/"
