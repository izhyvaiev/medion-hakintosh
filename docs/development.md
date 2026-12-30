# Changing the kernel

1. Change the sources in `~/Snapdragon-Hackintosh`. Keep logic without hardware access in its own header, so that it can be tested on Linux.
2. `bash tests/run.sh`: all tests with the real headers, under a minute.
3. `bash scripts/build/4-kernel.sh`: a few minutes.
4. `bash scripts/build/5-stage.sh ~/stage <folder with the everyday kernel>`: the new kernel becomes "macOS test", the everyday one stays.
   After a change in `native-video/daemon` run `6-video.sh` first, and `video.sh` in macOS: kernel and helper are separate programs.
5. In Windows `update.ps1`, restart, choose "macOS test".
6. When it has proven itself for some time, keep its four files as the new everyday folder. Never throw the previous one away.

## Rules

- Never widen the range the SSD driver may write to. It is checked when the kernel is built, and `4-kernel.sh` looks for your values in the finished kernel.
- Changed Wi-Fi sources need their objects deleted (`build/ath12k/obj`), because the cache does not notice. `apply-patches.sh` does it for its own files.
- `src/nw_sta.c` in the Wi-Fi sources is not part of this build; the real path is `src/nw_mainline.c`.
- New features get a boot argument that turns them off, and a log line that says what they decided.
- Linux and Windows drivers are specifications: take facts, never code. No Apple, Qualcomm or Medion files in commits.
- Hardware limits first: read a volume or a clock back before you rely on it.

## Files that must stay private

`config/machine.env` (your serial number and disk IDs), everything in `apple-local` and `firmware`, finished kernels, disk images, and logs that were not cleaned. `.gitignore` covers their usual names, but look at `git diff --cached` anyway.
