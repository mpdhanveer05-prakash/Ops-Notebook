# C01-L03 Practical assignment: reference solution

Open only after you have a complete answer of your own. Dates are those in the lesson's section 4.10 (checked 2026-11-12).

**1 and 2. Verdicts and groups (today: 12 November 2026)**

| Machine | OS | Support ends (ended) | Supported today? | Group | Reason |
|---|---|---|---|---|---|
| HQ-PC-03 | Windows 10 Pro 22H2 | 14 Oct 2025 | No | **Urgent** | Over a year without regular security updates |
| HQ-LAP-07 | Windows 11 Pro 24H2 | 13 Oct 2026 | No | **Urgent** | Home/Pro 24H2 ended a month ago; Windows 11 itself is fine, this version is not |
| CLOUD-API-1 | Ubuntu 22.04 LTS | May 2027 | Yes | **Plan this year** | About 6 months left; a production server needs a tested upgrade, so start now |
| HQ-LAP-12 | Windows 11 Pro 25H2 | 12 Oct 2027 | Yes | **Plan this year** | 11 months left; normally fixed by installing the next feature update |
| CLOUD-API-2 | Ubuntu 24.04 LTS | May 2029 | Yes | **Fine for now** | Two and a half years of standard support |
| COLO-DC-1 | Windows Server | 2034 | Yes | **Fine for now** | Eight years left |
| SHOP-TILL-04 | Android | Per vendor | Yes, while updates arrive | **Fine for now (verify)** | Monthly updates are evidence of support; ask the vendor for the published end date and record it |

**3. Change plan for the most urgent machine (HQ-PC-03, example)**
- **Action:** check whether the PC meets Windows 11's hardware requirements (PC Health Check, or Settings → Windows Update). If yes, upgrade it to Windows 11 25H2 (or 26H2) during a quiet period after a backup of local files; if not, replace it, since reception PCs are cheap compared with a breach.
- **Risk until then:** known Windows 10 vulnerabilities stay unpatched; malware arriving through a web page or USB stick could take over the PC and use it to reach other machines on the office network.
- **Interim risk reduction:** enrol the PC in Extended Security Updates if the cost is acceptable, or at least make sure the browser and antivirus are current, remove local admin rights, block USB storage, and restrict the PC to the guest or reception network segment.
- **Success check:** `winver` shows Windows 11 with a supported version, and Settings → Windows Update → Update history shows the next monthly update installed.

(HQ-LAP-07 is an equally valid choice: the action is to install the 25H2 feature update from Windows Update, and the success check is `winver` showing version 25H2 or later.)

**4. Manager explanation (example)**
> The kernel is the core of an operating system: the part that controls the hardware and decides what every program is allowed to do. When the maker stops publishing security updates, newly discovered holes in that core are never fixed, and criminals share tools that use them. An old PC that "works fine" can therefore be the easiest way into our network, and from there to customer and payment data. Our reception PC on Windows 10 is in that position today, so we should upgrade or replace it this month.

**5. Own computer.** Depends on the learner. Example: "Windows 11 Pro 25H2, build 26200.9711 (`winver`); updates until 12 Oct 2027 (Microsoft release information page); group: plan this year." On macOS: version and build from About This Mac; "Apple publishes no end date; Software Update still offers updates on (date)".

**Marking notes**
- The common mistake is marking HQ-LAP-07 as supported because "Windows 11 is supported". Treat it as a key error: the lesson's point is that the version decides.
- Accept HQ-PC-03 in "urgent but mitigated" if the learner explicitly assumes ESU enrolment; it is still outside regular support.
- Accept "plan this year" or "fine for now" for the till if the reasoning asks the vendor for a date.
- The manager text fails the criterion if it uses "kernel", "patch" or "vulnerability" without explaining them.
