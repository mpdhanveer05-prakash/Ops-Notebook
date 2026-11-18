# C07-L11 Credentials and secrets: knowledge check answers

1. **c) The type name `System.Security.SecureString`.** `Format-List` (and the default display of a `PSCredential`) shows only the type of the `Password` property, never the content. (a) would defeat the purpose; (b) the object is a protected in-memory type, not an encrypted string; (d) the call is legal with `-Force`.

2. **b.** DPAPI derives the key from the user's logon credentials on that machine. The file imports for the same user on the same machine only. The user name is stored in clear text, which is why (c) can look plausible, but the password part cannot be decrypted. Credit mentioning the "Key not valid for use in specified state" style error.

3. `SecureString` stops the value being *printed* or accidentally logged, but the same session can convert it back to text with one call, so it protects against shoulder-surfing and careless output, not against code running as you. Expression: `$cred.GetNetworkCredential().Password`. Credit also noting that on Linux and macOS it is only obfuscated.

4. Most likely cause: SecretStore's default `Authentication` is `Password`, so in the task context `Get-Secret` waits for a vault password nobody can type (the console test worked because you were present or the vault was already unlocked). Fixes: (a) `Set-SecretStoreConfiguration -Authentication None -Interaction None` for the task account: unattended, but any process running as that account can read the store, so use a dedicated low-privilege account and a narrow token. (b) Supply the token from outside the store (an environment variable set by the task definition or the pipeline): no vault needed, but the variable must itself be stored and protected by the scheduler or pipeline. Also acceptable: a vault extension with identity-based access (for example a cloud vault).

5. The log will contain the token inside the JSON, because the `Authorization` header holds `Bearer <token>`. Masking replaces only an exact match of the stored value. If the value is transformed (Base64, URL-encoded, split across lines, or embedded in a longer string the platform does not recognise as a match) it can appear unmasked. The fix is to not print headers, and if you must, redact the header before logging.

6. (a) SecretStore vault or `Get-Credential` (a human can type the password). (b) A pipeline secret injected as an environment variable, or OIDC federation for short-lived tokens. (c) A managed identity with access to Key Vault: no stored secret. (d) A SecretStore vault configured for the task's own account, or `Export-Clixml` run as that account on Windows (accepting that it is tied to the user and machine).

7. Model answer:

   ```powershell
   function Get-BrewToken {
       [CmdletBinding()]
       param([string]$Name = 'BrewOpsToken')
       if ($env:BREWOPS_TOKEN) { return $env:BREWOPS_TOKEN }
       if (Get-Command Get-Secret -ErrorAction SilentlyContinue) {
           $s = Get-Secret -Name $Name -AsPlainText -ErrorAction SilentlyContinue
           if ($s) { return $s }
       }
       throw 'No token: set BREWOPS_TOKEN or store BrewOpsToken in a SecretManagement vault.'
   }
   ```

   Marking: environment first, existence check for `Get-Secret`, `throw` at the end, no `Read-Host`.

8. Order: (1) **rotate/revoke** the token and issue a new one; (2) check the API access logs for use of the old token; (3) remove the literal from the file and add a scanner; (4) decide whether to rewrite history (and tell everyone who has clones) or accept a dead, rotated token in history. Proof command: `git log -S"<the token text>" --oneline` (optionally `--all`, or `-- <file>`). Credit "rotate first" as the key point.
