#!/usr/bin/env bash
# Cek kesehatan Personal AI Ringan: status layanan, konsol New API,
# pemakaian RAM proses, sisa disk.
set -uo pipefail

DATA_DIR="${DATA_DIR:-/var/lib/personal-ai}"
GAGAL=0

ok()   { printf '  [ok]    %s\n' "$*"; }
buruk() { printf '  [GAGAL] %s\n' "$*"; GAGAL=1; }

echo "Layanan systemd:"
for svc in new-api zeroclaw; do
  if systemctl is-active --quiet "$svc" 2>/dev/null; then
    ok "$svc aktif"
  else
    buruk "$svc tidak aktif (systemctl status $svc)"
  fi
done

echo "Konsol New API (localhost:3000):"
if curl -fsS -o /dev/null --max-time 5 http://127.0.0.1:3000/; then
  ok "menjawab"
else
  buruk "tidak menjawab"
fi

echo "RAM proses (RSS):"
for proc in new-api zeroclaw; do
  pid="$(pgrep -x "$proc" | head -n1 || true)"
  if [ -n "${pid:-}" ]; then
    rss_kb="$(awk '/VmRSS/ {print $2}' "/proc/$pid/status")"
    ok "$proc pid=$pid rss=$((rss_kb / 1024)) MB"
  else
    buruk "$proc tidak berjalan"
  fi
done

echo "Disk:"
df -h "$DATA_DIR" | awk 'NR==2 {printf "  %s terpakai dari %s (%s), sisa %s\n", $3, $2, $5, $4}'
du -sh "$DATA_DIR" 2>/dev/null | awk '{printf "  data personal-ai: %s\n", $1}'

if [ "$GAGAL" -eq 0 ]; then
  echo "Semua sehat."
else
  echo "Ada yang bermasalah, lihat tanda [GAGAL] di atas."
  exit 1
fi
