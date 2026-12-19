#!/usr/bin/env bash
###################################################
# Miners Mining Platform System Debugging tool!   #
# Copyright MMP OS LLC 2020                       #
###################################################
# Collects hardware / driver / mmpOS information and recent logs into one report and uploads it to a free
# paste service, printing the link to send to support.
#
#   debugme.sh                  collect and upload (dpaste -> paste.rs -> paste.c-net.org)
#   debugme.sh --no-upload      only write the report (/tmp/mmp-debug.txt)
#   debugme.sh --service NAME   force dpaste | paste.rs | cnet
#   debugme.sh --no-redact      don't mask passwords / tokens in the report
#
# Devices come from devicetool (JSON), falling back to /run/gpu-info.json.
# The report contains rig id, IP address and recent logs: only share the link with people you trust.

[ -r /etc/os-release ] && . /etc/os-release
[ -r /opt/mmp/etc/conf.d/lsb-release ] && . /opt/mmp/etc/conf.d/lsb-release

OUTPUT_FILE="/tmp/mmp-debug.txt"
DEVICETOOL="/opt/mmp/bin/devicetool"
GPU_INFO_JSON="/run/gpu-info.json"
SYSINFO_JSON="/run/sysinfo.json"
USER_AGENT="mmpos-debug/2.0"
LOG_AGENT="/var/log/mmp/agent.log"
LOG_MINER="/var/log/mmp/miner.log"
LOG_WATCHDOG="/var/log/mmp/watchdog.log"
LOG_BOOT="/var/log/mmp/boot.log"
LOG_REMOTE="/var/log/mmp/remote.log"
LOG_SYSLOG="/var/log/syslog"

UPLOAD=1 REDACT=1 SERVICE=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        -n|--no-upload) UPLOAD=0 ;;
        --no-redact)    REDACT=0 ;;
        -s|--service)   SERVICE="$2"; shift ;;
        -h|--help)      sed -n '5,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Unknown option: $1 (see --help)" >&2; exit 1 ;;
    esac
    shift
done

# ---------------------------------------------------------------- helpers
if [[ $EUID -eq 0 ]]; then SUDO=""; else SUDO="sudo -n"; fi   # never prompt for a password
have() { command -v "$1" >/dev/null 2>&1; }
out() { printf '%s\n' "$*" >> "$REPORT"; }
section() {
    printf '\n===========================================================\n%s\n===========================================================\n' "$1" >> "$REPORT"
}
kv() { printf '%-26s %s\n' "$1:" "${2:-n/a}" >> "$REPORT"; }
run() { "$@" >> "$REPORT" 2>&1 || out "(command failed: $*)"; }
tail_log() {   # tail_log <title> <file> <lines>
    section "$1"
    if [[ -r "$2" ]] || $SUDO test -r "$2" 2>/dev/null; then $SUDO tail -n "$3" "$2" >> "$REPORT" 2>&1
    else out "(not found: $2)"; fi
}
sysfs() {      # sysfs <glob> <divisor>  -> value or n/a
    local f v
    for f in $1; do
        [[ -r "$f" ]] || continue
        v=$(<"$f") && [[ "$v" =~ ^-?[0-9]+$ ]] && { echo $(( v / $2 )); return; }
    done
    echo "n/a"
}

umask 077
REPORT="$(mktemp /tmp/mmp-debug.XXXXXX)" || exit 1
trap 'rm -f "$REPORT"' EXIT

# ---------------------------------------------------------------- data sources
DEV_JSON=""
[[ -x "$DEVICETOOL" ]] && DEV_JSON=$(timeout 20 "$DEVICETOOL" 2>/dev/null)
jq -e . >/dev/null 2>&1 <<< "$DEV_JSON" || DEV_JSON=$(cat "$GPU_INFO_JSON" 2>/dev/null)
jq -e . >/dev/null 2>&1 <<< "$DEV_JSON" || DEV_JSON=""

if [[ ! -e "$SYSINFO_JSON" && -x /opt/mmp/sbin/mmp ]]; then $SUDO /opt/mmp/sbin/mmp sysinfo >/dev/null 2>&1; fi
SYSINFO=$(cat "$SYSINFO_JSON" 2>/dev/null); jq -e . >/dev/null 2>&1 <<< "$SYSINFO" || SYSINFO="{}"
sysinfo() { jq -r "$1 // \"n/a\"" <<< "$SYSINFO" 2>/dev/null; }

# default route interface / address (first active interface as fallback)
read -r IFACE IPADDR < <(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++){if($i=="dev")d=$(i+1); if($i=="src")s=$(i+1)}} END{print d, s}')
[[ -z "$IFACE" ]] && IFACE=$(ip -o link show up 2>/dev/null | awk -F': ' '$2!="lo"{print $2; exit}')
[[ -z "$IPADDR" && -n "$IFACE" ]] && IPADDR=$(ip -4 -o addr show "$IFACE" 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n1)
MAC=$(tr -d ':' < "/sys/class/net/$IFACE/address" 2>/dev/null)
RIG_ID=$(jq -r '.id // "n/a"' /mmp-config/config.json 2>/dev/null)
pkg_version() { dpkg-query -W -f='${Version}' "$1" 2>/dev/null || echo "n/a"; }

