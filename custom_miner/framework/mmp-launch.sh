#!/usr/bin/env bash
# Generic mmpOS launcher - the SAME file for every miner. Edit mmp-miner.conf only.
# --- DEFAULT CMD ARGUMENTS FOR CUSTOM MINERS ---
# ./mmp-launch.sh --coin %coin% %pool_protocol% --pool %pool_server%:%pool_port% --user %user% --password %password% --api-port %api_port%
# --- END DEFAULT CMD ARGUMENTS ---
# NOTE: the agent's positional <device_count> <log_file> arguments belong to mmp-stats.sh only;
# the launcher receives just the named arguments above.
cd "$(dirname "$0")" || exit 1
. ./mmp-external.conf

# ---------------- PARSE mmpOS ARGS ----------------
ARGS=("$@"); EXTRA=()
POOL="" PROTO="tcp" USER_VAL="" PASS_VAL="" COIN="" API_PORT=""
i=0
while [[ $i -lt ${#ARGS[@]} ]]; do
    case "${ARGS[$i]}" in
        --pool)     POOL="${ARGS[$((i+1))]}";     ((i+=2)) ;;
        --user)     USER_VAL="${ARGS[$((i+1))]}"; ((i+=2)) ;;
        --password) PASS_VAL="${ARGS[$((i+1))]}"; ((i+=2)) ;;
        --coin)     COIN="${ARGS[$((i+1))]}";     ((i+=2)) ;;
        --api-port) API_PORT="${ARGS[$((i+1))]}"; ((i+=2)) ;;
        tcp|tls)    PROTO="${ARGS[$i]}";          ((i+=1)) ;;
        *)          EXTRA+=("${ARGS[$i]}");       ((i+=1)) ;;
    esac
done
[[ -z "$API_PORT" || "$API_PORT" == "0" ]] && unset API_PORT   # let the conf default apply

# ---------------- LOAD MINER DEFINITION ----------------
. ./mmp-miner.conf
echo "$API_PORT" > .api-port          # mmp-stats.sh reads this

# ---------------- COIN -> ALGO ----------------
ALGO=""
if [[ -n "$COIN" ]] && declare -F coin_to_algo >/dev/null; then
    ALGO="$(coin_to_algo "$COIN")" || {
        ALGO=""; echo "Warning: coin '$COIN' is not mapped, skipping algo (miner defaults / extra args apply)." >&2; }
fi

# ---------------- POOL PROTOCOL ----------------
if [[ -n "$POOL" && "$POOL" != *://* ]]; then
    if declare -F miner_pool_url >/dev/null; then
        POOL="$(miner_pool_url "$PROTO" "$POOL" "$ALGO")"
    elif [[ "$PROTO" == "tls" ]]; then
        POOL="${MINER_PROTO_TLS-stratum+ssl://}${POOL}"
    else
        POOL="${MINER_PROTO_TCP-stratum+tcp://}${POOL}"
    fi
fi

# ---------------- WALLET / WORKER ----------------
WALLET="$USER_VAL"; WORKER=""
if [[ "$USER_VAL" == *.* ]]; then WALLET="${USER_VAL%%.*}"; WORKER="${USER_VAL#*.}"
elif [[ -n "$USER_VAL" ]]; then WORKER="$(hostname)"; fi

# ---------------- HiveOS-package mode ----------------
if [[ "$LAUNCH_MODE" == "hive" ]]; then
    export CUSTOM_MINER="$EXTERNAL_NAME" CUSTOM_ALGO="$ALGO" CUSTOM_URL="$POOL" \
           CUSTOM_PASS="${PASS_VAL:-x}" CUSTOM_TEMPLATE="$USER_VAL" WAL="$USER_VAL" \
           WORKER_NAME="$WORKER" CUSTOM_USER_CONFIG="${EXTRA[*]}"
    . ./h-manifest.conf
    declare -F miner_config_gen >/dev/null && miner_config_gen
    exec ./h-run.sh
fi

# ---------------- NATIVE mode ----------------
CMD=( "$MINER_EXEC" )
[[ -n "$ALGO" && -n "$MINER_ALGO_FLAG" ]] && CMD+=( $MINER_ALGO_FLAG "$ALGO" )
[[ -n "$POOL" && -n "$MINER_POOL_FLAG" ]] && CMD+=( $MINER_POOL_FLAG "$POOL" )
if [[ "$MINER_USER_SPLIT" == "1" ]]; then
    [[ -n "$WALLET" ]] && CMD+=( $MINER_WALLET_FLAG "$WALLET" )
    [[ -n "$WORKER" ]] && CMD+=( $MINER_WORKER_FLAG "$WORKER" )
elif [[ -n "$USER_VAL" ]]; then
    CMD+=( $MINER_USER_FLAG "$USER_VAL" )
fi
if [[ -n "$PASS_VAL" && -n "$MINER_PASS_FLAG" ]]; then
    [[ "$MINER_PASS_SKIP_X" == "1" && "$PASS_VAL" == "x" ]] || CMD+=( $MINER_PASS_FLAG "$PASS_VAL" )
fi
[[ -n "$API_PORT" && -n "$MINER_API_FLAG" ]] && CMD+=( $MINER_API_FLAG "$API_PORT" )
CMD+=( "${MINER_FIXED_ARGS[@]}" "${EXTRA[@]}" )

echo "Running: ${CMD[*]}"
exec "${CMD[@]}"
