# Azure landing zone

A small, secure Azure foundation built with Terraform and deployed by GitHub Actions with no stored credentials.

It creates a hub-and-spoke network, a Key Vault that is only reachable over a private endpoint, central logging, and Azure Policy guardrails.

```mermaid
flowchart LR
  subgraph GitHub
    PR[Pull request] --> Checks[fmt, validate, test, Checkov]
    Checks --> Plan[Plan]
    Main[Merge to main] --> Approve{Approval}
    Approve --> Apply[Apply]
  end

  Plan -- OIDC, read-only --> RG
  Apply -- OIDC, one resource group --> RG

  subgraph RG[rg-lz-dev]
    Hub[Hub VNet] <--> App[App spoke]
    Hub <--> Data[Data spoke]
    Hub --- PE[Private endpoint] --- KV[Key Vault]
    KV -- audit logs --> Log[Log Analytics]
  end
```

## Layout

| Path | Purpose |
| --- | --- |
| `bootstrap/` | Run once by hand: state storage, pipeline identities, role assignments |
| `live/` | The landing zone, with one `.tfvars` file per environment |
| `modules/` | `network`, `key-vault`, `policy` |
| `live/tests/` | `terraform test` suite, using a mocked provider |

## Design decisions

**No stored credentials.** GitHub exchanges a short-lived OIDC token for Azure access.

**Separate plan and apply identities.** Pull requests use an identity that can only read. The apply identity is trusted only from an approval-gated GitHub environment, and its rights stop at one resource group.

**Bootstrap stays outside the pipeline.** The pipeline cannot edit its own permissions, so a bad merge can't escalate access.

**Repository IDs in the OIDC trust.** Azure trusts GitHub's immutable subject format, so someone who re-registers a deleted repo or account name does not inherit access.

**Public logs are treated as public.** Plan output has subscription, tenant, and principal IDs removed before it is printed.

## Tradeoffs

- **Apply runs a fresh plan.** Saved plan files can contain sensitive values, and artifacts on a public repo can be downloaded. The cost is that changes between approval and apply would not have been reviewed.
- **State storage has a public endpoint.** GitHub-hosted runners have no fixed IPs. Shared keys are disabled, so access needs an Entra role. A private endpoint with self-hosted runners would be the production answer.
- **No Azure Firewall, Bastion, or VPN gateway.** They cost too much for a lab. Spokes have no default internet egress.
- **The tag policy only reports.** Azure creates some child resources without tags, and denying those would break deployments.

## Deploy it

Needs an Azure subscription where you are Owner, plus `az`, `gh`, `jq`, and Terraform 1.11 or later. On macOS, install Terraform with `brew install hashicorp/tap/terraform`, since the default Homebrew formula is an old release.

1. Sign in

```bash
az login
gh auth login
export ARM_SUBSCRIPTION_ID="$(az account show --query id --output tsv)"
```

2. Create the GitHub repo without pushing yet

```bash
git init -b main
gh repo create azure-landing-zone --public --source=.
```

3. Look up the OIDC subject prefix

```bash
export TF_VAR_github_subject_prefix="$(gh api \
  'repos/{owner}/{repo}/actions/oidc/customization/sub' --jq .sub_claim_prefix)"
echo "$TF_VAR_github_subject_prefix"
```

4. Create state storage and identities

```bash
terraform -chdir=bootstrap init
terraform -chdir=bootstrap apply
```

5. Record provider checksums for macOS and the Linux runners

```bash
for dir in bootstrap live; do
  terraform -chdir="$dir" providers lock -platform=darwin_arm64 -platform=linux_amd64
done
```

6. Check everything locally

```bash
terraform fmt -recursive
terraform -chdir=live init -backend=false
terraform -chdir=live validate
terraform -chdir=live test
```

7. Configure GitHub, then push

```bash
bash scripts/configure-github.sh
git add .
git commit -m "Add Azure landing zone"
git push -u origin main
bash scripts/protect-main.sh
```

The push starts a deployment that waits for approval in the Actions tab.

Bootstrap state stays on your machine and is ignored by git. Keep it, because you need it to change or remove the bootstrap resources.

## Check that the vault is private

```bash
az keyvault secret list --vault-name "$(az keyvault list \
  --resource-group rg-lz-dev --query '[0].name' --output tsv)"
```

From outside the network this should be refused.

## Remove it

```bash
terraform -chdir=live init -reconfigure \
  -backend-config="storage_account_name=$(terraform -chdir=bootstrap output -raw state_storage_account)" \
  -backend-config="container_name=tfstate-dev"
terraform -chdir=live destroy -var-file=env/dev.tfvars
```

Then run `terraform -chdir=bootstrap destroy` to remove the state storage and identities as well.

