# Changelog

All notable changes to the DKMS package `huawei-matebook-audio-fix`.
Every source snapshot under `dkms/src-*` must have an entry here saying what
upstream kernel it is based on, what was changed, and how it was verified.
A snapshot without an entry should not exist.

## The ABI rule (read before touching `dkms/`)

`snd-acp-legacy-mach` (this module) shares `struct acp_card_drvdata` and friends
(`acp-mach.h`, `acp_common.h`) with the in-tree module `snd-acp-mach`. Module
symbol versioning does **not** check struct layouts, so a mismatch is not a clean
load failure: it can corrupt memory at card probe. Therefore:

- Each snapshot is built only for the kernel series it was taken from.
- `acp-mach.h` and `acp_common.h` in a snapshot are byte-identical to that
  kernel's tree (`sha256sum` them).
- The packaging fails closed. `BUILD_EXCLUSIVE_KERNEL` in `dkms.conf` and the
  check in `dkms/Makefile` both refuse unknown series. When that happens, the in-tree
  driver loads: speakers work, but the pops return and the 3.5 mm jack is silent.

## Our delta (what every snapshot must contain)

1. Jack fix: quirk `ES83XX_HP_LOW = BIT(6)`, set for BOM-WXX9 / M1010. It makes the
   headphone-enable GPIO active-low.
2. The speaker amp GPIO is driven from the `Speaker` DAPM widget event:
   - POST_PMU: wait `spk_on_delay_ms` (default 50), then amp on.
   - PRE_PMD: amp off, then wait `spk_off_delay_ms` (default 20).

   The old "Speaker Power" supply widget and its route are removed. Both delays are
   module parameters (0644, capped at 500 ms).
3. The headphone power event writes only the headphone GPIO.
4. GPIOs are requested in the card `probe` op, before the codec probes. The speaker GPIO starts
   `GPIOD_OUT_LOW`. The ACPI name mapping exists only for the lookup. The GPIOs are released through a
   devm action that drives the speaker low and calls `gpiod_put()` on both.
5. `suspend_pre`: amp off and wait. `resume_post`: with the DAPM mutex held, amp back on if
   `speaker_on`.
6. `acp3x_es83xx_shutdown()` turns both amps off. It is called from the new
   `.shutdown` callback in `acp-legacy-mach.c` for ES83XX.

## Porting to a new kernel series

1. Download `linux-X.Y.Z.tar.xz` and `sha256sums.asc` from cdn.kernel.org, then
   check the hash with `sha256sum -c`.
2. Extract the delta from the newest snapshot: `diff -ruN <its upstream base> dkms/src-<old>`.
3. Copy the five files from `sound/soc/amd/acp/` of the new kernel into
   `dkms/src-X.Y/`, and apply the delta with `patch -p1`.
4. Check that the new snapshot's delta against its upstream base matches the old delta
   (ignoring line numbers). Read the full diff and tick the 6 items above. Look closely where our
   code meets new upstream code (for example, devm action order in probe).
5. `sha256sum` the two shared headers against the new tree.
6. Build with `make -C /lib/modules/<kver>/build M=<copy of dkms/> modules W=1`. Our files must
   produce zero warnings. Then compare `modinfo` (depends, import_ns, alias, license, vermagic)
   with the original in-tree module.
7. Add the series to `BUILD_EXCLUSIVE_KERNEL`, bump `PACKAGE_VERSION`, and add an entry
   below. Only call it hardware-tested after the listening tests pass.

Remove a snapshot only together with a changelog entry that says so.

---

## [1.1] - 2026-11-28

### Changed
- `dkms/src/` was moved to `dkms/src-7.2/` **unchanged**.
- `dkms/Makefile` picks `src-<major>.<minor>/` from `KERNELRELEASE` and stops
  with an error if that snapshot does not exist.
- `dkms.conf`: `PACKAGE_VERSION=1.1`, `BUILD_EXCLUSIVE_KERNEL="^7\.(2|3)\."`.
- `install.sh` / `uninstall.sh` read the version from `dkms.conf` and remove all previously added
  versions. `install.sh` installs for every kernel that has headers and reports
  skipped (excluded) kernels.

### Added
- `dkms/src-7.3/`: 7.3.6 upstream files plus our delta.
- `scripts/build-local.sh` / `scripts/uninstall-local.sh`: build and install without DKMS,
  into `/lib/modules/<kver>/updates/`, with the in-tree compression. Both support `--dry-run`.

### Fixed (before the first install)
- The Makefile detected the kbuild pass with `KERNELRELEASE`. DKMS sets that variable on its own
  command line too, so the first pass took the wrong branch and every DKMS build failed
  (closed, at least). It now uses `KBUILD_EXTMOD`. Tested with the exact DKMS command:
  `make -j12 KERNELRELEASE=<kver> KDIR=/lib/modules/<kver>/build`.
- `install.sh` / `uninstall.sh` parsed `dkms status` expecting `pkg/ver, kernel, ...`. An
  added-but-unbuilt version prints `pkg/ver: added`, so it was not removed, and the
  following `dkms add` failed. The pattern now accepts both `,` and `:`.

### Snapshots in this release
| dir | upstream base | headers vs base | delta check | build (W=1) | modinfo vs in-tree | hardware |
|---|---|---|---|---|---|---|
| `src-7.2` | v7.2.11 (kernel.org, sha256 OK) | identical | equals 1.0 source byte-for-byte | 7.2.11-200.fc44: no warnings | identical | **tested** (1.0, kernels 7.2.7–7.2.11) |
| `src-7.3` | v7.3.6 (kernel.org, sha256 OK) | identical | content identical to the 7.2 delta | 7.3.6-200.fc44: no warnings | identical | **tested** 2026-11-28 on 7.3.6 (speaker pops: stop/idle, suspend/resume, boot/login/unlock, shutdown; mic OK). Jack not tested (no device); quirk active per dmesg |

`src-7.3` also contains two upstream changes that were new since 7.2.11, which 1.0 did not have. Both are kept as upstream wrote them:
- The codec device is taken with `acpi_bus_get_primary_device()`, and its reference is dropped by a
  devm action. Devm actions run in reverse order, so our GPIO release runs before that reference is dropped.
- A new DMI entry for HVY-WXX9 / M1060.

### Notes
- Fedora 45 ships `7.2.11-300.fc45` in its base repo and `7.3.6-300.fc45` in updates.
- Fedora's DKMS installs to `extra/` (ignoring `DEST_MODULE_LOCATION`). It moves the
  in-tree module to `/var/lib/dkms/<pkg>/original_module/` and restores it on
  `dkms remove`.
- The 1.0 source ran on 7.3.6 for a while (built by DKMS automatically). This was ABI-safe, because the headers are
  identical, but it was missing the upstream refcount fix.

## [1.0] - 2026-10

- First DKMS release: the jack quirk and the speaker-pop fix in `dkms/src/`, based on v7.2.11
  (verified later, on 2026-11-28). Hardware-tested on BOM-WXX9, Fedora 44, kernels 7.2.7–7.2.11.
