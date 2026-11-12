// Rules for the CHK-UNIT browser checker. Pure logic so it can be unit-tested with plain Node.
// Teaching aid, not systemd: `systemd-analyze verify` on a real machine is the authority.

const KNOWN: Record<string, Set<string>> = {
  Unit: new Set(["Description", "Documentation", "After", "Before", "Requires", "Wants", "BindsTo", "PartOf", "Conflicts", "Requisite",
    "ConditionPathExists", "ConditionPathIsDirectory", "AssertPathExists", "StartLimitIntervalSec", "StartLimitBurst", "OnFailure", "DefaultDependencies"]),
  Service: new Set(["Type", "ExecStart", "ExecStartPre", "ExecStartPost", "ExecReload", "ExecStop", "ExecStopPost", "Restart", "RestartSec",
    "TimeoutStartSec", "TimeoutStopSec", "TimeoutSec", "User", "Group", "WorkingDirectory", "Environment", "EnvironmentFile", "PIDFile",
    "RemainAfterExit", "KillMode", "KillSignal", "StandardOutput", "StandardError", "SyslogIdentifier", "LimitNOFILE", "Nice",
    "NoNewPrivileges", "PrivateTmp", "ProtectSystem", "ProtectHome", "ReadWritePaths", "DynamicUser", "RuntimeDirectory",
    "StateDirectory", "LogsDirectory", "CapabilityBoundingSet", "AmbientCapabilities", "MemoryMax", "CPUQuota", "WatchdogSec", "NotifyAccess",
    "SuccessExitStatus", "UMask"]),
  Install: new Set(["WantedBy", "RequiredBy", "Alias", "Also", "UpheldBy"]),
}
const TYPES = ["simple", "exec", "forking", "oneshot", "dbus", "notify", "notify-reload", "idle"]
const RESTART = ["no", "on-success", "on-failure", "on-abnormal", "on-watchdog", "on-abort", "always"]
const TARGET = /\.(target|service|socket|timer|path|mount)$/

export interface Finding {
  line: number
  level: "error" | "warning"
  text: string
}

export function checkUnit(src: string): Finding[] {
  const out: Finding[] = []
  let section = ""
  const seen = new Map<string, number>()
  const values: Record<string, string> = {}
  src.split(/\r?\n/).forEach((raw, i) => {
    const n = i + 1
    const line = raw.trim()
    if (!line || line.startsWith("#") || line.startsWith(";")) return
    const sec = line.match(/^\[(.+)\]$/)
    if (sec) {
      section = sec[1]
      if (!KNOWN[section]) out.push({ line: n, level: "warning", text: `[${section}] is not a standard section of a .service unit.` })
      seen.set(section, n)
      return
    }
    const kv = line.match(/^([A-Za-z]+)\s*=\s*(.*)$/)
    if (!kv) return out.push({ line: n, level: "error", text: `Not a "Key=value" line: ${line}` })
    const [, key, value] = kv
    if (!section) return out.push({ line: n, level: "error", text: `${key}= appears before any [Section] header.` })
    if (raw !== raw.trimStart()) out.push({ line: n, level: "warning", text: `Leading spaces before ${key}= are unusual in unit files.` })
    if (KNOWN[section] && !KNOWN[section].has(key)) {
      const other = Object.entries(KNOWN).find(([, keys]) => keys.has(key))?.[0]
      out.push({
        line: n,
        level: other ? "error" : "warning",
        text: other ? `${key}= belongs in [${other}], not [${section}].` : `${key}= is not a key this checker knows; check the spelling against systemd.service(5).`,
      })
    }
    values[`${section}.${key}`] = value
    if (key === "Type" && !TYPES.includes(value)) out.push({ line: n, level: "error", text: `Type=${value} is not valid. Use one of: ${TYPES.join(", ")}.` })
    if (key === "Restart" && !RESTART.includes(value)) out.push({ line: n, level: "error", text: `Restart=${value} is not valid. Use one of: ${RESTART.join(", ")}.` })
    if (key.startsWith("Exec") && value) {
      const cmd = value.replace(/^[-@:+!]+/, "").split(/\s+/)[0]
      if (!cmd.startsWith("/"))
        out.push({ line: n, level: "warning", text: `${key}= starts with "${cmd}". Use an absolute path (e.g. /usr/bin/${cmd}) so the service never depends on PATH or the working directory.` })
    }
    if (key === "WorkingDirectory" && value && !value.startsWith("/") && value !== "~" && !value.startsWith("-/"))
      out.push({ line: n, level: "error", text: "WorkingDirectory= must be an absolute path." })
    if ((key === "WantedBy" || key === "RequiredBy") && value && value.split(/\s+/).some((t) => !TARGET.test(t)))
      out.push({ line: n, level: "error", text: `${key}=${value}: name the full unit, e.g. multi-user.target.` })
    if (key === "User" && value === "root") out.push({ line: n, level: "warning", text: "User=root: run services as a dedicated unprivileged user unless root is truly needed." })
  })
  if (!seen.has("Service")) out.push({ line: 1, level: "error", text: "No [Service] section: a .service unit needs one with ExecStart=." })
  else if (!values["Service.ExecStart"] && values["Service.Type"] !== "oneshot")
    out.push({ line: seen.get("Service")!, level: "error", text: "[Service] has no ExecStart=, so there is nothing to run." })
  if (!seen.has("Install")) out.push({ line: 1, level: "warning", text: "No [Install] section: `systemctl enable` will have nothing to hook the unit into (fine only if another unit pulls it in)." })
  if (values["Service.Restart"] && !values["Service.RestartSec"])
    out.push({ line: seen.get("Service") ?? 1, level: "warning", text: "Restart= without RestartSec= restarts after the default 100 ms; a short pause avoids hammering a failing dependency." })
  return out.sort((a, b) => a.line - b.line)
}

