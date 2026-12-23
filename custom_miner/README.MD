# Custom miner examples

Start with the [Custom miners guide](/CUSTOM_MINER.MD), which explains the `mmp-launch.sh` / `mmp-stats.sh` /
`mmp-external.conf` contract.

| Path | What it is |
|---|---|
| [`framework/`](framework) | Optional helper framework: generic `mmp-launch.sh` and `mmp-stats.sh`, a lolMiner example, and `tools/hive2mmp.sh` to wrap a HiveOS package. Not part of mmpOS, see the guide |
| [`profile-template.json`](profile-template.json) | Miner profile import/export template, see [how to fill it in](/CUSTOM_MINER.MD#importexport-a-miner-profile) |
| [`profile-example-trai.json`](profile-example-trai.json) | Filled-in template (example miner, TRAI) |
| [`mmp-launch.txt`](mmp-launch.txt) | Hand-written launcher example |
| [`mmp-stats-api.txt`](mmp-stats-api.txt) | Stats from a miner's JSON API |
| [`mmp-stats-logfile.txt`](mmp-stats-logfile.txt) | Stats parsed from the log file |
| [`mmp-stats-extended.txt`](mmp-stats-extended.txt) | Extended stats script for apool.io miner (API) |
| [`mmp-stats-ext2.txt`](mmp-stats-ext2.txt) | New-format log parser for [Rushminer](https://github.com/quayd/RushMiner) |
| [`apool_example/`](apool_example) | Stats scripts for apoolminer (API) and zkminer (log file) |

The `.txt` examples are meant to be copied as `mmp-*.sh`.
