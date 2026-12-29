$ErrorActionPreference = "Stop"

# 1. Disarm GitOps first - selfHeal would recreate anything we delete
kubectl delete application --all -n argocd --ignore-not-found
kubectl delete namespace monitoring --ignore-not-found --timeout=180s

# 2. Ingress -> ALB, then wait until the ALB is really gone
kubectl delete ingress --all --all-namespaces --ignore-not-found

$vpcId = terraform -chdir=ephemeral output -raw vpc_id
for ($i = 0; $i -lt ___; $i++) {
    $albs = aws elbv2 describe-load-balancers --region ap-southeast-1 --query "LoadBalancers[?VpcId=='$vpcId'].LoadBalancerName" --output text
    if ($LASTEXITCODE -ne 0) { throw "Could not check the load balancers" }
    if (-not $albs) { break }
    Write-Host "Waiting for $albs to be deleted..." -ForegroundColor Cyan
    Start-Sleep -Seconds 10
}
if ($albs) { throw "Still there after 5 minutes: $albs" }

# 3. Karpenter nodes
kubectl delete nodepool --all --ignore-not-found
kubectl delete nodeclaim --all --ignore-not-found --timeout=300s

# 4. Terraform-managed infrastructure
Set-Location .\ephemeral
terraform destroy -auto-approve
if ($LASTEXITCODE -ne 0) { throw "terraform destroy failed" }
Set-Location ..


# 5. Check that nothing was left behind
. .\scripts\verify-clean.ps1