# ---------------------------------------------------------------- sections
report_header() {
    section "MMP OS debug report"
    kv "Report time" "$(date '+%F %T %Z')"
    kv "Rig ID" "$RIG_ID"
    kv "NIC UUID (MAC)" "$MAC"
}

report_system() {
    section "System"
    kv "BIOS vendor"        "$($SUDO dmidecode -s bios-vendor 2>/dev/null)"
    kv "BIOS version"       "$($SUDO dmidecode -s bios-version 2>/dev/null)"
    kv "Motherboard"        "$($SUDO dmidecode -s baseboard-manufacturer 2>/dev/null) $($SUDO dmidecode -s baseboard-product-name 2>/dev/null)"
    kv "CPU"                "$(awk -F': ' '/model name/{print $2; exit}' /proc/cpuinfo)"
    kv "CPU threads"        "$(grep -c '^processor' /proc/cpuinfo)"
    kv "Load average"       "$(cut -d' ' -f1-3 /proc/loadavg)"
    kv "Uptime"             "$(uptime -p 2>/dev/null)"
    out ""; out "Memory:"; run free -h
    out ""; out "Disks:";  run df -hT -x tmpfs -x devtmpfs -x squashfs -x overlay
    out ""; out "vmstat:"; run vmstat
}

report_versions() {
    section "Kernel, OS and mmpOS versions"
    kv "MMP OS release"     "${DISTRIB_RELEASE:-n/a} (${VERSION_ID:-n/a}, $(uname -m))"
    kv "MMP codename"       "$DISTRIB_CODENAME"
    kv "Kernel"             "$(uname -r)"
    kv "NVIDIA driver"      "$(sysinfo '.running_versions.nvidia_driver')"
    kv "AMD driver"         "$(sysinfo '.running_versions.amd_driver')"
    kv "AMD OpenCL"         "$(sysinfo '.running_versions.amd_opencl')"
    kv "Addin drivers"      "$(sysinfo '.running_versions.addin_drivers')"
    kv "mmp-agent"          "$(pkg_version mmp-agent)"
    kv "mmp-base"           "$(pkg_version mmp-base)"
    kv "devicetool version" "$(jq -r '.version // "n/a"' <<< "${DEV_JSON:-{\}}" 2>/dev/null)"
}

