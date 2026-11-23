# L21 Knowledge Check — Answers

1. Five steps: (1) Define — what is broken, since when, who is affected, what recently changed; (2) Gather — event logs, service status, performance counters, network traces, change log; (3) Analyse — form hypotheses, test the most likely cause first, work through the stack layer by layer; (4) Fix — apply the smallest change that addresses the root cause; document every change made; (5) Verify — confirm the problem is resolved from the user's perspective; monitor for recurrence.

2. `\Processor(_Total)\% Processor Time`. Healthy threshold: below 80% sustained over 5+ minutes. If consistently above 80%, identify the process consuming CPU with `Get-Process | Sort-Object CPU -Descending | Select-Object -First 10`. A single spike to 100% is usually not a problem; sustained high CPU causes request queuing and timeouts.

3. `Get-Counter`. Example: `Get-Counter -Counter "\Processor(_Total)\% Processor Time" -SampleInterval 5 -MaxSamples 12`. This collects 12 samples at 5-second intervals (1 minute of data). To collect to a file for later analysis: `Get-Counter ... | Export-Counter -Path C:\Logs\perf.blg -FileFormat BLG`.

4. Reliability Monitor. Launch with `perfmon /rel` or search "Reliability Monitor" in the Start menu. It shows a daily reliability score (1-10) and a timeline of: application failures (red X), hardware failures (red X), warnings (yellow triangle), and software installs/uninstalls (blue information). Correlating a reliability score drop with a software install often identifies the cause of a problem.

5. `(Get-Date) - (Get-CimInstance Win32_OperatingSystem).LastBootUpTime` returns a TimeSpan. For days: `[math]::Round(((Get-Date) - (Get-CimInstance Win32_OperatingSystem).LastBootUpTime).TotalDays, 1)`. For a quick readable format: `(Get-CimInstance Win32_OperatingSystem).LastBootUpTime`. Remote: `Invoke-Command -ComputerName APP01 -ScriptBlock { (Get-CimInstance Win32_OperatingSystem).LastBootUpTime }`.

6. Previous Versions (also called Shadow Copies of Shared Folders). When VSS snapshots are enabled on a volume, users can right-click a folder or file → Properties → Previous Versions tab → select a date/time → Restore or Open. This requires the VSS snapshot to exist for the volume containing the file. Enable: right-click the volume in Server Manager → Configure Shadow Copies → set a schedule.

7. "What changed recently?" — the most common cause of an unexpected server problem is a recent change (patch, deployment, configuration change, cabling change). Before spending time on deep analysis, check the change log, the Windows reliability monitor, and the System event log for recent installs or errors. This often identifies the root cause in minutes rather than hours.

8. `resmon.exe` (Resource Monitor). It shows real-time per-process CPU usage, memory (working set, private bytes, faults), disk I/O (reads/sec, writes/sec per process), and network (bytes sent/received per process and per connection). Launch from Task Manager → Performance tab → Open Resource Monitor, or run `resmon` from the command line.
