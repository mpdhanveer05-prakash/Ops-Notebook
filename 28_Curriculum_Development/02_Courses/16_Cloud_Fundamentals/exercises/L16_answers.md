# C16-L16 Cloud identity and access management concepts: knowledge check answers

1. **(b) Authorisation: policies do not allow the action.** The message names the principal, so the platform authenticated the caller; what failed is the decision that follows. A wrong password (a) or an expired token would be reported as an authentication failure, before any policy is read. (c) and (d) would show connection or certificate errors, not a statement about being "not authorised".

2. **(c) Deny, because an explicit deny beats any allow.** The identity Allow for `storage:*` matches, but the resource policy's explicit Deny for `storage:DeleteObject*` also matches, and rule 3 says a matching Deny always wins. Specificity does not matter between an Allow and a Deny, and "the account owner always wins" is not a rule of the evaluation logic. This is exactly lab request 11 (the immutable backup bucket).

3. **Identity-based versus resource-based.** An identity-based policy is attached to a principal, group or role and says what that identity may do. A resource-based policy is attached to the resource and says who may use it. The resource-based policy fits best when the rule is a property of the resource, for example "nobody may delete objects in the backup bucket" (immutability), or "this partner identity may read this one bucket prefix", where creating a Brewbase identity for the partner would be the wrong shape. Any of those two Brewbase examples earns full marks.

4. **MFA condition on a pipeline.** A pipeline cannot answer an MFA prompt, so the `mfa: true` condition is never satisfied, no statement allows the deploy, and the result is an implicit deny (a good tool reports a near miss on the condition). Removing the condition would let any caller with the role deploy without a second factor. Better designs: allow the pipeline role the deploy under a different condition that fits automation, such as a source-network condition on the CI runners or a federated identity claim for the specific repository and branch, and keep the MFA condition for humans. (Which conditions a provider supports for federated identities differs; check current documentation.)

5. **Guardrail versus own allow.** The delete is denied. The guardrail's Deny matches `db:Delete*` and the principal has no break-glass tag, so the explicit deny wins over the developer's own Allow (rule 3, and the guardrail sits above the account). The developer's `dev-delete-db` statement should be removed anyway: it grants something that is never meant to be used, and it would become dangerous if the guardrail were ever relaxed or the break-glass tag were handed out too freely.

6. **A narrow statement for log-shipper.**
   ```json
   {"sid": "logs-put", "effect": "Allow", "actions": ["storage:PutObject"], "resources": ["bucket/brewbase-logs/*"]}
   ```
   One action, one resource prefix, no wildcard in the action. Acceptable variants write the resource as `bucket/brewbase-logs/*` or a longer prefix. A statement with `storage:*`, or with resource `*`, is not least privilege.

7. **Temporary credentials.** Two properties from this list earn credit: they expire on their own, so a leaked copy has a short useful life; they are issued on demand to an authenticated principal, so no secret has to be stored in files, images or repositories; each issue can be logged and scoped to one task or session; they can be revoked by changing the trust or the role. Federation adds the ability to accept proof from an external identity provider (SAML or OIDC), such as the company sign-on system or the CI system, so that people and pipelines need no separate cloud credentials at all.

8. **ABAC.** Benefit: one statement covers many resources and new resources are covered automatically when tagged, which reduces policy sprawl. New risk: tags become security controls, so anyone who can edit tags on a resource or on their own identity can grant themselves access. Control to demand: restrict who may set or change the tag (including a Deny on tag changes for most principals), and monitor tag changes in the audit log. A complete answer names the risk and the control.
