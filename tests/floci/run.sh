#!/usr/bin/env bash
# Applies examples/complete to Floci (a local AWS emulator), reads the result
# back through the AWS API, checks kubectl access, checks that a second plan
# is empty, and destroys everything.
#
# Floci runs the EKS control plane as a k3s container. It stores most EKS,
# EC2, IAM, KMS and CloudWatch Logs settings as AWS would, but it does not
# enforce them. See docs/criteria.md for what this run proves and what it does not.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="${ROOT}/.local-floci"
FLOCI_IMAGE="${FLOCI_IMAGE:-floci/floci:2.7.0}"
CONTAINER="${FLOCI_CONTAINER:-floci-terraform-secure-eks}"
CLUSTER="secure-eks-demo"
ADMIN_ROLE="arn:aws:iam::000000000000:role/platform-admin"

export AWS_ENDPOINT_URL="http://localhost:4566"
export AWS_DEFAULT_REGION="us-east-1"
export AWS_ACCESS_KEY_ID="test"
export AWS_SECRET_ACCESS_KEY="test"
export KUBECONFIG="${WORK}/kubeconfig"

failures=0
pass() { printf 'PASS: %s\n' "$*"; }
fail_check() { printf 'FAIL: %s\n' "$*" >&2; failures=$((failures + 1)); }
check() {
  local description="$1" expected="$2" actual="$3"
  if [ "$actual" = "$expected" ]; then pass "$description"; else fail_check "${description}: expected '${expected}', got '${actual}'"; fi
}

for tool in docker tofu aws kubectl python3; do
  command -v "$tool" >/dev/null || { echo "missing tool: $tool" >&2; exit 1; }
done

cleanup() {
  if [ -d "${WORK}/examples/complete" ]; then
    if (cd "${WORK}/examples/complete" && tofu destroy -auto-approve -input=false -no-color "${TF_VARS[@]}" >"${WORK}/destroy.log" 2>&1); then
      echo "destroyed every resource"
    else
      echo "destroy failed, see ${WORK}/destroy.log" >&2
    fi
  fi
  docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
  # Floci starts an ECR registry sidecar on its own; remove it too.
  docker rm -f floci-aws-ecr-registry >/dev/null 2>&1 || true
  docker volume rm floci-aws-ecr-registry-data >/dev/null 2>&1 || true
}

# 1. Floci, with the Docker socket so it can start the k3s control plane.
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
docker run -d --name "$CONTAINER" -p 127.0.0.1:4566:4566 \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -e FLOCI_SERVICES_UI_ENABLED=false \
  "$FLOCI_IMAGE" >/dev/null
for _ in $(seq 1 60); do
  curl -fs "${AWS_ENDPOINT_URL}/_floci/health" >/dev/null 2>&1 && break
  sleep 1
done

# 2. A scratch copy of the module and the example, with the Floci provider override.
mkdir -p "$WORK"
chmod 700 "$WORK"
cp -R "${ROOT}/modules" "${ROOT}/examples" "$WORK/"
find "$WORK" -name .terraform -type d -prune -exec rm -r {} +
cp "${ROOT}/tests/floci/floci_override.tf" "${WORK}/examples/complete/"

aws iam create-role --role-name platform-admin --assume-role-policy-document \
  '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"AWS":"arn:aws:iam::000000000000:root"},"Action":"sts:AssumeRole"}]}' >/dev/null

# Floci starts with an empty account, so the Auto Scaling service-linked role
# does not exist yet.
TF_VARS=(-var "create_autoscaling_service_linked_role=true" -var "cluster_admin_role_arns=[\"${ADMIN_ROLE}\"]")
trap cleanup EXIT

cd "${WORK}/examples/complete"
tofu init -input=false -no-color >"${WORK}/init.log"
if tofu apply -auto-approve -input=false -no-color "${TF_VARS[@]}" >"${WORK}/apply.log" 2>&1; then
  pass "apply: $(grep -o 'Resources: [0-9]* added' "${WORK}/apply.log")"
else
  grep -A8 'Error:' "${WORK}/apply.log" >&2
  exit 1
fi

# 3. Read the configuration back through the AWS API.
q() { aws "$@" --output text; }
check "cluster is ACTIVE" "ACTIVE" "$(q eks describe-cluster --name "$CLUSTER" --query cluster.status)"
check "private endpoint on" "True" "$(q eks describe-cluster --name "$CLUSTER" --query cluster.resourcesVpcConfig.endpointPrivateAccess)"
check "public endpoint off" "False" "$(q eks describe-cluster --name "$CLUSTER" --query cluster.resourcesVpcConfig.endpointPublicAccess)"
check "Secrets encrypted with the module's KMS key" \
  "$(q kms describe-key --key-id "alias/${CLUSTER}-eks" --query KeyMetadata.Arn)" \
  "$(q eks describe-cluster --name "$CLUSTER" --query 'cluster.encryptionConfig[0].provider.keyArn')"
