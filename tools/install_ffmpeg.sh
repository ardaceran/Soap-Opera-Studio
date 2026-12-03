#!/usr/bin/env bash
# FFmpeg (with libass for captions) and the caption font on a GitHub runner.
# Ubuntu's package mirror sometimes hangs for many minutes, so apt gets 2.5
# minutes; after that a static FFmpeg build is downloaded from GitHub instead.
set -u
sudo rm -f /var/lib/man-db/auto-update
if timeout 150 bash -c 'sudo apt-get update -qq && sudo apt-get install -y -qq --no-install-recommends ffmpeg fonts-dejavu-core'; then
  echo "FFmpeg from apt"
else
  echo "apt was too slow; using the static FFmpeg build from GitHub"
  url=https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-linux64-gpl.tar.xz
  for i in 1 2 3; do
    curl -fsSL --retry 3 -o /tmp/ffmpeg.tar.xz "$url" && break
    sleep 5
  done
  mkdir -p /tmp/ffmpeg && tar -xJf /tmp/ffmpeg.tar.xz -C /tmp/ffmpeg --strip-components=1
  sudo install -m 755 /tmp/ffmpeg/bin/ffmpeg /tmp/ffmpeg/bin/ffprobe /usr/local/bin/
fi
ffmpeg -hide_banner -filters 2>/dev/null | grep -q " ass " || { echo "::error::FFmpeg has no caption (ass) filter"; exit 1; }
fc-list | grep -qi dejavu || echo "::warning::DejaVu font missing; captions use the default font"
ffmpeg -version | head -1
