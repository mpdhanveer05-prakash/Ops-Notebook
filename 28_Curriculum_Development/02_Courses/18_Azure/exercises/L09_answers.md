---
lesson: C18-L09
type: answers
---

# L09 Answers — Load Balancer, Application Gateway and Front Door

**Q1.** The Brewbase web tier needs L4 load balancing, zone redundancy, and outbound SNAT. Which service?

Standard Load Balancer with a zone-redundant frontend IP and outbound rules. The Standard SKU supports zone-redundant frontends and outbound SNAT rules; the Basic SKU (retired) did not support zone redundancy.

**Q2.** What is the difference between an Application Gateway health probe and a Standard Load Balancer health probe?

Application Gateway health probes are HTTP/HTTPS; they check a specific URL path (e.g., `/readyz`) and expect a 200-399 response code. Standard Load Balancer health probes support HTTP, HTTPS, and TCP; for HTTP, they check for HTTP 200 response only. Application Gateway has more sophisticated probe configuration including custom headers and hostname.

**Q3.** A team needs global HTTP load balancing with WAF, SSL offload, and sub-second failover between regions. Which service?

Azure Front Door. Front Door is a global, anycast layer 7 service with WAF, SSL offload, and automatic failover based on health probes to backends. Traffic Manager is DNS-based and does not do SSL offload. Application Gateway is regional.

**Q4.** Why is the Basic Load Balancer SKU no longer recommended?

The Basic SKU does not support zone redundancy, outbound rules, or multiple frontends, and it is being retired (DEP-66). Standard SKU is required for production workloads that need HA and zone redundancy.
