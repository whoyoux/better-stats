# Data sources

Checked on 28 Dec 2026 on a MacBook Air M1 (`MacBookAir10,1`), macOS 27.2.1,
without `sudo`. Other chips have not been tested. Working code for every reading
is in [`scripts/probe-sources.swift`](../scripts/probe-sources.swift):

```sh
swiftc -O scripts/probe-sources.swift -o /tmp/probe-sources && /tmp/probe-sources
```

| Reading | Source | Notes |
| --- | --- | --- |
| CPU | `host_processor_info(PROCESSOR_CPU_LOAD_INFO)` | Tick deltas per core. Free the returned array with `vm_deallocate`. Core groups: names and sizes from `hw.perflevel0` and `hw.perflevel1`, the kind of each core from `cluster-type` of the children of `IODeviceTree:/cpus`. |
| RAM | `host_statistics64(HOST_VM_INFO64)` | App = internal - purgeable pages; plus wired; plus compressor. |
| Memory pressure | `sysctl kern.memorystatus_vm_pressure_level` | 1 normal, 2 warning, 4 critical. |
| Swap | `sysctl vm.swapusage` | |
| GPU | `IOAccelerator`, `PerformanceStatistics` | `Device Utilization %`, `In use system memory`. |
| Disk space | `statfs("/System/Volumes/Data")` | 0.03 ms. `volumeAvailableCapacityForImportantUsage` counts purgeable space as Finder does but took 44 ms, so read it rarely and off the main thread. |
| Disk speed | `IOBlockStorageDriver`, `Statistics` | Byte counters. Disk images and external drives have drivers too. The internal one inherits `Protocol Characteristics` with `Physical Interconnect Location` = `Internal`. |
| Network | `sysctl NET_RT_IFLIST2`, `if_msghdr2` | 64-bit counters. The app uses only the primary interface from `SCDynamicStore`. Adding up all of them would count VPN traffic twice. |
| Temperature | `IOHIDEventSystemClient`, private symbols | See below. |
| System power | SMC key `PSTR` | Watts, `flt `. Adapter power is `PDTR`. |
| Battery | `AppleSmartBattery`, `IOPSNotificationCreateRunLoopSource` | See below. |
| Thermal state | `ProcessInfo.thermalState` | Public API. `thermalStateDidChangeNotification` reports changes. |
| Charger plugged in | `IOPSCreateLimitedPowerNotification` | Silent while only the charge changes, unlike `IOPSNotificationCreateRunLoopSource`. |
| Low Power Mode | `ProcessInfo.isLowPowerModeEnabled` | `NSProcessInfoPowerStateDidChange` reports changes, on any thread. |

## Temperature

Sensors are private API, loaded with `dlsym`, so a missing symbol must simply
turn the module off. This is fine outside the Mac App Store.

- CPU: names starting with `pACC MTR` (performance) and `eACC MTR` (efficiency).
- GPU: `GPU MTR`. SSD: `NAND CH0 temp`. Battery: `gas gauge battery`.
- The two GPU sensors read exactly `30.0` while idle and rose to 45 and 51 °C
  during a 15 s GPU load. `30.0` is a placeholder for a switched-off block, not a
  temperature.
- Some `PMU tdev` sensors return about -21 °C. Ignore anything outside 10-120 °C.
- Creating the client and reading all 57 sensors took 72 ms. With the client
  kept open, reading the 18 useful ones costs 0.6 ms of CPU time.
- Names differ between chip generations. If no known name matches, use the
  average of the `PMU tdie` sensors for the CPU.
- SMC also has temperature keys, but this M1 has no `Tg` (GPU) keys, so HID is the
  main source.

## Battery

- `CurrentCapacity`, `CycleCount`, `IsCharging`, `TimeRemaining`, `Amperage` and
  `Voltage` are at the top level of `AppleSmartBattery`.
- `DesignCapacity` and `NominalChargeCapacity` are inside the `BatteryData`
  dictionary on macOS 27. Look in both places.
- Their ratio gave 92% while macOS itself reports 94%. To match System Settings,
  read `system_profiler SPPowerDataType -json` (0.18 s) when the battery panel
  opens and cache it for a day.

## Processes

- `libproc` can read only the user's own processes (456 of 751 here), so
  `WindowServer` and other system processes are missing.
- `/bin/ps -Axo pid=,pcpu=` sees everything because it is setuid root. It takes
  15 to 100 ms, which is fine while a panel is open. Its `%cpu` follows a busy loop
  within a second.
- Paths come from `proc_pidpath`, which works for all processes.
- **CPU list:** `ps`. It does not list `kernel_task`.
- **RAM list:** `ri_phys_footprint` from `proc_pid_rusage`, the figure Activity
  Monitor shows. For processes that cannot be read, `/usr/bin/top -l 1 -stats
  pid,mem` gives the same figure, but takes 0.33 s of CPU time, so it runs only
  every 15 s. `rss` from `ps` is no substitute: 128 MB instead of 479 MB for
  `WindowServer`.
- **GPU list:** children of `IOAccelerator` have `IOUserClientCreator`
  (`pid 407, WindowServer`) and `AppUsage` with `accumulatedGPUTime` in nanoseconds. Use deltas.
  Names there are cut short, so look up the full name by process ID.
- **SSD list:** `ri_diskio_bytesread` and `ri_diskio_byteswritten`, own processes
  only.

## This Mac has no fan

The SMC `FNum` key is absent on the MacBook Air. Fan speed is not planned.
