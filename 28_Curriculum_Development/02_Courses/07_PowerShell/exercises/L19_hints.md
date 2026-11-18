# C07-L19 Execution policy, signing and PowerShell security: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: getting the facts without running the files</summary>

`Get-ChildItem -LiteralPath $Path -Recurse -File | Where-Object { $_.Extension -in '.ps1','.psm1','.psd1' }` lists the files. For each, `Get-AuthenticodeSignature -LiteralPath $f.FullName` gives `.Status` and `.StatusMessage`. Never execute or dot-source the files: an audit must be safe to run on code you do not trust.
</details>

<details>
<summary>Hint 2: the Mark of the Web</summary>

`Get-Item -LiteralPath $f.FullName -Stream *` lists the streams. The Mark of the Web is the stream named `Zone.Identifier`. `[bool](... | Where-Object Stream -eq 'Zone.Identifier')` gives a boolean. Streams exist only on NTFS; on other file systems the list contains only `:$DATA`.
</details>

<details>
<summary>Hint 3: which statuses mean what</summary>

`Valid` means intact and trusted. `HashMismatch` means edited after signing. `NotSigned` means no usable signature block. `UnknownError` together with a signer certificate and the message about an untrusted root means the signature is intact but the chain is not trusted on this machine. Under `AllSigned` only `Valid` is allowed.
</details>

<details>
<summary>Hint 4: the RemoteSigned rule</summary>

Allowed when the signature is `Valid`. Also allowed when the file is **unsigned and has no Mark of the Web** (a local file). Everything else is blocked: unsigned with the mark, a broken hash, or an untrusted signer. A `switch` on `.Status` for the `Reason` text keeps the code readable.
</details>

<details>
<summary>Hint 5: exit code and the note</summary>

With `-FailOnBlocked`, after emitting the objects, `exit 1` if any object has `AllSigned -eq 'Blocked'`. For the note: the audit predicts; it does not run PowerShell's own checks, and it cannot see Group Policy that overrides the policy, application control, AMSI or whether the certificate is revoked.
</details>
