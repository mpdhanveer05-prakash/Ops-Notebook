# C16-L02 Service models and the shared-responsibility line: knowledge check answers

1. **b) the customer.** Under IaaS the provider gives you a virtual machine; the operating system inside it is yours to patch. "Immutable" images (d) help you replace rather than patch, but someone still has to build the patched image.

2. **c) data classification and access policy.** The hypervisor and physical security are always the provider's; runtime updates depend on the model. Data, identity and access policy never move.

3. **CaaS versus FaaS.** CaaS deploys a **container image** (a packaged application with its dependencies) and scales the number of running container instances; the container usually runs as a long-lived process that serves many requests. FaaS deploys a **function** (code only, the provider supplies the runtime) and scales per event or invocation, often down to zero and with limits on execution time. CaaS suits ordinary services you can containerise; FaaS suits short, event-driven tasks.

4. **The backup incident.** The provider ran the backup mechanism and kept the data durable (as the product intended). Brewbase was responsible for configuring retention, protecting the backups from being deleted along with the instance (for example by copying to a separate account or enabling deletion protection, depending on the service) and for testing a restore. Brewbase also removed its own independent nightly dump, so it lost its only copy outside the instance's lifecycle. It should have kept an independent, protected copy and run a dated restore test.

5. **A reasonable placement for a team of two** (other answers are fine if justified):
   - `web`: CaaS or static hosting (PaaS); static files need no servers to patch.
   - `orders-api`: CaaS; stateless, scales out at 07:30.
   - `inventory-api`: CaaS; same reason.
   - `worker`: CaaS (long-running consumer) or FaaS if events are short and the queue integrates with the function service.
   - `postgres`: PaaS (managed database); the hardest component to patch, back up and fail over by hand.
   - `cache`: PaaS (managed cache); disposable state, small effort.
   - `queue`: PaaS (a managed queue; check the equivalent for RabbitMQ at the chosen provider) or run RabbitMQ on a VM with a plan to patch it.

6. **Two reasons for a plain VM.** Any two of: a database extension or version the managed service does not offer; an operating-system-level setting or custom software on the same host; a licence tied to a specific host; a fixed, predictable workload that is cheaper per hour on a VM; team expertise and a wish to avoid provider-specific features (portability); a requirement for a configuration the managed service limits (connection count, parameters).

7. **Output when `postgres,B` secures_access is `provider`:**
   ```text
   problems: ['postgres/B: access policy can never be provider-only']
   ```
   The rule is correct because the provider cannot know who in your company should read the data; identities and permissions on your instance are your decision. Provider staff access to the underlying host is a separate matter, covered by the provider's own controls.

8. **Operational tasks that remain with serverless.** Any three of: function code quality and dependency updates; the function's permissions (least privilege); timeouts, retries and idempotency; monitoring, logging and alerting; cost per invocation and runaway invocations; data stores and their backups; configuration and secrets; cold-start latency and concurrency limits.
