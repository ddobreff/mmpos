#!/usr/bin/env bash
# Generic mmpOS stats collector - the SAME file for every miner. Edit mmp-miner.conf only.
# Agent calls: mmp-stats.sh <device_count> <agent_log_file>
#   $1 DEVICE_COUNT: number of devices the agent wants stats for (all devices if no platform set on the dashboard)
#   $2 AGENT_LOG:    the miner's screenlog, used by STATS_MODE=log
DEVICE_COUNT=$1
AGENT_LOG=$2
cd "$(dirname "$0")" || exit 1
. ./mmp-external.conf
[[ -r .api-port ]] && API_PORT="$(<.api-port)"
. ./mmp-miner.conf

PROC="${MINER_PROC:-$(basename "${MINER_EXEC:-$EXTERNAL_NAME}")}"
DEV_ACC="[]" DEV_REJ="[]" DEV_INV="[]"   # optional per-device share arrays
HASH_JSON="[]" BUS_JSON="[]" ACC=0 INV=0 REJ=0 UNITS="${STATS_UNITS:-hs}"

get_bus_ids() {   # $1: 10de (NVIDIA) | 1002 (AMD) | none (Intel)
    local vendor bus_ids bus_id hex busids=()
    case "$(tr -d '[:space:]' <<< "$1")" in
        10de) vendor="nvidia" ;; 1002) vendor="amd_sysfs" ;; *) vendor="intel_sysfs" ;;
    esac
    bus_ids=$(jq -r ".device.GPU.${vendor}_details.busid[]" /run/gpu-info.json 2>/dev/null)
    [[ -z "$bus_ids" ]] && return 1
    while read -r bus_id; do hex=${bus_id:5:2}; busids+=($((16#$hex))); done <<< "$bus_ids"
    echo "${busids[*]}"
}
gpu_bus_json() {
    local ids
    ids=$(get_bus_ids "${MINER_VENDOR:-10de}") || ids=$(get_bus_ids 1002) || ids=""
    tr -s ' ' '\n' <<< "$ids" | grep -v '^$' | jq -cs '.'
}
emit() {
    local n key ids
    n=$(jq 'length' <<< "$HASH_JSON" 2>/dev/null)
    [[ "$n" -gt 0 ]] 2>/dev/null || { echo "No hashrate data yet"; exit 0; }
    # $1 = devices the agent asks for (all of them if no platform is set on the dashboard): never report more
    if [[ "$DEVICE_COUNT" =~ ^[0-9]+$ && "$DEVICE_COUNT" -gt 0 && "$n" -gt "$DEVICE_COUNT" ]]; then
        HASH_JSON=$(jq -c ".[0:$DEVICE_COUNT]" <<< "$HASH_JSON"); n=$DEVICE_COUNT
        [[ "$BUS_JSON" != "[]" ]] && BUS_JSON=$(jq -c ".[0:$DEVICE_COUNT]" <<< "$BUS_JSON")
        for v in DEV_ACC DEV_REJ DEV_INV; do printf -v "$v" '%s' "$(jq -c ".[0:$DEVICE_COUNT]" <<< "${!v}")"; done
    fi
    [[ "$BUS_JSON" == "[]" ]] && BUS_JSON=$(gpu_bus_json)
    if [[ "$(jq 'length' <<< "$BUS_JSON")" -eq "$n" ]]; then key=busid; ids="$BUS_JSON"
    else key=index; ids=$(jq -cn --argjson n "$n" '[range(0;$n)]'); fi   # counts must match
    # per-device shares are always sent when the miner provides them (accepted is the required one)
    jq -nc --arg key "$key" --argjson ids "$ids" --argjson hash "$HASH_JSON" --arg units "$UNITS" \
        --arg a "$ACC" --arg i "$INV" --arg r "$REJ" \
        --argjson da "$DEV_ACC" --argjson dr "$DEV_REJ" --argjson di "$DEV_INV" \
        --arg name "$EXTERNAL_NAME" --arg ver "$EXTERNAL_VERSION" '
        def fill($x): if ($x|length) == ($hash|length) then $x else [range(0; ($hash|length)) | 0] end;
        {($key):$ids, hash:$hash, units:$units, air:[$a,$i,$r]}
        + (if ($da|length) == ($hash|length)
           then {shares:{accepted:$da, rejected:fill($dr), invalid:fill($di)}} else {} end)
        + {miner_name:$name, miner_version:$ver}'
}
need_running() { pidof "$PROC" >/dev/null 2>&1 || { echo "Miner not running"; exit 0; }; }

case "${STATS_MODE:-log}" in
# ---- miner exposes /mmpos in agent format: pass through ----
mmpos)
    out=$(curl -s --max-time 5 "http://127.0.0.1:${API_PORT}/mmpos")
    [[ -n "$out" ]] && echo "$out" || echo "Miner API connection failed" ;;

# ---- miner has a JSON API: jq filters pick the values ----
api)
    json=$(curl -s --max-time 5 --insecure -H 'Accept: application/json' "$STATS_API_URL")
    [[ -z "$json" ]] && { echo "Miner API connection failed"; exit 0; }
    HASH_JSON=$(jq -c "$STATS_JQ_HASH" <<< "$json")
    [[ -n "$STATS_JQ_BUS" ]] && BUS_JSON=$(jq -c "$STATS_JQ_BUS" <<< "$json")
    [[ -n "$STATS_JQ_DEV_ACC" ]] && DEV_ACC=$(jq -c "$STATS_JQ_DEV_ACC" <<< "$json")
    [[ -n "$STATS_JQ_DEV_REJ" ]] && DEV_REJ=$(jq -c "$STATS_JQ_DEV_REJ" <<< "$json")
    [[ -n "$STATS_JQ_DEV_INV" ]] && DEV_INV=$(jq -c "$STATS_JQ_DEV_INV" <<< "$json")
    if [[ -n "$STATS_JQ_UNITS" ]]; then     # e.g. "mh/s", "GH/s", "Sol/s" -> mhs, ghs, hs
        u=$(jq -r "$STATS_JQ_UNITS" <<< "$json" | tr 'A-Z' 'a-z'); u=${u%/s}
        [[ "$u" == "sol" ]] && u=h
        [[ -n "$u" ]] && { [[ "$u" == *s ]] || u+=s; UNITS="$u"; }
    fi
    [[ -n "$STATS_JQ_ACC" ]] && ACC=$(jq -r "$STATS_JQ_ACC // 0" <<< "$json")
    [[ -n "$STATS_JQ_INV" ]] && INV=$(jq -r "$STATS_JQ_INV // 0" <<< "$json")
    [[ -n "$STATS_JQ_REJ" ]] && REJ=$(jq -r "$STATS_JQ_REJ // 0" <<< "$json")
    emit ;;

