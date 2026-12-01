#!/bin/sh
# 배포 전 게이트 — 여기서 실패하면 DeployBar 가 아카이브를 만들지 않는다.
# 테스트 타겟이 없으므로 두 앱(iPhone · Mac)이 같은 커밋에서 빌드되는지 본다.
# 한쪽만 깨진 채 나가면 짝이 안 맞는 앱이 사용자에게 간다.
set -e
cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)"

echo "🔨 iPhone 앱 빌드 (TrackpadRemote)"
xcodebuild build -project TrackpadRemote.xcodeproj -scheme TrackpadRemote \
  -destination 'generic/platform=iOS Simulator' -quiet

echo "🔨 Mac 앱 빌드 (TrackpadServer)"
xcodebuild build -project TrackpadRemote.xcodeproj -scheme TrackpadServer \
  -destination 'generic/platform=macOS' -quiet

echo ""
echo "✅ 게이트 통과 — 배포 가능"