# One line per device from devicetool JSON: vendor <TAB> pci bus <TAB> name <TAB> bios <TAB> memory
gpu_rows() {
    [[ -n "$DEV_JSON" ]] || return
    jq -r '(.device.GPU // {}) | to_entries[] | select(.key | endswith("_details")) | .key as $k | .value as $v
           | range(0; ($v.busid | length)) as $i
           | [($k | sub("_details$"; "")), $v.busid[$i], ($v.name[$i] // "" | gsub("^ +| +$"; "")),
              ($v.bios[$i] // ""), ($v.memory[$i] // "")] | @tsv' <<< "$DEV_JSON"
}

report_devices() {
    section "Devices (devicetool)"
    if [[ -z "$DEV_JSON" ]]; then out "(devicetool and $GPU_INFO_JSON both unavailable)"; return; fi
    kv "Devices found" "$(jq -r '.devices // "n/a"' <<< "$DEV_JSON")"
    out ""; out "CPU:"
    jq -r '(.device.CPU // {}) | to_entries[] | select(.key | endswith("_details")) | .value as $v
           | range(0; ($v.name | length)) as $i | "  \($v.name[$i] | gsub("^ +| +$"; ""))  [\($v.busid[$i])]"' <<< "$DEV_JSON" >> "$REPORT"
    out ""; out "GPUs:   VENDOR / PCI BUS / NAME / VBIOS / MEMORY"
    gpu_rows | awk -F'\t' '{printf "  %-10s %-14s %s | %s | %s\n", $1, $2, $3, $4, $5}' >> "$REPORT"
}

report_gpu_live() {
    section "GPU live status"
    local vendor bus name bios mem
    if have nvidia-smi && gpu_rows | grep -q '^nvidia'; then
        out "NVIDIA (nvidia-smi):"
        {
            echo "pci_bus,name,core_MHz,mem_MHz,power_W,pstate,fan_%,temp_C,mem_used/total_MiB"
            nvidia-smi --query-gpu=pci.bus_id,name,clocks.gr,clocks.mem,power.draw,pstate,fan.speed,temperature.gpu,memory.used,memory.total \
                --format=csv,noheader,nounits 2>&1 | awk -F', ' '{printf "%s,%s,%s,%s,%s,%s,%s,%s,%s/%s\n",$1,$2,$3,$4,$5,$6,$7,$8,$9,$10}'
        } | column -t -s, >> "$REPORT"
        out ""
    fi
    while IFS=$'\t' read -r vendor bus name bios mem; do
        [[ "$vendor" == amd* ]] || continue
        local dev="/sys/bus/pci/devices/${bus}.0" h
        h="$dev/hwmon/hwmon*"
        out "AMD $bus  $name"
        kv "  core clock (MHz)"   "$(sysfs "$h/freq1_input" 1000000)"
        kv "  memory clock (MHz)" "$(sysfs "$h/freq2_input" 1000000)"
        local pw; pw=$(sysfs "$h/power1_input" 1000000); [[ "$pw" == n/a ]] && pw=$(sysfs "$h/power1_average" 1000000)
        kv "  power (W)"          "$pw"
        kv "  temp edge (C)"      "$(sysfs "$h/temp1_input" 1000)"
        kv "  temp junction (C)"  "$(sysfs "$h/temp2_input" 1000)"
        kv "  temp memory (C)"    "$(sysfs "$h/temp3_input" 1000)"
        kv "  GPU busy (%)"       "$(sysfs "$dev/gpu_busy_percent" 1)"
        out ""
    done < <(gpu_rows)
    gpu_rows | awk -F'\t' '$1 ~ /^intel/ {print "Intel " $2 "  " $3}' >> "$REPORT"
}

report_hardware() {
    section "PCI devices"; run lspci
    section "USB devices"; run lsusb
    section "GPU hardware (lshw)"; $SUDO lshw -C display >> "$REPORT" 2>&1 || out "(lshw unavailable)"
}

report_network() {
    section "Network"
    kv "Active interface" "$IFACE"
    kv "IP address"       "$IPADDR"
    kv "Default route"    "$(ip route show default 2>/dev/null | head -n1)"
    kv "DNS resolves"     "$(getent hosts app.mmpos.eu >/dev/null 2>&1 && echo yes || echo NO)"
}

report_logs() {
    tail_log "Agent log (last 100)"      "$LOG_AGENT"    100
    tail_log "Miner log (last 100)"      "$LOG_MINER"    100
    tail_log "Watchdog log (last 20)"    "$LOG_WATCHDOG" 20
    tail_log "Boot log (last 50)"        "$LOG_BOOT"     50
    tail_log "Remote log (last 50)"      "$LOG_REMOTE"   50
    tail_log "Syslog (last 50)"          "$LOG_SYSLOG"   50
    section "Kernel errors and warnings (dmesg, last 100)"
    $SUDO dmesg --level=err,warn 2>&1 | tail -n 100 >> "$REPORT"
    section "End MMP Debugger"
}

# ---------------------------------------------------------------- build report
report_header; report_system; report_versions; report_devices; report_gpu_live
report_hardware; report_network; report_logs

if [[ $REDACT -eq 1 ]]; then   # mask passwords, API keys and tokens
    sed -i -E \
        -e 's/((--?pass(word)?|"?password"?|"?pass"?)[ =:"]+)[^ ",}]+/\1***/Ig' \
        -e 's/((x-api-key|api[_-]?key|api[_-]?token|token|secret)["]?[ =:]+"?)[A-Za-z0-9._-]{8,}/\1***/Ig' \
        "$REPORT"
fi
cp "$REPORT" "$OUTPUT_FILE"

# ---------------------------------------------------------------- upload
upload_dpaste() { curl -fsS -m 30 -A "$USER_AGENT" -F "content=<$OUTPUT_FILE" -F "syntax=text" -F "expiry_days=7" https://dpaste.com/api/v2/; }
upload_paste_rs() { curl -fsS -m 30 -A "$USER_AGENT" --data-binary "@$OUTPUT_FILE" https://paste.rs; }
upload_cnet() { curl -fsS -m 30 -A "$USER_AGENT" --data-binary "@$OUTPUT_FILE" https://paste.c-net.org/; }

if [[ $UPLOAD -eq 0 ]]; then echo "Report saved to $OUTPUT_FILE"; exit 0; fi
have curl || { echo "curl is missing, report saved to $OUTPUT_FILE"; exit 1; }

case "$SERVICE" in
    "")        services=(dpaste paste_rs cnet) ;;
    dpaste)    services=(dpaste) ;;
    paste.rs)  services=(paste_rs) ;;
    cnet)      services=(cnet) ;;
    *) echo "Unknown service '$SERVICE' (dpaste | paste.rs | cnet)" >&2; exit 1 ;;
esac
for s in "${services[@]}"; do
    url=$("upload_$s" 2>/dev/null | tr -d '[:space:]')
    if [[ "$url" == https://* ]]; then echo "$url"; exit 0; fi
done
echo "Upload failed on all services. The report is saved in $OUTPUT_FILE" >&2
exit 1