check "KMS key rotation on" "True" \
  "$(q kms get-key-rotation-status --key-id "$(q kms describe-key --key-id "alias/${CLUSTER}-eks" --query KeyMetadata.KeyId)" --query KeyRotationEnabled)"
check "five control plane log types" "5" \
  "$(aws eks describe-cluster --name "$CLUSTER" --query 'length(cluster.logging.clusterLogging[?enabled].types[])' --output text)"
check "log group kept 365 days" "365" "$(q logs describe-log-groups --log-group-name-prefix "/aws/eks/${CLUSTER}" --query 'logGroups[0].retentionInDays')"
check "authentication mode API" "API" "$(q eks describe-cluster --name "$CLUSTER" --query cluster.accessConfig.authenticationMode)"
check "no admin for the creator" "False" "$(q eks describe-cluster --name "$CLUSTER" --query cluster.accessConfig.bootstrapClusterCreatorAdminPermissions)"
check "one access entry, for the admin role" "$ADMIN_ROLE" "$(q eks list-access-entries --cluster-name "$CLUSTER" --query 'accessEntries[0]')"
lt_id="$(q eks describe-nodegroup --cluster-name "$CLUSTER" --nodegroup-name "${CLUSTER}-default" --query nodegroup.launchTemplate.id)"
lt_data() { q ec2 describe-launch-template-versions --launch-template-id "$lt_id" --query "LaunchTemplateVersions[0].LaunchTemplateData.$1"; }
check "IMDSv2 required" "required" "$(lt_data MetadataOptions.HttpTokens)"
check "IMDS hop limit 1" "1" "$(lt_data MetadataOptions.HttpPutResponseHopLimit)"
check "node volume encrypted" "True" "$(lt_data 'BlockDeviceMappings[0].Ebs.Encrypted')"
check "four managed add-ons" "4" "$(aws eks list-addons --cluster-name "$CLUSTER" --query 'length(addons)' --output text)"
check "VPC CNI enforces NetworkPolicy" "true" \
  "$(q eks describe-addon --cluster-name "$CLUSTER" --addon-name vpc-cni --query addon.configurationValues | python3 -c 'import json,sys; print(json.load(sys.stdin)["enableNetworkPolicy"])')"
check "VPC CNI uses Pod Identity for aws-node" "aws-node" \
  "$(q eks list-pod-identity-associations --cluster-name "$CLUSTER" --query 'associations[0].serviceAccount')"
check "node role has no CNI policy" "False" \
  "$(aws iam list-attached-role-policies --role-name "${CLUSTER}-eks-node" --query "contains(AttachedPolicies[].PolicyName, 'AmazonEKS_CNI_Policy')" --output text)"

# 4. kubectl as the admin role, through an EKS token.
creds="$(aws sts assume-role --role-arn "$ADMIN_ROLE" --role-session-name floci-test --query Credentials --output json)"
aws eks update-kubeconfig --name "$CLUSTER" --kubeconfig "$KUBECONFIG" >/dev/null
read -r key secret token < <(python3 -c 'import json,sys; c=json.load(sys.stdin); print(c["AccessKeyId"], c["SecretAccessKey"], c["SessionToken"])' <<<"$creds")
ready=""
for _ in $(seq 1 60); do
  nodes="$(AWS_ACCESS_KEY_ID="$key" AWS_SECRET_ACCESS_KEY="$secret" AWS_SESSION_TOKEN="$token" kubectl get nodes --no-headers 2>/dev/null || true)"
  if grep -q ' Ready ' <<<"$nodes"; then ready=yes; break; fi
  sleep 2
done
if [ -n "$ready" ]; then
  pass "kubectl as the admin role reaches the API and sees a Ready node"
else
  fail_check "kubectl as the admin role did not see a Ready node"
fi

# 5. A second plan must be empty: the configuration converges.
set +e
tofu plan -detailed-exitcode -input=false -no-color "${TF_VARS[@]}" >"${WORK}/plan.log" 2>&1
code=$?
set -e
check "second plan has no changes" "0" "$code"

[ "$failures" -eq 0 ] || { echo "${failures} check(s) failed" >&2; exit 1; }
pass "all Floci checks passed"
