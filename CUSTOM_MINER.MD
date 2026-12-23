# Custom miner setup for mmpOS

Any executable can be a custom miner in mmpOS. The agent downloads your `.tar.gz`, unpacks it to
`/opt/mmp/miners/custom-$(echo -n "your-download-url/miner.tar.gz" | sha256sum | cut -c1-5)` and talks to it
through three files:

| File | Purpose |
|---|---|
| `mmp-launch.sh` | Receives the mmpOS UI arguments and starts the miner |
| `mmp-stats.sh` | Called by `mmp agent`, prints the stats JSON |
| `mmp-external.conf` | Miner name and version (informational, mmpOS displays nothing from it) |

```bash
# mmp-external.conf
EXTERNAL_NAME=myfirstminer
EXTERNAL_VERSION=1.0
```

You can write the two scripts by hand (see [the contract](#the-mmpos-contract) and the examples in
[`custom_miner/`](custom_miner)), **or** use the [optional helper framework](#optional-helper-framework) at the end of
this page, which provides ready-made generic scripts so that a new miner only needs one small config file.

## Contents
1. [The mmpOS contract](#the-mmpos-contract)
2. [Packing and using your miner](#packing-and-using-your-miner)
3. [Import/export a miner profile](#importexport-a-miner-profile)
4. [Built-in integration via `/mmpos`](#built-in-integration-via-mmpos)
5. [Optional helper framework](#optional-helper-framework)
   ([quick start](#quick-start), [mmp-miner.conf](#mmp-minerconf-reference), [stats modes](#stats-modes),
   [HiveOS converter](#converting-a-hiveos-package), [testing](#testing-locally))

---

## The mmpOS contract

This is what the generic scripts implement. You only need it for non-standard needs.

### Arguments given to `mmp-launch.sh`
```
./mmp-launch.sh --coin %coin% %pool_protocol% --pool %pool_server%:%pool_port% --user %user% --password %password% --api-port %api_port%
```

| Argument | Meaning |
|---|---|
| `--coin` | Coin token. Map it to an algorithm; if unmapped, discard it safely |
| `tcp` / `tls` (bare word) | `%pool_protocol%` |
| `--pool` | `host:port` only, without `stratum+tcp\|ssl` |
| `--user` | `wallet.worker` (default `%wallet_address%.%rig_name%%miner_id%`) |
| `--password` | default `x` |
| `--api-port` | API port from the profile, ignored if the miner has none |

Extra arguments from the profile's advanced settings are appended and must be passed on as-is.

### `mmp-stats.sh`
Executable, with a `#!/usr/bin/env bash` shebang. Called by the agent as `mmp-stats.sh <device_count> <log_file>`.
`$1` is the number of devices the agent wants stats for (all devices if no platform is set on the dashboard) and `$2` is the
log file (screenlog) the agent provides. `mmp-launch.sh` does **not** receive these two, only the named arguments above.

#### Stats output format
Rules:
- `busid` (PCI bus) **or** `index` count must always match `hash` count. Bus ids are decimal or hex JSON numbers.
- Hashrate: float or integer in `hash`. Units in `units`: `hs, khs, mhs, ghs, ths`.
- `air` = Accepted, Invalid, Rejected, as strings. It is also required to show total shares per hour.
- CPU: put `"cpu"` as the first `busid`, then GPU bus ids. FPGA: use `uid` (USB bus id or serial).
- Per-device `shares` (see [below](#per-device-share-monitoring)) should **always be provided when the miner exposes them**.

```json
{
  "busid": [1, 2, 3, 4, 5, 6],
  "hash": [111.0, 112.0, 113.0, 114.0, 115.0, 116.0],
  "units": "hs",
  "air": ["5", "1", "2"],
  "miner_name": "myfirstminer",
  "miner_version": "1.0"
}
```
#### Per-device share monitoring
Since 10 October mmpOS supports per-device share monitoring. Add this to the JSON above, one entry per device in the
same order as `busid`/`index`:

```javascript
  "shares": {
    "accepted": [ 1, 0, 0, 0, 0, 1 ],   // accepted shares per device (6 devices in this example)
    "rejected": [ 0, 0, 0, 0, 0, 0 ],   // shown as rejected %
    "invalid":  [ 0, 0, 0, 0, 0, 0 ]    // shown as error rate per device
  }
```
> `air` is still required, it feeds the total shares per hour. Always send both.

CPU example: `"busid": ["cpu"]`. FPGA example (extra `temp`, `voltage`, `watt`, `sclk`, `shares`):

```json
{
  "uid": ["153300000944", "50241A29CNC9"],
  "hash": ["1.80", "3.60"], "temp": ["54.8", "49.9"], "voltage": ["663", "596"],
  "watt": ["0", "112"], "sclk": ["600.00", "600.00"],
  "shares": { "accepted": [3, 10], "rejected": [0, 0], "invalid": [0.00, 0.00] },
  "air": [26, 0, 0], "units": "ghs",
  "miner_name": "hashreactor", "miner_version": "0.3.1"
}
```
CPU and FPGA output isn't produced by the generic script. Write your own `mmp-stats.sh` for those
(the agent only needs the executable and the JSON above).

#### Getting PCI bus ids in mmpOS
The generic script includes this helper; call `get_bus_ids 10de` (NVIDIA), `1002` (AMD), none (Intel):

```bash
get_bus_ids() {
    local vendor_id="$1" gpu_info_json="/run/gpu-info.json" busids=() vendor
    vendor_id=$(echo "$vendor_id" | tr -d '[:space:]')
    case "$vendor_id" in
        10de) vendor="nvidia" ;;
        1002) vendor="amd_sysfs" ;;
        *)    vendor="intel_sysfs" ;;
    esac
    local bus_ids
    bus_ids=$(jq -r ".device.GPU.${vendor}_details.busid[]" "$gpu_info_json" 2>/dev/null)
    [[ -z "$bus_ids" ]] && return 1
    while read -r bus_id; do
        local hex=${bus_id:5:2}
        busids+=($((16#$hex)))
    done <<< "$bus_ids"
    echo "${busids[*]}"
}
```

## Packing and using your miner

Pack as `.tar.gz` / `.tgz` **inside a directory** (the directory name doesn't matter, the agent renames it):

```bash
tar -czf myfirstminer-1.0.tgz myfirstminer
```

Upload it somewhere downloadable, then in mmpOS: create a miner profile, select *Custom miner* and enter the
download URL, choose the pool, and (optionally) put extra arguments under advanced settings. Finally export the
profile to share it with other mmpOS users.

## Import/export a miner profile

A miner profile, with its pools and wallets, can be exported to JSON and imported by other users.

- [`profile-template.json`](custom_miner/profile-template.json): template to fill in
- [`profile-example-trai.json`](custom_miner/profile-example-trai.json): filled-in example (an example miner mining TRAI); put your
  own download URL, pool and wallet address in it before importing

To import: **Miner profiles → Import from JSON**, paste the JSON string or select the file, press **Import**, then
**Add pool** and **Add miner profile**.

![Import](/imgs/import_profile.png)

### Filling in the template

Replace these with real values:

| Placeholder | Value | Example |
|---|---|---|
| `%profile_name%` | Name of the miner profile | `example-TRAI` |
| `%COIN%` | Coin ticker | `TRAI` |
| `%platform%` | Operating system of the profile (`os`) | `linux` |
| `%download_url%` | URL of your `.tar.gz` | |
| `%api_port%` in `api_port` | Number, without quotes | `4444` |
| `%pool_server%`, `%pool_port%`, `%pool_name%`, `%password%` in `pools` | Pool details | |
| `%wallet_address%`, `%wallet_name%` in `wallets` | Your wallet | |
| `ssl` | `true` for a TLS pool | |

**Leave these as they are**, mmpOS substitutes them when the miner starts: everything in `commandline`, and
`%wallet_address%.%rig_name%%miner_id%` in the pool `username`.

`%pool_protocol%` in `commandline` becomes `tcp` or `tls` depending on the pool's `ssl` setting, so your launcher must
accept it as a bare argument and map it (see [the contract](#arguments-given-to-mmp-launchsh)).

## Built-in integration via `/mmpos`

Since agent v4.0.18 a miner can serve `http://host:port/mmpos` returning exactly the stats JSON above; then no
`mmp-stats.sh` is needed for a built-in miner, and mmpOS can add it as built-in on request. For a custom miner
that has this endpoint, the optional framework below supports it with `STATS_MODE=mmpos`.

---

## Optional helper framework

> **Not part of mmpOS.** Everything in this section is an optional convenience in
> [`custom_miner/framework`](custom_miner/framework). mmpOS only ever sees the three files above. The framework
> supplies generic `mmp-launch.sh` / `mmp-stats.sh` that read an extra file, `mmp-miner.conf`, a convention of these
> scripts that the agent knows nothing about. You can ignore it and write the scripts yourself.

| File | Who writes it |
|---|---|
| `mmp-launch.sh`, `mmp-stats.sh` | generic, copy as-is from `custom_miner/framework` |
| `mmp-external.conf` | you (2 lines) |
| `mmp-miner.conf` | you: a declarative description of your miner (framework only) |

Already have a HiveOS custom miner? [Convert it in one command](#converting-a-hiveos-package).

### Quick start

```bash
mkdir lolminer && cd lolminer
cp custom_miner/framework/mmp-launch.sh custom_miner/framework/mmp-stats.sh .   # generic, never edited
cp custom_miner/framework/examples/lolminer/mmp-*.conf .                        # start from the lolMiner example
cp /path/to/lolMiner .                                                          # the miner binary
$EDITOR mmp-external.conf mmp-miner.conf                                        # describe your miner
chmod +x mmp-launch.sh mmp-stats.sh lolMiner
tar -czf lolminer-1.96a.tgz -C .. lolminer                                      # pack inside a directory
```

The generic scripts and examples live in [`custom_miner/framework`](custom_miner/framework). The older single-file examples ([launch](custom_miner/mmp-launch.txt), [stats via API](custom_miner/mmp-stats-api.txt), [stats via log](custom_miner/mmp-stats-logfile.txt), [extended log parser](custom_miner/mmp-stats-ext2.txt)) remain valid for fully hand-written miners.

Requirements on the rig: `bash`, `jq`, `curl` (all present on mmpOS).

### Package layout

```
lolminer/
├── mmp-launch.sh        generic (shared)
├── mmp-stats.sh         generic (shared)
├── mmp-external.conf    EXTERNAL_NAME / EXTERNAL_VERSION
├── mmp-miner.conf       your miner definition
└── lolMiner             the miner itself (+ anything it needs)
```

`mmp-external.conf` is informational only, mmpOS displays nothing from it, but the generic stats script
puts `miner_name`/`miner_version` into the JSON from it:

```bash
EXTERNAL_NAME=lolminer
EXTERNAL_VERSION=1.96a
```

### mmp-miner.conf reference

The file is sourced by bash by both scripts. Start from [`custom_miner/framework/examples/lolminer/`](custom_miner/framework/examples/lolminer/mmp-miner.conf)
(native launch, JSON API stats).

#### Launch

| Variable | Meaning |
|---|---|
| `LAUNCH_MODE` | `native` (default) builds the command line; `hive` runs a wrapped HiveOS package |
| `MINER_EXEC` | Binary to run, e.g. `./lolMiner` |
| `MINER_ALGO_FLAG` | Flag for the algorithm, e.g. `--algo`. Empty = never pass an algorithm |
| `MINER_POOL_FLAG` | Flag for the pool URL |
| `MINER_USER_FLAG` | Flag taking the unified `wallet.worker` string |
| `MINER_USER_SPLIT=1` | Instead use `MINER_WALLET_FLAG` + `MINER_WORKER_FLAG` (worker defaults to hostname) |
| `MINER_PASS_FLAG` | Flag for the password. `MINER_PASS_SKIP_X=1` omits it when the password is the default `x` |
| `MINER_API_FLAG` | Flag for the API port. Empty = miner has no API flag |
| `API_PORT` | Default API port: `API_PORT=${API_PORT:-4068}`. The UI value overrides it; the launcher saves the final value to `.api-port` for `mmp-stats.sh` |
| `MINER_PROTO_TCP`, `MINER_PROTO_TLS` | Pool prefixes. Default `stratum+tcp://` and `stratum+ssl://`. Set to empty for bare `host:port` |
| `MINER_FIXED_ARGS=( ... )` | Arguments always added (bash array) |

Any argument mmpOS passes that the launcher doesn't know is forwarded to the miner **as-is**.

#### Hooks (functions in the conf, both optional)

```bash
# Coin -> algorithm. Return 1 for unknown coins: the algo argument is then dropped
# and the miner falls back to its own default / the user's extra arguments.
coin_to_algo() {
    case "${1^^}" in
        PRL|PEARL|PEARLHASH)      echo pearlhash ;;
        QUAN|QUANTUS)             echo quantus ;;
        TRAI|TENRAI|TENQ)         echo tenq ;;
        *)                        return 1 ;;
    esac
}

# Full control over the pool URL. $1=tcp|tls  $2=host:port  $3=algo. Used instead of MINER_PROTO_*.
miner_pool_url() {
    [[ "$1" == tls ]] && echo "stratum+ssl://$2" || echo "stratum+tcp://$2"
}
```

> `%pool_protocol%` arrives as `tcp` or `tls` (`tls` when SSL is enabled on the pool). Map it to whatever your miner
> expects. mmpOS never includes `stratum+tcp|ssl` in `--pool`.

#### Adding a coin

One line in `coin_to_algo`. Put every alias (ticker, full name) on the same line, they're matched upper-cased.

### Stats modes

Set `STATS_MODE` in `mmp-miner.conf`. All modes produce the same output, so you never build JSON yourself.

#### `api`: miner has a JSON API
```bash
STATS_MODE=api
STATS_API_URL="http://127.0.0.1:${API_PORT}/gpu"
STATS_UNITS=hs                          # hs | khs | mhs | ghs | ths (fixed value)
STATS_JQ_UNITS='.Algorithms[0].Performance_Unit'   # optional, instead of STATS_UNITS: read it from the API ("mh/s" -> mhs)
STATS_JQ_HASH='[.data.gpus[].hash]'     # jq filter -> array of numbers, one per device
STATS_JQ_BUS='[.data.gpus[].bus]'       # optional, PCI bus numbers
STATS_JQ_ACC='[.data.gpus[].valid] | add'   # optional, totals
STATS_JQ_REJ='[.data.gpus[].stale] | add'
STATS_JQ_INV='[.data.gpus[].inval] | add'
# Per-device shares, jq filters returning one number per device (sent whenever STATS_JQ_DEV_ACC is set):
STATS_JQ_DEV_ACC='[.data.gpus[].valid]'
STATS_JQ_DEV_REJ='[.data.gpus[].stale]'
STATS_JQ_DEV_INV='[.data.gpus[].inval]'
```

#### `log`: parse the log the agent provides
mmpOS keeps the miner's console output in a screenlog and hands it to `mmp-stats.sh` as `$2`. **Nothing is written to
the filesystem**, so don't pass a `--log-file` flag; the miner just has to print its hashrate and share lines to
stdout (disable any TUI/redraw layout in `MINER_FIXED_ARGS`).

```bash
STATS_MODE=log
STATS_HASH_RE='Device \[([0-9]+)\] hashRate: ([0-9.]+) *([A-Za-z]*)'   # EXACTLY 3 groups: device, value, unit
STATS_DEV_MIN=1                          # ignore device indexes below this (e.g. a "total" row 0)

# Shares, either A or B (per counter: ACC / REJ / INV)
STATS_ACC_TOTAL_RE='Accepted: ([0-9]+)'  # A: miner prints running totals, 1 group; the last match wins
STATS_REJ_RE='Solutions rejected'        # B: count matching lines

# Per-device shares: ERE with 1 group capturing the device index; lines are counted per device
STATS_DEV_ACC_RE='Device \[([0-9]+)\] share accepted'
STATS_DEV_REJ_RE=''
STATS_DEV_INV_RE=''
```
The latest rate per device comes from the last `STATS_TAIL` (default 3000) lines, normalised to H/s from
`H, KH, MH, GH, TH`. Per-device shares are sent whenever `STATS_DEV_ACC_RE` is set and (missing rejected/invalid are reported as 0).
Prefer option A when the miner prints totals: a screenlog is a limited window, so counting
lines (B) only covers what is still in it and can drop after the buffer rolls over.

#### `mmpos`: the miner serves the agent format itself
The miner exposes `http://127.0.0.1:$API_PORT/mmpos` returning the [output format](#stats-output-format); the
script passes it through. See [built-in integration](#built-in-integration-via-mmpos).

#### `hive`: wrapped HiveOS package
Used by the converter; runs `h-stats.sh` and translates its `$stats`. See next section.

### Converting a HiveOS package

`custom_miner/framework/tools/hive2mmp.sh` wraps an existing HiveOS custom miner (the `h-manifest.conf`, `h-config.sh`, `h-run.sh`,
`h-stats.sh` set) so it runs unmodified on mmpOS:

```bash
custom_miner/framework/tools/hive2mmp.sh ./myhivepkg ./myhivepkg-mmp ETC=ETCHASH KAS=KASPA
tar -czf myhivepkg-1.0.tgz -C . myhivepkg-mmp
```

Hive packages usually read a log file their own `h-run.sh` writes (via a `--log-file` flag). If you pass
`--agent-log` the converter sets `STATS_LOG_FROM_AGENT=1` and `mmp-stats.sh` copies the agent's screenlog (`$2`) to that
path on every call before running `h-stats.sh`. Use it only when the package's `h-run.sh` does **not** write the same
file itself, otherwise both would write to it.

What it does:

1. Copies the Hive package and adds the generic `mmp-launch.sh` / `mmp-stats.sh`.
2. Reads `CUSTOM_NAME` / `CUSTOM_VERSION` from `h-manifest.conf` → writes `mmp-external.conf`.
3. Moves `CUSTOM_LOG_BASENAME` in `h-manifest.conf` to `/run/mmp-<name>/log` (tmpfs, not the disk).
4. Writes `mmp-miner.conf` with `LAUNCH_MODE=hive`, `STATS_MODE=hive` and a `coin_to_algo()` built from the `COIN=algo` pairs
   (no pairs: the lower-cased coin is passed through; edit it afterwards).

At runtime, in `hive` mode:

| mmpOS → Hive | |
|---|---|
| `--coin` (via `coin_to_algo`) | `CUSTOM_ALGO` |
| `--pool` + protocol | `CUSTOM_URL` |
| `--user` | `WAL`, `CUSTOM_TEMPLATE`, `WORKER_NAME` (part after the dot) |
| `--password` | `CUSTOM_PASS` |
| other arguments | `CUSTOM_USER_CONFIG` |

The launcher then runs `miner_config_gen` (→ `h-config.sh`) and `exec ./h-run.sh`. For stats, `h-stats.sh` is
executed and its `$stats` JSON is translated: `hs` + `hs_units` → `hash`/`units`, `bus_numbers` → `busid` (else
`index`), `ar` → `air`.

Limits: packages that depend on Hive-only helpers (`gpu_stats` from the Hive agent, `miner-run`, `colors`) must
tolerate their absence, as most do. Add a `miner_pool_url()` hook to `mmp-miner.conf` if the package needs a specific
protocol prefix (the converter doesn't know it). Always test, see [Testing locally](#testing-locally).

### Testing locally

```bash
# launch: prints the final command, which is exec'd
./mmp-launch.sh --coin PRL tls --pool pool.example:3333 --user WALLET.rig1 --password x --api-port 0

# stats: with the miner running (or a stub named like it)
./mmp-stats.sh 2 /path/to/saved-console-output.log | jq .
```

A stub binary that just prints its arguments makes it easy to check the command line without a GPU:
`printf '#!/bin/sh\necho "ARGS: $@"\n' > myminer; chmod +x myminer`.

Checklist: unknown coin doesn't break the launch · `tls` and `tcp` both give the right URL · `busid`/`index` count equals
`hash` count · the stats script prints a message (not JSON) when
the miner isn't running.
