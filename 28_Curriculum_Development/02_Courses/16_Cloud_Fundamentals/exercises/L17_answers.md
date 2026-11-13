# C16-L17 Securing a cloud workload: knowledge check answers

1. **(b) Metadata v1 and a role with a wildcard policy.** An SSRF bug lets an attacker make the application send a request to the metadata address. Version-1 style metadata answers a plain GET, so the role's temporary credentials come back in the response, and a wildcard policy means those credentials can do anything. (a) removes the easy theft and limits the damage, (c) and (d) are good controls but unrelated to this attack chain.

2. **(c) The data key wrapped by the master key.** The ciphertext and the wrapped data key are stored together. The plaintext data key must be discarded (a is wrong), and the master key stays inside the KMS (b is wrong). A hash of the master key (d) is not part of the pattern.

3. **Master key rotation.** With envelope encryption, the master key only encrypts small data keys, so rotation means re-wrapping those keys, which is quick and does not touch the bulk data. If the master key encrypted all data directly, rotation would require decrypting and re-encrypting every object, which for terabytes is slow, costly and risky. (Some providers rotate master key material automatically and keep old versions to decrypt old wrapped keys; the principle is the same.)

4. **Ranking.** (1) Public access is the highest impact: anyone on the internet can download the data, with no skill needed. Fix: make the bucket private, block public access, grant access to named identities. (2) Missing encryption at rest: serious because a copied or shared object is immediately readable, and it also affects what happens if access control fails later. Fix: customer-managed key or envelope encryption of the dumps. (3) No data-plane logging: it does not expose data but removes the ability to see who read it. Fix: enable object access logging to a protected bucket. Fully correct rankings that put public access first with a reason earn full marks; some reviewers argue unencrypted is equal to public in practice, which is acceptable if justified.

5. **Removed in the next commit.** It is not fixed. The password remains in the Git history and in every clone, fork and CI cache. Steps: (1) treat the password as compromised and **rotate** it now (new value, update the application via the secrets manager, revoke the old one); (2) check the audit and database logs for use of the old password; (3) move the setting out of the repository, loading it from a secrets manager at runtime; (4) add a pre-commit or CI secret scanner; (5) rewrite history only if policy requires it, knowing that rotation, not history rewriting, is what removes the risk.

6. **Commands.**
   ```bash
   openssl enc -aes-256-cbc -pbkdf2 -in report.csv -out report.csv.enc -pass file:data.key
   openssl enc -aes-256-cbc -pbkdf2 -in data.key -out data.key.enc -pass file:master.key
   ```
   In a real design the master key lives inside the KMS and is never a file; the plaintext data key exists only in memory or in a short-lived temporary file and is erased after use; the wrapped data key `data.key.enc` is stored next to `report.csv.enc`. (The lab's `openssl enc` model has no integrity protection; production uses authenticated encryption.)

7. **Control plane versus data plane.** Control-plane logs record management API calls (create, change, delete, attach policy, use a key). Example question: who made the backup bucket public, and from where? Data-plane logs record access to the data itself (object reads, queries, requests). Example question: which identity downloaded the file `2026-11-12.dump`, and how many times?

8. **Green checklist, open port.** A checklist records whether a control exists (for example "network security is documented") at a point in time, often through samples and policies, while the port is a state of the live system. Both can be true when the checklist is about the process, the evidence is old, or the item was met in one environment only. Change: continuously scan the configuration (CSPM, policy-as-code), turn the findings into tickets with owners, and make the compliance evidence come from those automated checks instead of from screenshots and documents.
