# L21 Knowledge Check — Hints

1. The five steps follow a logical sequence: first understand the problem, then collect information, then reason about it, then act, then confirm. The last step is often skipped but is crucial.

2. The counter path uses backslash notation. The object is Processor, the instance is _Total (all cores combined), and the metric name describes what percentage of time the CPU is busy.

3. The cmdlet starts with Get-Counter. It takes a -Counter parameter with the counter path and -MaxSamples to control how many readings to take.

4. This Windows tool shows a graph of your system's reliability score over time, with markers for crashes, errors, and software installs. Its name suggests it monitors reliability.

5. The CIM class Win32_OperatingSystem has a property that records the last boot time. Subtract it from the current date to get the uptime duration.

6. This Windows feature uses VSS snapshots to let users restore their own files. Users access it via right-click → Properties → a tab with a time-travel theme.

7. Before you do anything else when a problem arrives, what is the single most useful piece of context a change log gives you?

8. This Windows GUI tool's name contains "Resource" and "Monitor." It is launched with a four-letter command: res + mon.
