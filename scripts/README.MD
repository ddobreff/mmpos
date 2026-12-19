# Automation scripts

> These scripts are downloaded by their raw GitHub URL (see the guides and the scripts themselves), so **don't rename
> or move them**.

| Script | Purpose | Guide |
|---|---|---|
| [`qubic-switch.sh`](qubic-switch.sh) | Switch rig miner profiles for scheduled Qubic mining; install it on one rig or any Linux box with crontab | [Mine Qubic](/MINE_QUBIC.MD) |
| [`scheduled_mining.sh`](scheduled_mining.sh) | Schedule mining on the rigs listed in `rigs.txt`, e.g. for a solar powered farm | [mmpOS API](/USE_MMPOS_API.MD) |
| [`switch_profile.sh`](switch_profile.sh) | Set a rig's miner profiles through the API (`active` = primary profile, `inactive` = primary + secondary) | [mmpOS API](/USE_MMPOS_API.MD) |
| [`quickpod-switch.sh`](quickpod-switch.sh) | Change profiles depending on whether the machine is rented on Quickpod | [mmpOS API](/USE_MMPOS_API.MD) |
| [`vast-ai-switch.sh`](vast-ai-switch.sh) | Change profiles depending on whether the machine is rented on Vast.ai | [mmpOS API](/USE_MMPOS_API.MD) |
| [`debugme.sh`](debugme.sh) | System debugging report (hardware via devicetool, drivers, versions, logs) uploaded to a free paste service; prints the link for support | |
| [`mmp_rewrite.sh`](mmp_rewrite.sh) | Convert a supported Ubuntu (14.04 to 24.04) install into mmpOS; run as root | |
