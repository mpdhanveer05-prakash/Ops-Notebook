# C07-L11 Remove the secrets from the nightly job: reference solution and marking notes

`labs/LAB11_Remove_The_Token_From_The_Report_Script/solution.ps1` writes the fixed script. The reference `Get-BrewToken` is in knowledge-check answer 7. The scanner function:

```powershell
function Test-BrewSecretLeak {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    $patterns = 'brew-[A-Za-z0-9]+(-[A-Za-z0-9]+){2,}',
                '(?i)(password|token|secret|apikey)\s*=\s*[''"][^''"]{8,}[''"]'
    $n = 0
    foreach ($line in Get-Content -LiteralPath $Path) {
        $n++
        foreach ($p in $patterns) {
            foreach ($m in [regex]::Matches($line, $p)) { [pscustomobject]@{ Line = $n; Match = $m.Value } }
        }
    }
}
```

Run on Windows PowerShell 5.1 against a one-line copy of the starting script it returned two hits (the bare token and the `token = '...'` assignment, both on line 1) and zero hits for `$token = Get-BrewToken`.

## Marking notes

| Criterion | Evidence | Common partial credit |
|---|---|---|
| No literal secret | `check.ps1` scanner PASS | Token moved into a second variable or a here-string: fail |
| Environment path works, no leak | `check.ps1` PASS lines 3 and 4 | Prints the token for debugging: fail |
| Clear failure | `No token` message | Silent success with an empty token: fail |
| Scanner function | Hit on starting script, none on fixed | Only one pattern: partial |
| NOTES.md | All four points, 120 words | Says "SecureString is secure": send back to lesson section 4.2 |

Model NOTES points: the scheduled task uses a SecretStore vault owned by the dedicated task account (or `Export-Clixml` as that account), because nobody is present to type a password; CI uses a masked pipeline secret or OIDC so the repository never holds the value; `Authentication None` means any process running as that account can read the store, so the account must be low-privilege and the token narrow; the old token was readable by everyone with access to the file and repository, so it must be revoked and reissued, and history cleaned only after that.
