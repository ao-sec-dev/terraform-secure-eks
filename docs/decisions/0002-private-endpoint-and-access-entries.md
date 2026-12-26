# 0002. Private API endpoint and access entries, no implicit admin

Status: accepted

## Context

Two common EKS defaults widen access more than needed: a public API endpoint open to `0.0.0.0/0`, and cluster-admin for whoever ran the create call, managed in the `aws-auth` ConfigMap.

## Options considered

1. **Public endpoint with an allowlist.** Easy access from laptops. The API is still exposed on the internet.
2. **Private endpoint only.** The API is reachable from the VPC, a VPN or a peered network.
3. **`aws-auth` ConfigMap for access.** Deprecated path; edits are not audited in IAM, and a bad edit can lock everyone out.
4. **Access entries with `authentication_mode = "API"`.** Access is an AWS resource, managed in code and visible in CloudTrail.

## Decision

Private endpoint by default (option 2). A public endpoint can be turned on only with a CIDR list, and `0.0.0.0/0` is rejected by a variable validation. Access uses access entries only (option 4), with `bootstrap_cluster_creator_admin_permissions = false`. Admin roles are passed in `cluster_admin_role_arns`.

## Consequences

- `kubectl` must run from inside the VPC: a bastion, a VPN, or an SSM session. The README says so.
- If `cluster_admin_role_arns` is empty, nobody can use the Kubernetes API until an access entry is added. This is deliberate.
