#!/usr/bin/env bash
# Collecte locale des métriques VPS -> JSON (secours / supervision cron).
# Sortie : /var/lib/gestboutique/vps_metrics.json
set -euo pipefail

OUT_DIR="/var/lib/gestboutique"
OUT="$OUT_DIR/vps_metrics.json"
mkdir -p "$OUT_DIR"

# CPU (%)
read -r _ u n s i w irq sirq st _ < /proc/stat
IDLE=$((i + w))
TOTAL=$((u + n + s + i + w + irq + sirq + st))
sleep 1
read -r _ u2 n2 s2 i2 w2 irq2 sirq2 st2 _ < /proc/stat
IDLE2=$((i2 + w2))
TOTAL2=$((u2 + n2 + s2 + i2 + w2 + irq2 + sirq2 + st2))
DT=$((TOTAL2 - TOTAL))
DI=$((IDLE2 - IDLE))
if [ "$DT" -gt 0 ]; then CPU=$(awk "BEGIN{printf \"%.1f\", (1 - $DI/$DT)*100}"); else CPU=0; fi

# RAM (Mo)
MEM_TOTAL=$(awk '/MemTotal/{print int($2/1024)}' /proc/meminfo)
MEM_AVAIL=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)
MEM_USED=$((MEM_TOTAL - MEM_AVAIL))
MEM_PCT=$(awk "BEGIN{printf \"%.1f\", $MEM_USED/$MEM_TOTAL*100}")

# Swap (Mo)
SWAP_TOTAL=$(awk '/SwapTotal/{print int($2/1024)}' /proc/meminfo)
SWAP_FREE=$(awk '/SwapFree/{print int($2/1024)}' /proc/meminfo)

# Disque (Mo)
DISK=$(df -m / | awk 'NR==2{print $2" "$4" "$5}')
DISK_TOTAL=$(echo "$DISK" | cut -d' ' -f1)
DISK_FREE=$(echo "$DISK" | cut -d' ' -f2)
DISK_PCT=$(echo "$DISK" | cut -d' ' -f3 | tr -d '%')

# Charge
LOAD=$(cut -d' ' -f1-3 /proc/loadavg)
LOAD1=$(echo "$LOAD" | cut -d' ' -f1)
LOAD5=$(echo "$LOAD" | cut -d' ' -f2)
LOAD15=$(echo "$LOAD" | cut -d' ' -f3)

# Uptime (s)
UPTIME=$(cut -d' ' -f1 /proc/uptime)

cat > "$OUT" <<JSON
{
  "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "cpuPercent": $CPU,
  "cpuCount": $(nproc),
  "load1": $LOAD1, "load5": $LOAD5, "load15": $LOAD15,
  "memTotalMb": $MEM_TOTAL, "memUsedMb": $MEM_USED, "memUsedPercent": $MEM_PCT,
  "swapTotalMb": $SWAP_TOTAL, "swapFreeMb": $SWAP_FREE,
  "diskTotalMb": $DISK_TOTAL, "diskFreeMb": $DISK_FREE, "diskUsedPercent": $DISK_PCT,
  "uptimeSeconds": $UPTIME
}
JSON

echo "$(date '+%F %T') métriques écrites dans $OUT"
