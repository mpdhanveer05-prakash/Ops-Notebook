# C07-L19 Execution policy, signing and PowerShell security: knowledge check answers

1. **b) `AllSigned`.** `MachinePolicy` (Group Policy) is evaluated first and wins over every other scope. `CurrentUser = RemoteSigned` is ignored. This is why a user cannot weaken a policy that the organisation enforces.

2. **Not a boundary.** The policy only governs script *files* that the host is about to start, and the user controls the host. Ways around it: paste or type the script text into the console or pipe it to `Invoke-Expression`; run `powershell -ExecutionPolicy Bypass -File x.ps1` (a command-line switch at `Process` scope, which beats `CurrentUser` and `LocalMachine`); read the file and run its text as a command. Only a Group Policy setting resists the switch, and even then it stops accidents rather than a determined user. Application control is the real boundary.

3. **HashMismatch.** The file's content (above the signature block) no longer matches the hash that was signed, so it was edited after signing. Next step: find out *what* changed (compare with the repository version), review it, and re-sign only if the change is legitimate and approved. Making the change in the repository and letting the release process sign is better than editing on the server.

4. **Mark of the Web.** The file has `Zone.Identifier` (zone 3 normally means "from the Internet"), so `RemoteSigned` treats it as remote and requires a valid signature from a trusted publisher; unsigned, it is blocked. Before `Unblock-File` you must **read the file** (and know where it came from): unblocking says "I trust this" and removes the protection.

5. **Untrusted root.** On your laptop the self-signed certificate is trusted because you put it in your own store; the server has never been told to trust it, so the chain ends in an unknown root. Legitimate fixes: (a) sign with a certificate issued by an enterprise or public CA whose root the server already trusts; (b) have an administrator deploy your root and publisher certificate to the server's `Root` and `TrustedPublisher` stores by Group Policy. Not legitimate: setting `Bypass`, or disabling the check.

6. **Constrained Language Mode.** The server now enforces an application control policy (App Control for Business or AppLocker), and a script it does not trust runs in `ConstrainedLanguage`, where `Add-Type` and arbitrary .NET object creation are not allowed. Check with `$ExecutionContext.SessionState.LanguageMode`. Fix the script to use cmdlets instead of raw .NET, or have it signed by a publisher the policy trusts. Do not ask for the policy to be removed.

7. **4104 vs 4103.** Event 4104 holds the *text of the script block* PowerShell compiled; event 4103 holds *pipeline execution details* (command names and bound parameter values) for the modules you chose to log. Script block logging records what PowerShell compiled, which is *after* decoding, so an encoded or obfuscated command is logged as its readable code.

8. **Commands.**
   ```powershell
   Get-ExecutionPolicy -List                              # (a) each scope; first defined wins. Get-ExecutionPolicy alone shows the effective one
   Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser   # (b)
   Get-Item .\file.ps1 -Stream *                          # (c) look for Zone.Identifier
   Get-AuthenticodeSignature .\file.ps1 | Format-List Status, StatusMessage   # (d)
   ```

9. **Classification.** Execution policy: a **safety feature** (stops accidents; the user can override at lower scopes). Application control: a **security boundary** (enforced by the OS). Transcription: a **detection control** (records after the fact; it prevents nothing). AMSI: a **detection/prevention hook** for antimalware: it lets the installed product block content that it recognises, and it depends on that product; it is not a boundary you can rely on alone.

10. **Expired certificate.** At signing time the scripts should have been signed with `-TimestampServer`, so the signature proves it was made while the certificate was valid and remains valid after expiry. Now: obtain a new certificate (renew), re-sign the scripts from the repository with a timestamp, distribute the new publisher certificate if needed, and add the expiry date to a calendar or a monitoring check. Do not set `Bypass` while waiting.
