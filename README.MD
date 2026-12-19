# mmpOS Configuration Guides

Configuration guides for [mmpOS](https://app.mmpos.eu/), a mining management platform for efficient mining operations
and monitoring. Visit the [mmpOS website](https://app.mmpos.eu/) to learn more about its features.

## Contents

### Getting started
| Guide | What it covers |
|---|---|
| [Use mmpOS as docker](/USE_DOCKER.MD) | Try mmpOS (e.g. for simple CPU mining) without installing the OS or touching your own Linux distro |
| [Custom placeholders](/USE_CUSTOM_PLACEHOLDERS.MD) | Use placeholders instead of maintaining many miner profiles, each with its quirks |
| [Auto switch per coin](/USE_AUTOSWITCH.MD) | Switch rig configurations automatically based on the coin in the active miner profile |

### Custom miners
| Guide | What it covers |
|---|---|
| [Custom miners](/CUSTOM_MINER.MD) | Set up your first custom miner: the `mmp-launch.sh` / `mmp-stats.sh` contract, packing, and an optional helper framework with a HiveOS converter |
| [`custom_miner/`](/custom_miner/README.MD) | Example scripts and the helper framework |
| [MMP plugins](/MMP_PLUGINS.MD) | Plugin directory structure and workflow |

### Mining guides
| Guide | What it covers |
|---|---|
| [Mine on Kryptex pools](/MINE_ON_KRYPTEX.MD) | Pool configuration for Kryptex |
| [Mine Qubic](/MINE_QUBIC.MD) | Qubic clients, apoolminer, and profile switching on idle |
| [Set up rushminer (FPGA)](/SETUP_RUSHMINER.MD) | rushminer is a native miner in mmpOS since 25.09.2024 |

### Automation
| Guide | What it covers |
|---|---|
| [mmpOS public API](/USE_MMPOS_API.MD) | Automate things, e.g. a solar powered farm |
| [`scripts/`](/scripts/README.MD) | Ready-made automation scripts (profile switching, scheduled mining, Qubic switcher) |

## Repository layout

```
.
├── *.MD                 guides (flat, so existing links keep working)
├── custom_miner/        custom miner examples and the helper framework
├── scripts/             automation scripts, fetched by raw URL: don't rename or move
├── imgs/                screenshots used by the guides
└── movs/                screen recordings used by the guides
```

More guides will follow soon. Feel free to submit PRs with your own guides too.

## Donation 
-  Of course the best way to donate is to purchase credits, but if you wish to spare a cup of tea or something.
-  Below are my donation wallets:
-  Kaspa(KAS): kaspa:qqe48ufvtanv6t0dn73j2rggf94dzhewxskfl3s67gycppnd874d6fda89eyl
-  Ethereum(ETH): 0xE1D39706a292a349D719E9f63dB04eB0a6E09c9D
-  Litecoin(LTC): ltc1qfxum09cw54ggptsl46dwfw9vdysm4vqhmmgdvh
