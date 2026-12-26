# 0001. Use OpenTofu, and keep the code compatible with Terraform

Status: accepted

## Context

The portfolio uses open source tools only. Terraform 1.6 and later are released under the Business Source License, which is not an open source license. OpenTofu is the Linux Foundation fork under MPL-2.0, and it reads the same HCL and uses the same AWS provider.

## Options considered

1. **Terraform.** The best-known name. Not open source since 1.6.
2. **OpenTofu, using OpenTofu-only features** (state encryption, provider iteration). Ties the module to one tool.
3. **OpenTofu in CI and docs, with no OpenTofu-only features in the code.**

## Decision

Option 3. CI runs OpenTofu 1.13. The module uses only features that both tools support: `required_version >= 1.8.0`, `tofu test` / `terraform test` with `mock_provider`, `validation` and `precondition` blocks.

## Consequences

- Teams on Terraform can use the module unchanged. CI does not prove this; it runs OpenTofu only.
- The lock file in `examples/complete/` records providers from `registry.opentofu.org`. A Terraform user regenerates it with `terraform init`.
