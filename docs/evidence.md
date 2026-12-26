# Evidence

Local runs, recorded on 2026-12-26. Tools: OpenTofu 1.13.13, AWS provider 6.75.0, Checkov 3.4.15. AWS was mocked: nothing was applied to an account.

## Plan-level tests (EK-01 to EK-10)

```
$ cd modules/eks && tofu test
  run "private_endpoint_by_default"... pass
  run "secrets_encrypted_with_rotating_key"... pass
  run "all_control_plane_logs_enabled"... pass
  run "no_implicit_admin"... pass
  run "admin_roles_become_access_entries"... pass
  run "nodes_require_imdsv2_and_block_pod_access"... pass
  run "cni_policy_not_on_node_role"... pass
  run "network_policy_enforced"... pass
  run "rejects_open_public_endpoint"... pass
  run "public_endpoint_needs_cidrs"... pass
  run "public_endpoint_with_cidrs_is_allowed"... pass
  run "rejects_single_subnet"... pass
Success! 12 passed, 0 failed.
```

## The tests fail when a control is removed

IMDSv2 changed from `required` to `optional` in `nodes.tf`:

```
  run "nodes_require_imdsv2_and_block_pod_access"... fail
Failure! 11 passed, 1 failed.
```

Implicit admin turned on in `main.tf`:

```
  run "no_implicit_admin"... fail
Failure! 11 passed, 1 failed.
```

Both changes were reverted after the run.

## Checkov

```
$ checkov -d . --framework terraform --compact --quiet --skip-path tests
Passed checks: 111, Failed checks: 0, Skipped checks: 7
```

The seven skips are documented next to the code: three KMS key policy checks in each of the two key policies, and the EKS version check (`CKV_AWS_339`), whose list of versions in Checkov 3.4.15 ends at 1.35.

## Validate

```
$ cd examples/complete && tofu validate
Success! The configuration is valid.
```