# ---- parse the miner's log file with regexes ----
log)
    need_running
    LOG="$AGENT_LOG"          # screenlog supplied by the agent, nothing is written to disk
    [[ -s "$LOG" ]] || { echo "Miner log not available"; exit 0; }
    # STATS_HASH_RE: ERE with exactly 3 groups -> (device)(value)(unit)
    HL=$(tail -n "${STATS_TAIL:-3000}" "$LOG" | sed -nE "s~.*${STATS_HASH_RE}.*~\1 \2 \3~p" | awk -v min="${STATS_DEV_MIN:-0}" '
        $1+0 >= min { v=$2+0; u=toupper(substr($3,1,1))
          if (u=="T") v*=1e12; else if (u=="G") v*=1e9; else if (u=="M") v*=1e6; else if (u=="K") v*=1e3
          h[$1+0]=v; if (!($1+0 in s)) { s[$1+0]=1; n++ } }
        END { for (d in h) print d, h[d] }' | sort -n)
    HASH_JSON=$(awk '{print $2}' <<< "$HL" | jq -cs '.'); DEV_IDS=$(awk '{print $1}' <<< "$HL")
    UNITS="hs"
    # Shares, option A: the miner prints running totals -> *_TOTAL_RE has 1 group capturing the number;
    # the last match in the log wins. Option B: count matching lines (only what the screenlog still holds).
    for k in ACC INV REJ; do
        tot="STATS_${k}_TOTAL_RE"; cnt="STATS_${k}_RE"; val=0
        if [[ -n "${!tot}" ]]; then
            val=$(sed -nE "s~.*${!tot}.*~\1~p" "$LOG" | tail -n1)
        elif [[ -n "${!cnt}" ]]; then
            val=$(grep -cE "${!cnt}" "$LOG")
        fi
        printf -v "$k" '%s' "${val:-0}"
    done
    # Per-device shares: *_DEV_RE has 1 group capturing the device index; lines are counted per device
    per_dev() { local re="$1" id out=(); [[ -z "$re" ]] && { echo "[]"; return; }
        local idx; idx=$(sed -nE "s~.*${re}.*~\1~p" "$LOG")
        for id in $DEV_IDS; do out+=("$(awk -v d="$id" '$1==d{c++} END{print c+0}' <<< "$idx")"); done
        printf '%s\n' "${out[@]}" | jq -cs '.'; }
    DEV_ACC=$(per_dev "$STATS_DEV_ACC_RE"); DEV_REJ=$(per_dev "$STATS_DEV_REJ_RE"); DEV_INV=$(per_dev "$STATS_DEV_INV_RE")
    emit ;;

# ---- wrapped HiveOS package: run its h-stats.sh and translate $stats ----
hive)
    need_running
    # Hive scripts read their own log file; optionally feed them the agent's screenlog (tmpfs only)
    if [[ "$STATS_LOG_FROM_AGENT" == "1" && -s "$AGENT_LOG" ]]; then
        hlog=$(bash -c '. ./h-manifest.conf >/dev/null 2>&1; echo "$CUSTOM_LOG_BASENAME.log"')
        mkdir -p "$(dirname "$hlog")" && cp -f "$AGENT_LOG" "$hlog"
    fi
    hs=$( ( cd "$(dirname "$0")"; . ./h-stats.sh >/dev/null 2>&1; echo "$stats" ) )
    jq -e . >/dev/null 2>&1 <<< "$hs" || { echo "h-stats.sh returned no data"; exit 0; }
    HASH_JSON=$(jq -c '[.hs[]? | tonumber]' <<< "$hs")
    UNITS=$(jq -r '.hs_units // "khs"' <<< "$hs")
    BUS_JSON=$(jq -c '.bus_numbers // []' <<< "$hs")
    read -r ACC REJ < <(jq -r '[(.ar[0] // 0), (.ar[1] // 0)] | @tsv' <<< "$hs")
    emit ;;
*) echo "Unknown STATS_MODE '$STATS_MODE'" ;;
esac
