# GitHub Enterprise Cloud with Data Residency (GHE.com) — Mandatory Policies & First-Configuration Best Practices

> Scope: This document targets administrators bootstrapping a **new** GitHub Enterprise Cloud tenant **with Data Residency** (`*.ghe.com`). It lists the mandatory governance, security, and compliance policies to apply at **Enterprise**, **Organization**, and **Repository** level, ordered by priority, and gives concrete implementation steps via the **GitHub UI** and the **REST API** (with examples that can be copy/pasted or generated with GitHub Copilot CLI / Copilot Chat).
>
> Sources of inspiration: [GitHub — Establishing a governance framework for your enterprise](https://docs.github.com/en/enterprise-cloud@latest/admin/overview/establishing-a-governance-framework-for-your-enterprise), [GitHub — Enforcing policies for your enterprise](https://docs.github.com/en/enterprise-cloud@latest/admin/enforcing-policies/enforcing-policies-for-your-enterprise), [GitHub — Data residency](https://docs.github.com/en/enterprise-cloud@latest/admin/data-residency), [GitHub REST API — Enterprise Admin](https://docs.github.com/en/enterprise-cloud@latest/rest/enterprise-admin), Blink Ops — *10 Best Practices for Enforcing SaaS Security on GitHub for Enterprises*, OWASP SCVS, CIS GitHub Benchmark.

---

## 🚀 Quick Start — Day-0 Checklist for a Brand New GHE.com Enterprise

Do these **in this exact order** the first time you log in as the *setup user* on `https://YOUR-SUBDOMAIN.ghe.com`. They unlock everything else and prevent you from being locked out or leaking data.

| # | Action | Why it must be first | Where | Docs |
|---|--------|---------------------|-------|------|
| 1 | **Save the recovery codes** for the setup user (`@SUBDOMAIN_admin`) in a corporate password vault (1Password / Azure Key Vault / HashiCorp Vault). | Without these you can be permanently locked out if your IdP breaks. | Enterprise → Settings → Authentication security | [Downloading your two-factor authentication recovery codes](https://docs.github.com/en/authentication/securing-your-account-with-two-factor-authentication-2fa/downloading-your-2fa-recovery-codes) |
| 2 | **Pick a data region** (EU / US / AU / JP) and confirm it during onboarding. | The region **cannot be changed** after the enterprise is created. | Onboarding wizard | [Getting started with data residency](https://docs.github.com/en/enterprise-cloud@latest/admin/data-residency/getting-started-with-data-residency-for-github-enterprise-cloud) |
| 3 | **Configure SSO** — SAML or **OIDC** (OIDC recommended for Entra ID / Okta because it enables Conditional Access Policy support). | Until SSO is on, only the setup user exists; no real users can join. | Enterprise → Settings → Authentication security | [Configuring SAML SSO for EMU](https://docs.github.com/en/enterprise-cloud@latest/admin/managing-iam/using-saml-for-enterprise-iam/configuring-saml-single-sign-on-for-enterprise-managed-users) · [Configuring OIDC for EMU](https://docs.github.com/en/enterprise-cloud@latest/admin/managing-iam/configuring-authentication-for-enterprise-managed-users/configuring-oidc-for-enterprise-managed-users) |
| 4 | **Enable SCIM provisioning** from your IdP (Entra ID / Okta / Ping). | Users/groups must be provisioned before you can assign them to orgs and teams. | IdP-side + Enterprise → Settings → SCIM | [Configuring SCIM provisioning for EMU](https://docs.github.com/en/enterprise-cloud@latest/admin/managing-iam/provisioning-user-accounts-for-enterprise-managed-users/configuring-scim-provisioning-for-enterprise-managed-users) |
| 5 | **Add at least 2 additional Enterprise Owners** (break-glass accounts mapped to IdP groups). | Avoid single-person dependency. | Enterprise → People → Administrators | [Inviting people to manage your enterprise](https://docs.github.com/en/enterprise-cloud@latest/admin/managing-accounts-and-repositories/managing-users-in-your-enterprise/inviting-people-to-manage-your-enterprise) |
| 6 | **Create your first organization(s)** with a naming convention (`<bu>-<env>` e.g. `payments-prod`). | All subsequent policies target orgs. | Enterprise → Organizations → New organization | [Adding organizations to your enterprise](https://docs.github.com/en/enterprise-cloud@latest/admin/managing-accounts-and-repositories/managing-organizations-in-your-enterprise/adding-organizations-to-your-enterprise) |
| 7 | **Set base enterprise policies** (see §1 below): repository default visibility = **private**, forking off, base permissions = **none**. *On GHE.com public repos do not exist anyway — see §0.1.* | Stops accidental innersource leakage on Day 1. | Enterprise → Policies → Member privileges | [Enforcing repository management policies](https://docs.github.com/en/enterprise-cloud@latest/admin/policies/enforcing-policies-for-your-enterprise/enforcing-repository-management-policies-in-your-enterprise) |
| 8 | **Enable audit log streaming** to your SIEM (Splunk / Sentinel / Datadog / S3 / Azure Blob in the same region as your data). | GitHub retains audit logs only ~180 days; you need long-term retention for compliance (SOC2 / ISO27001 / DORA). | Enterprise → Settings → Audit log → Log streaming | [Streaming the audit log for your enterprise](https://docs.github.com/en/enterprise-cloud@latest/admin/monitoring-activity-in-your-enterprise/reviewing-audit-logs-for-your-enterprise/streaming-the-audit-log-for-your-enterprise) |
| 9 | **Enable GitHub Advanced Security + Secret Scanning + Push Protection** at the enterprise via a default **Code Security Configuration**. | Prevents secrets from ever being pushed. | Enterprise → Code Security → Configurations | [Creating a custom security configuration](https://docs.github.com/en/enterprise-cloud@latest/code-security/securing-your-organization/enabling-security-features-in-your-organization/creating-a-custom-security-configuration) |
| 10 | **Create the baseline Enterprise Ruleset** (`require PR`, `require signed commits`, `block force-push`, `block deletions` on default branch, applied to `~ALL` orgs and `~DEFAULT_BRANCH`). | Single control-plane that protects every default branch. | Enterprise → Policies → Rulesets | [Enforcing code governance in your enterprise with rulesets](https://docs.github.com/en/enterprise-cloud@latest/admin/enforcing-policies/enforcing-policies-for-your-enterprise/enforcing-policies-for-code-governance) |
| 11 | **Restrict PATs** (require approval, ban classic PATs where possible, restrict to enterprise resources only). | Classic PATs are the #1 GitHub breach vector. | Enterprise → Policies → Personal access tokens | [Enforcing policies for personal access tokens](https://docs.github.com/en/enterprise-cloud@latest/admin/policies/enforcing-policies-for-your-enterprise/enforcing-policies-for-personal-access-tokens-in-your-enterprise) |
| 12 | **Restrict GitHub Actions** (allow only `actions/*`, `github/*`, verified creators; require approval for first-time contributors; pin SHAs). | Supply-chain protection from minute zero. | Enterprise → Policies → Actions | [Enforcing policies for GitHub Actions](https://docs.github.com/en/enterprise-cloud@latest/admin/enforcing-policies/enforcing-policies-for-your-enterprise/enforcing-policies-for-github-actions-in-your-enterprise) |

> 💡 **Tip with Copilot CLI**: from your terminal you can run `gh copilot suggest "create an enterprise ruleset that requires PRs on the default branch of every repo"` to scaffold the REST call.

---

## How to read the priority table

- **P0 = Mandatory before any user is invited.** Blocks data leakage / account takeover.
- **P1 = Mandatory before any production workload.** Required for SOC2 / ISO27001 / DORA / NIS2.
- **P2 = Strongly recommended within 30 days.** Hardening & operational excellence.
- **P3 = Continuous improvement.** Optimization, cost, developer experience.

---

# 0. Key concepts — read this before setting any policy

Most of the confusion when bootstrapping a GHE.com enterprise comes from three concepts. Pin these down first:

### 0.1 Repository visibility on GHE.com (very important)

A repository on GitHub can be **public**, **internal**, or **private**. On a GHE.com (Data Residency) enterprise, public repositories **do not exist** — your enterprise uses **Enterprise Managed Users (EMU)**, and the platform explicitly disables public visibility for managed users. Quoting the docs: *"Public repositories are not available in an enterprise with managed users. To practice innersource, users can create internal repositories that are visible to all enterprise members."* ([About GitHub Enterprise Cloud with data residency — Repository visibility](https://docs.github.com/en/enterprise-cloud@latest/admin/data-residency/about-github-enterprise-cloud-with-data-residency#repository-visibility))

So on GHE.com you only choose between:

| Visibility | Who can read it | When to use |
|---|---|---|
| **Internal** | **Every enterprise member**, in every org of the enterprise (innersource by default). Outside collaborators cannot see it. This is the **default** for new repos in an org owned by an enterprise. | Reusable libraries, shared tooling, internal documentation, anything you want all developers to find and contribute to. |
| **Private** | Only people/teams explicitly granted access (plus org owners). | Customer data, regulated workloads (PCI, GDPR PII, SOX), unreleased products, secrets-adjacent code. |

> 📚 [About repositories — Repository visibility](https://docs.github.com/en/enterprise-cloud@latest/repositories/creating-and-managing-repositories/about-repositories#about-repository-visibility) · [About internal repositories](https://docs.github.com/en/enterprise-cloud@latest/repositories/creating-and-managing-repositories/about-repositories#about-internal-repositories)

**Recommendation for a brand-new GHE.com tenant**: set the *default* visibility for repository creation to **`private`** and only allow `internal` explicitly. Then teams must consciously choose innersource (`internal`) for a repo, instead of accidentally exposing regulated code to 5,000 colleagues. You can relax this per-org later via custom properties.

![Enterprise → Policies → Member privileges — Repository creation / visibility settings](images/0.1-visibility.png)

### 0.2 Base repository permissions (a.k.a. "Base permissions")

"Base permissions" is the **default access level every member of an organization automatically gets on every repository in that organization** — *without* being added to any team. Possible values:

| Value | What every org member can do, on every repo in the org, with no team assignment |
|---|---|
| **None** ✅ (recommended) | Nothing. Members only see/access repos where they (or a team they belong to) were explicitly granted access. This is the **least-privilege** baseline. |
| **Read** | Clone and read every repo in the org. |
| **Write** | Push to every repo in the org. |
| **Admin** | Full control over every repo in the org. |

⚠️ One gotcha: **internal repositories always grant `read` minimum** to every enterprise member, *even when base permission is `none`* — that is the whole point of "internal". So setting base permission to `none` does **not** hide internal repos; it only locks down private repos. (Documented in the screenshot note on the same docs page: *"Internal repositories have a minimum visibility level of read, even if the base permission has been set to none."*)

> 📚 [Enforcing a policy for base repository permissions](https://docs.github.com/en/enterprise-cloud@latest/admin/policies/enforcing-policies-for-your-enterprise/enforcing-repository-management-policies-in-your-enterprise#enforcing-a-policy-for-base-repository-permissions)

![Enterprise → Policies → Member privileges — Base permissions dropdown (`None` / `Read` / `Write` / `Admin`)](images/0.2-base-member-privileges.png)

### 0.3 Outside collaborators on EMU = "repository collaborators"

In an EMU enterprise, the classic "outside collaborator" role is renamed **"repository collaborator"**, and any such collaborator must already be a managed user provisioned through your IdP. You **cannot** invite arbitrary `@github.com` accounts. So "block outside collaborators" is largely already enforced by the platform — your job is to *verify* it and to decide whether org admins are allowed to add EMU repository collaborators at all.

> 📚 [Roles in an organization — outside / repository collaborators](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-peoples-access-to-your-organization-with-roles/roles-in-an-organization#outside-collaborators-or-repository-collaborators) · [Enforcing a policy for inviting outside collaborators](https://docs.github.com/en/enterprise-cloud@latest/admin/policies/enforcing-policies-for-your-enterprise/enforcing-repository-management-policies-in-your-enterprise#enforcing-a-policy-for-inviting-outside-collaborators-to-repositories)

### 0.4 Where these policies actually live in the UI

All "repository management" policies (visibility, base permissions, creation, forking, collaborators, deletion, branch name) are on **one page**: **Enterprise → Policies → Member privileges**. Earlier versions of this guide called this page "Repository policies"; the current GitHub UI label is **Member privileges**. The reference doc covering all of them is:

> 📚 [Enforcing repository management policies in your enterprise](https://docs.github.com/en/enterprise-cloud@latest/admin/policies/enforcing-policies-for-your-enterprise/enforcing-repository-management-policies-in-your-enterprise)

---

# 1. Enterprise-level mandatory policies

These are configured **once** at `https://SUBDOMAIN.ghe.com/enterprises/SLUG/settings`.

| Priority | Policy | What to set | UI path | REST / API reference | Docs |
|---|---|---|---|---|---|
| **P0** | **Authentication = SSO only** (SAML or OIDC) | Enforce SSO with your IdP (Entra ID / Okta / Ping); require SCIM; password sign-in is disabled by design for EMU | Settings → Authentication security | n/a (configured via IdP + EMU onboarding) | [Configuring SAML SSO for EMU](https://docs.github.com/en/enterprise-cloud@latest/admin/managing-iam/using-saml-for-enterprise-iam/configuring-saml-single-sign-on-for-enterprise-managed-users) · [Configuring OIDC for EMU](https://docs.github.com/en/enterprise-cloud@latest/admin/managing-iam/configuring-authentication-for-enterprise-managed-users/configuring-oidc-for-enterprise-managed-users) |
| **P0** | **Repository default visibility** | Default repo type for new repos = **`private`**. Allow `internal` only if you want one-click innersource. *Public is not available on GHE.com (EMU).* | Policies → Member privileges → **Repository creation** | Members API (org-level); enterprise policy enforced via UI | [Enforcing a policy for repository creation](https://docs.github.com/en/enterprise-cloud@latest/admin/policies/enforcing-policies-for-your-enterprise/enforcing-repository-management-policies-in-your-enterprise#enforcing-a-policy-for-repository-creation) · [About internal repositories](https://docs.github.com/en/enterprise-cloud@latest/repositories/creating-and-managing-repositories/about-repositories#about-internal-repositories) |
| **P0** | **Base repository permissions** | **`None`** (least privilege). Members only access repos where they are explicitly added. *Note: internal repos still grant read minimum to all enterprise members — that is by design.* | Policies → Member privileges → **Base permissions** | n/a at enterprise (UI-enforced); org override: `PATCH /orgs/{org}` with `default_repository_permission` | [Enforcing a policy for base repository permissions](https://docs.github.com/en/enterprise-cloud@latest/admin/policies/enforcing-policies-for-your-enterprise/enforcing-repository-management-policies-in-your-enterprise#enforcing-a-policy-for-base-repository-permissions) |
| **P0** | **Public repositories** | **Not applicable on GHE.com** — EMU blocks public visibility platform-wide. *Verify* in Policies → Member privileges → Repository creation that only `private` and `internal` are checked. If you ever need true public open-source, host it on a separate non-EMU GitHub.com organization outside this enterprise. | Policies → Member privileges → **Repository creation** (uncheck "Public") | n/a (EMU enforced) | [About GHE.com — Repository visibility](https://docs.github.com/en/enterprise-cloud@latest/admin/data-residency/about-github-enterprise-cloud-with-data-residency#repository-visibility) · [Abilities and restrictions of managed user accounts](https://docs.github.com/en/enterprise-cloud@latest/admin/managing-iam/understanding-iam-for-enterprises/abilities-and-restrictions-of-managed-user-accounts) |
| **P0** | **Disable repository forking** | Forking of private/internal repos = **Disabled** (or, at most, only inside the same enterprise). Prevents copies of regulated code escaping into user namespaces. | Policies → Member privileges → **Repository forking** | n/a at enterprise (UI-enforced); org-level: `PATCH /orgs/{org}` with `members_can_fork_private_repositories=false` | [Enforcing a policy for forking private or internal repositories](https://docs.github.com/en/enterprise-cloud@latest/admin/policies/enforcing-policies-for-your-enterprise/enforcing-repository-management-policies-in-your-enterprise#enforcing-a-policy-for-forking-private-or-internal-repositories) · [Managing the forking policy for your organization](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-organization-settings/managing-the-forking-policy-for-your-organization) |
| **P0** | **Restrict outside / repository collaborators** | Restrict invitations to **enterprise owners only** (or to org owners). Remember: on EMU these collaborators must already be managed users — non-EMU accounts cannot be invited at all. | Policies → Member privileges → **Repository outside collaborators** | n/a (EMU enforced + UI) | [Enforcing a policy for inviting outside collaborators](https://docs.github.com/en/enterprise-cloud@latest/admin/policies/enforcing-policies-for-your-enterprise/enforcing-repository-management-policies-in-your-enterprise#enforcing-a-policy-for-inviting-outside-collaborators-to-repositories) · [Roles in an organization](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-peoples-access-to-your-organization-with-roles/roles-in-an-organization#outside-collaborators-or-repository-collaborators) |
| **P0** | **Audit log streaming** | Stream to SIEM in the **same region** as your data (Azure Event Hubs / AWS S3 / Splunk / Datadog / Google Cloud Storage) with encryption | Settings → Audit log → Log streaming | UI-configured; see also `GET /enterprises/{enterprise}/audit-log` for ad-hoc | [Streaming the audit log for your enterprise](https://docs.github.com/en/enterprise-cloud@latest/admin/monitoring-activity-in-your-enterprise/reviewing-audit-logs-for-your-enterprise/streaming-the-audit-log-for-your-enterprise) |
| **P0** | **PAT restrictions** | Require admin approval for **all** fine-grained PATs accessing the enterprise; restrict (or fully disable) classic PATs; set max lifetime ≤ 90 days | Policies → Personal access tokens | [Personal access token policies REST API](https://docs.github.com/en/enterprise-cloud@latest/rest/enterprise-admin/personal-access-tokens) | [Enforcing policies for personal access tokens](https://docs.github.com/en/enterprise-cloud@latest/admin/policies/enforcing-policies-for-your-enterprise/enforcing-policies-for-personal-access-tokens-in-your-enterprise) |
| **P0** | **Enterprise baseline Ruleset (default branch)** | `pull_request_required`, `required_approving_review_count ≥ 1`, `dismiss_stale_reviews`, `require_code_owner_review`, block `force_push`, block `deletion`, `required_linear_history`, `required_signatures`, `required_status_checks` | Policies → Repository → Code -> New Branch Ruleset | `POST /enterprises/{enterprise}/rulesets` | [Enforcing code governance in your enterprise with rulesets](https://docs.github.com/en/enterprise-cloud@latest/admin/enforcing-policies/enforcing-policies-for-your-enterprise/enforcing-policies-for-code-governance) · [Managing code rulesets for repositories in your enterprise](https://docs.github.com/en/enterprise-cloud@latest/admin/enforcing-policies/enforcing-policies-for-your-enterprise/managing-policies-for-code-governance) · [Enterprise rulesets REST API](https://docs.github.com/en/enterprise-cloud@latest/rest/enterprise-admin/rules) |
| **P1** | **GitHub Advanced Security** auto-enabled on new repos | On (via a default Code Security Configuration applied to all repos) | Code Security → Configurations | [Code security configurations API](https://docs.github.com/en/enterprise-cloud@latest/rest/code-security/configurations) | [Managing GitHub Advanced Security features for your enterprise](https://docs.github.com/en/enterprise-cloud@latest/admin/managing-code-security/managing-github-advanced-security-for-your-enterprise/managing-github-advanced-security-features-for-your-enterprise) |
| **P1** | **Secret Scanning + Push Protection** | On for **all** private/internal repos | Code Security → Configurations | Code Security Configurations API | [About secret scanning](https://docs.github.com/en/enterprise-cloud@latest/code-security/secret-scanning/introduction/about-secret-scanning) · [About push protection](https://docs.github.com/en/enterprise-cloud@latest/code-security/secret-scanning/introduction/about-push-protection) |
| **P1** | **Dependabot alerts + version updates + security updates** | On | Code Security → Configurations | Code Security Configurations API | [About Dependabot alerts](https://docs.github.com/en/enterprise-cloud@latest/code-security/dependabot/dependabot-alerts/about-dependabot-alerts) · [About Dependabot version updates](https://docs.github.com/en/enterprise-cloud@latest/code-security/dependabot/dependabot-version-updates/about-dependabot-version-updates) |
| **P1** | **Code Scanning (CodeQL default setup)** | On for all eligible repos | Code Security → Configurations | Code Security Configurations API | [About code scanning with CodeQL](https://docs.github.com/en/enterprise-cloud@latest/code-security/code-scanning/introduction-to-code-scanning/about-code-scanning-with-codeql) · [Configuring default setup for code scanning at scale](https://docs.github.com/en/enterprise-cloud@latest/code-security/code-scanning/enabling-code-scanning/configuring-default-setup-for-code-scanning-at-scale) |
| **P1** | **GitHub Actions policy** | Allow `actions/*`, `github/*` + explicit allowlist; require approval for first-time contributors; set `GITHUB_TOKEN` default to read-only; restrict `workflow_run` from forks | Policies → Actions | `PUT /enterprises/{enterprise}/actions/permissions` | [Enforcing policies for GitHub Actions in your enterprise](https://docs.github.com/en/enterprise-cloud@latest/admin/enforcing-policies/enforcing-policies-for-your-enterprise/enforcing-policies-for-github-actions-in-your-enterprise) |
| **P1** | **Self-hosted runner groups** | Restricted to specific orgs/repos; never grant access to forks of internal repos | Policies → Actions → Runner groups | `POST /enterprises/{enterprise}/actions/runner-groups` | [Managing access to self-hosted runners using groups](https://docs.github.com/en/enterprise-cloud@latest/actions/hosting-your-own-runners/managing-self-hosted-runners/managing-access-to-self-hosted-runners-using-groups) |
| **P1** | **GitHub Copilot enterprise policy** | Enable Copilot Business/Enterprise; **disable suggestions matching public code**; enable Content Exclusions for sensitive paths (`.env`, `secrets/`, `infra/`) | Copilot → Policies | [Copilot business policies API](https://docs.github.com/en/enterprise-cloud@latest/rest/copilot/copilot-business) | [Managing policies and features for Copilot in your enterprise](https://docs.github.com/en/enterprise-cloud@latest/copilot/managing-copilot/managing-copilot-for-your-enterprise/managing-policies-and-features-for-copilot-in-your-enterprise) · [Content exclusions](https://docs.github.com/en/enterprise-cloud@latest/copilot/managing-copilot/configure-personal-settings/excluding-content-from-github-copilot) |
| **P1** | **Email notifications restricted to verified corporate domains** | Add `yourcompany.com` only; block `@gmail.com`/`@outlook.com` for notifications | Policies → Notification restrictions | n/a (UI only) | [Restricting email notifications for your enterprise](https://docs.github.com/en/enterprise-cloud@latest/admin/policies/enforcing-policies-for-your-enterprise/restricting-email-notifications-for-your-enterprise) |
| **P1** | **Unaffiliated users policy** | **Suspend** users removed from all orgs (so audit trail is preserved but access is revoked) | Settings → Authentication security → Unaffiliated members | n/a | [Managing unaffiliated members in your enterprise](https://docs.github.com/en/enterprise-cloud@latest/admin/managing-accounts-and-repositories/managing-users-in-your-enterprise/managing-unaffiliated-members-in-your-enterprise) |
| **P2** | **IP allowlist** (for API automation / non-IdP sessions) | Corporate egress IPs + GitHub-hosted runner CIDR ranges if needed | Settings → Authentication security → IP allow list | `PATCH /enterprises/{enterprise}` (IP allow list fields) | [Restricting network traffic to your enterprise with an IP allow list](https://docs.github.com/en/enterprise-cloud@latest/admin/policies/enforcing-policies-for-your-enterprise/restricting-network-traffic-to-your-enterprise-with-an-ip-allow-list) |
| **P2** | **Custom properties taxonomy** | `data_classification` (`public`/`internal`/`confidential`/`restricted`), `business_unit`, `compliance_scope` (`pci`, `gdpr`, `sox`, `dora`) on orgs and repos; required at repo creation | Settings → Custom properties | [Custom properties REST API](https://docs.github.com/en/enterprise-cloud@latest/rest/orgs/custom-properties) | [Managing custom properties for repositories in your organization](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-organization-settings/managing-custom-properties-for-repositories-in-your-organization) |
| **P2** | **Required workflows** for build/SAST | Pinned reusable workflow from a central org `org-shared-workflows` (pin by SHA) | Policies → Actions → Required workflows | Repository ruleset (`required_workflows` rule) | [Requiring workflows to run on pull requests](https://docs.github.com/en/enterprise-cloud@latest/actions/using-workflows/required-workflows) |
| **P2** | **Disable Projects, Discussions, Wiki, Pages** unless needed | Off at enterprise; orgs can opt-in | Policies → Pages / Projects / Other | Org-level policies API | [Enforcing policies for project boards in your enterprise](https://docs.github.com/en/enterprise-cloud@latest/admin/policies/enforcing-policies-for-your-enterprise/enforcing-policies-for-project-boards-in-your-enterprise) · [Enforcing policies for GitHub Pages](https://docs.github.com/en/enterprise-cloud@latest/admin/policies/enforcing-policies-for-your-enterprise/enforcing-policies-for-github-pages-in-your-enterprise) |
| **P3** | **GitHub Sponsors** | Off (unless needed) | Policies → Other | n/a | [Enforcing repository management policies — sponsors links](https://docs.github.com/en/enterprise-cloud@latest/admin/policies/enforcing-policies-for-your-enterprise) |
| **P3** | **Codespaces policy** | Allowlist machine SKUs, restrict base images, set idle timeout, restrict to private/internal repos | Policies → Codespaces | [Codespaces enterprise policy API](https://docs.github.com/en/enterprise-cloud@latest/rest/codespaces/organizations) | [Enabling or disabling GitHub Codespaces for your enterprise](https://docs.github.com/en/enterprise-cloud@latest/admin/github-actions/enabling-github-codespaces-for-your-enterprise) |

## 1.1 Screenshots — what these settings look like in the UI

The screenshots below correspond to the **P0** rows above. Use them to confirm you are on the right page in the Enterprise admin UI.

### Repository forking (row: "Disable repository forking")

Location: **Enterprise → Policies → Member privileges → Repository forking**. Set to **Disabled** to prevent any fork of private or internal repos.

![Enterprise → Policies → Member privileges — Repository forking dropdown set to Disabled](images/0.5-repository-forking.png)

### Audit log streaming (row: "Audit log streaming")

Location: **Enterprise → Settings → Audit log → Log streaming**. Pick a destination (Azure Event Hubs / AWS S3 / Splunk / Datadog / Google Cloud Storage / Datadog / Amazon S3) in the **same region** as your enterprise data residency.

![Enterprise → Settings → Audit log → Log streaming — destination picker](images/0.7-log-streaming.png)

### Personal access tokens (row: "PAT restrictions")

Location: **Enterprise → Policies → Personal access tokens**. Two pages: **Fine-grained PATs** (require admin approval = *all*; set max lifetime ≤ 90 days) and **Classic PATs** (restrict or fully disable enterprise access).

![Enterprise → Policies → Personal access tokens — fine-grained PAT approval + classic PAT restriction toggles](images/0.8-personal-access-token.png)

---

# 2. Organization-level mandatory policies

Apply to **every** org. Use a Terraform module or the script in §5 to make this idempotent.

> Note: every org-level value here is *overridable* by the enterprise policy above when the enterprise sets the option to "Enforce" instead of "Allow owners to administer".

| Priority | Policy | Setting | Docs |
|---|---|---|---|
| **P0** | Base permissions | `None` | [Setting base permissions for an organization](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-user-access-to-your-organizations-repositories/managing-repository-roles/setting-base-permissions-for-an-organization) |
| **P0** | Repository creation | Restricted to org owners (or a specific `repo-admins` team); allow only `private` and `internal` types | [Restricting repository creation in your organization](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-organization-settings/restricting-repository-creation-in-your-organization) |
| **P0** | Repository deletion / transfer | Owners only | [Setting permissions for deleting or transferring repositories](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-organization-settings/setting-permissions-for-deleting-or-transferring-repositories) |
| **P0** | Default branch name | `main` | [Managing the default branch name for repositories in your organization](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-organization-settings/managing-the-default-branch-name-for-repositories-in-your-organization) |
| **P0** | Member privileges → forking | Off (no forks of internal/private repos) | [Managing the forking policy for your organization](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-organization-settings/managing-the-forking-policy-for-your-organization) |
| **P0** | Member privileges → pages | Off (unless required) | [Disabling publication of GitHub Pages sites for your organization](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-organization-settings/disabling-publication-of-github-pages-sites-for-your-organization) |
| **P0** | Two-factor authentication | Enforced (automatic with EMU — SSO does the MFA) | [About Enterprise Managed Users](https://docs.github.com/en/enterprise-cloud@latest/admin/managing-iam/understanding-iam-for-enterprises/about-enterprise-managed-users) |
| **P0** | Verified / approved domains | Add and verify corporate email/HTTPS domains | [Verifying or approving a domain for your organization](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-organization-settings/verifying-or-approving-a-domain-for-your-organization) |
| **P1** | Team sync from IdP groups | On (SCIM groups → GitHub teams) | [Managing team memberships with identity provider groups](https://docs.github.com/en/enterprise-cloud@latest/admin/managing-iam/provisioning-user-accounts-for-enterprise-managed-users/managing-team-memberships-with-identity-provider-groups) |
| **P1** | Code Security Configuration | Attach the enterprise-wide configuration to all repos (`Apply to all repositories`) | [Applying a custom security configuration](https://docs.github.com/en/enterprise-cloud@latest/code-security/securing-your-organization/enabling-security-features-in-your-organization/applying-a-custom-security-configuration) |
| **P1** | Secret scanning custom patterns | Add patterns for internal token formats (e.g. `MYCORP_[A-Z0-9]{32}`) | [Defining custom patterns for secret scanning](https://docs.github.com/en/enterprise-cloud@latest/code-security/secret-scanning/using-advanced-secret-scanning-and-push-protection-features/custom-patterns/defining-custom-patterns-for-secret-scanning) |
| **P1** | Push protection bypass reviewers | Designate a security team | [Enabling delegated bypass for push protection](https://docs.github.com/en/enterprise-cloud@latest/code-security/secret-scanning/using-advanced-secret-scanning-and-push-protection-features/delegated-bypass-for-push-protection/enabling-delegated-bypass-for-push-protection) |
| **P1** | Org-level ruleset for non-default branches (`release/*`, `hotfix/*`) | Same as default-branch ruleset | [Creating rulesets for repositories in your organization](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-organization-settings/creating-rulesets-for-repositories-in-your-organization) |
| **P1** | GitHub Apps allowlist | Only vetted apps; deny user-installed OAuth apps | [Managing OAuth access to your organization's data](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-oauth-access-to-your-organizations-data/about-oauth-app-access-restrictions) |
| **P2** | Webhook allowlist | Restrict webhook URLs to corporate domains | [About webhooks](https://docs.github.com/en/enterprise-cloud@latest/webhooks/about-webhooks) |
| **P2** | Discussion / Projects / Wiki | Off by default | [Disabling projects in your organization](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-organization-settings/disabling-projects-in-your-organization) |
| **P2** | Repository custom properties required | `data_classification` must be set before first push (enforced by ruleset) | [Managing custom properties for repositories in your organization](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-organization-settings/managing-custom-properties-for-repositories-in-your-organization) |

---

# 3. Repository-level mandatory policies

Enforced via **enterprise/org rulesets** so individual repos cannot weaken them, but some are repo-local.

| Priority | Policy | Setting | Docs |
|---|---|---|---|
| **P0** | `main` branch protected with PR + ≥1 review + CODEOWNERS review | Inherited from enterprise ruleset | [Available rules for rulesets](https://docs.github.com/en/enterprise-cloud@latest/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets#require-a-pull-request-before-merging) |
| **P0** | Signed commits required | Inherited | [Available rules — require signed commits](https://docs.github.com/en/enterprise-cloud@latest/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets#require-signed-commits) |
| **P0** | Block force-push & deletion of `main` | Inherited | [Available rules — block force pushes / deletions](https://docs.github.com/en/enterprise-cloud@latest/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets#block-force-pushes) |
| **P0** | Required status checks (CI build, SAST, secret scan) | Inherited | [Available rules — require status checks to pass](https://docs.github.com/en/enterprise-cloud@latest/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets#require-status-checks-to-pass-before-merging) |
| **P0** | `CODEOWNERS` file present and reviewed | Repo — commit `.github/CODEOWNERS` | [About code owners](https://docs.github.com/en/enterprise-cloud@latest/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-code-owners) |
| **P0** | `SECURITY.md` present (vulnerability disclosure) | Repo | [Adding a security policy to your repository](https://docs.github.com/en/enterprise-cloud@latest/code-security/getting-started/adding-a-security-policy-to-your-repository) |
| **P1** | Dependabot, secret scanning, code scanning on | Inherited from Code Security Config | [About security configurations](https://docs.github.com/en/enterprise-cloud@latest/code-security/securing-your-organization/introduction-to-securing-your-organization-at-scale/about-security-configurations) |
| **P1** | Branch deletion on merge | On | [Managing the automatic deletion of branches](https://docs.github.com/en/enterprise-cloud@latest/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-the-automatic-deletion-of-branches) |
| **P1** | Automatic deletion of stale branches | On | [Managing the automatic deletion of branches](https://docs.github.com/en/enterprise-cloud@latest/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-the-automatic-deletion-of-branches) |
| **P1** | Tag protection ruleset (`v*` immutable) | Inherited | [Available rules for rulesets — tag rules](https://docs.github.com/en/enterprise-cloud@latest/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets) |
| **P2** | Environments for production deploys with required reviewers + wait timer | Repo | [Managing environments for deployment](https://docs.github.com/en/enterprise-cloud@latest/actions/deployment/targeting-different-environments/managing-environments-for-deployment) |
| **P2** | `.github/dependabot.yml` committed | Repo | [Configuration options for the `dependabot.yml` file](https://docs.github.com/en/enterprise-cloud@latest/code-security/dependabot/working-with-dependabot/dependabot-options-reference) |
| **P2** | `LICENSE` file present (if internal-source policy) | Repo | [Licensing a repository](https://docs.github.com/en/enterprise-cloud@latest/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/licensing-a-repository) |

---

# 4. Implementation examples

> All API calls below assume an enterprise on **GHE.com**. Replace:
>
> - `SUBDOMAIN` → your enterprise subdomain (e.g. `acme`)
> - `ENTERPRISE` → enterprise slug (e.g. `acme-corp`)
> - `$TOKEN` → admin PAT with `admin:enterprise` (or fine-grained GitHub App token with **Enterprise administration: write**)
>
> **Base URL on GHE.com:** `https://api.SUBDOMAIN.ghe.com` (not `api.github.com`)

### 4.1 Example A — Enable Secret Scanning + Push Protection at Enterprise level

#### Via UI (with Copilot Chat assistance)
1. Open `https://SUBDOMAIN.ghe.com/enterprises/ENTERPRISE/code_security`.
2. Click **Code security configurations** → **New configuration**.
3. Name it `enterprise-baseline`.
4. Toggle on:
   - Dependabot alerts
   - Dependabot security updates
   - Secret scanning
   - Push protection
   - CodeQL default setup
5. Under **Policy** → choose **Apply to all repositories** (current + future).
6. Click **Save** → **Apply to repositories**.
7. *(Optional)* Ask **Copilot Chat** in the GitHub UI: *"Generate a CODEOWNERS file for a repo with `src/`, `infra/` and `docs/`."*

#### Via REST API
```bash
# 1. Create the configuration
curl -L -X POST \
  -H "Accept: application/vnd.github+json" \
  -H "Authorization: Bearer $TOKEN" \
  -H "X-GitHub-Api-Version: 2022-11-28" \
  https://api.SUBDOMAIN.ghe.com/enterprises/ENTERPRISE/code-security/configurations \
  -d '{
    "name": "enterprise-baseline",
    "description": "Mandatory baseline for all repos",
    "advanced_security": "enabled",
    "dependabot_alerts": "enabled",
    "dependabot_security_updates": "enabled",
    "secret_scanning": "enabled",
    "secret_scanning_push_protection": "enabled",
    "secret_scanning_validity_checks": "enabled",
    "code_scanning_default_setup": "enabled",
    "private_vulnerability_reporting": "enabled",
    "enforcement": "enforced"
  }'

# 2. Attach to ALL repositories
curl -L -X POST \
  -H "Authorization: Bearer $TOKEN" \
  https://api.SUBDOMAIN.ghe.com/enterprises/ENTERPRISE/code-security/configurations/<CONFIG_ID>/defaults \
  -d '{"default_for_new_repos":"all"}'
```

### 4.2 Example B — Create the baseline Enterprise Ruleset (default branch protection)

```bash
curl -L -X POST \
  -H "Accept: application/vnd.github+json" \
  -H "Authorization: Bearer $TOKEN" \
  -H "X-GitHub-Api-Version: 2022-11-28" \
  https://api.SUBDOMAIN.ghe.com/enterprises/ENTERPRISE/rulesets \
  -d '{
    "name": "baseline-default-branch",
    "target": "branch",
    "enforcement": "active",
    "conditions": {
      "organization_name": { "include": ["~ALL"], "exclude": [] },
      "repository_name":  { "include": ["~ALL"], "exclude": [], "protected": true },
      "ref_name":         { "include": ["~DEFAULT_BRANCH"], "exclude": [] }
    },
    "bypass_actors": [
      { "actor_type": "EnterpriseOwner", "bypass_mode": "always" }
    ],
    "rules": [
      { "type": "deletion" },
      { "type": "non_fast_forward" },
      { "type": "required_signatures" },
      { "type": "required_linear_history" },
      { "type": "pull_request",
        "parameters": {
          "required_approving_review_count": 1,
          "dismiss_stale_reviews_on_push": true,
          "require_code_owner_review": true,
          "require_last_push_approval": true,
          "required_review_thread_resolution": true
        }
      },
      { "type": "required_status_checks",
        "parameters": {
          "strict_required_status_checks_policy": true,
          "required_status_checks": [
            { "context": "build" },
            { "context": "codeql" },
            { "context": "secret-scan" }
          ]
        }
      }
    ]
  }'
```

### 4.3 Example C — Restrict GitHub Actions to verified + allowlist

```bash
curl -L -X PUT \
  -H "Authorization: Bearer $TOKEN" \
  https://api.SUBDOMAIN.ghe.com/enterprises/ENTERPRISE/actions/permissions \
  -d '{
    "enabled_organizations": "all",
    "allowed_actions": "selected"
  }'

curl -L -X PUT \
  -H "Authorization: Bearer $TOKEN" \
  https://api.SUBDOMAIN.ghe.com/enterprises/ENTERPRISE/actions/permissions/selected-actions \
  -d '{
    "github_owned_allowed": true,
    "verified_allowed": true,
    "patterns_allowed": [
      "hashicorp/setup-terraform@*",
      "azure/login@*",
      "aws-actions/configure-aws-credentials@*"
    ]
  }'
```

### 4.4 Example D — Personal Access Token policy

```bash
# Require approval for ALL fine-grained PATs accessing the enterprise
curl -L -X PUT \
  -H "Authorization: Bearer $TOKEN" \
  https://api.SUBDOMAIN.ghe.com/enterprises/ENTERPRISE/settings/personal-access-token-approval-required \
  -d '{"value":"all"}'

# Disable classic PATs from accessing enterprise resources
curl -L -X PUT \
  -H "Authorization: Bearer $TOKEN" \
  https://api.SUBDOMAIN.ghe.com/enterprises/ENTERPRISE/settings/classic-personal-access-tokens-allowed \
  -d '{"value":"false"}'
```

### 4.5 Example E — Configure audit log streaming to Azure Event Hub

```bash
curl -L -X POST \
  -H "Authorization: Bearer $TOKEN" \
  https://api.SUBDOMAIN.ghe.com/enterprises/ENTERPRISE/audit-log/streams \
  -d '{
    "stream_type": "Azure Event Hubs",
    "azure_event_hubs": {
      "name": "github-audit",
      "encrypted_connstring": "<KEYVAULT-ENCRYPTED-VALUE>"
    },
    "enabled": true
  }'
```

### 4.6 Example F — Bootstrap an organization with a Copilot CLI one-liner

In your terminal:
```bash
gh copilot suggest "use gh api to create a new org 'payments-prod' in enterprise acme-corp, \
   set base permissions to none, disable forking, and apply code-security configuration 42"
```
Copilot CLI will return ready-to-run `gh api` commands.

---

# 5. Reference automation — idempotent bootstrap script

Save as `bootstrap-ghe.sh`. Run after Day-0 manual SSO setup.

```bash
#!/usr/bin/env bash
set -euo pipefail
: "${ENTERPRISE:?}" "${SUBDOMAIN:?}" "${TOKEN:?}"
API="https://api.${SUBDOMAIN}.ghe.com"
H=(-H "Accept: application/vnd.github+json" -H "Authorization: Bearer ${TOKEN}" -H "X-GitHub-Api-Version: 2022-11-28")

echo "==> Code security configuration"
CFG_ID=$(curl -sS -X POST "${H[@]}" "$API/enterprises/$ENTERPRISE/code-security/configurations" \
  -d @configs/code-security.json | jq -r .id)
curl -sS -X POST "${H[@]}" "$API/enterprises/$ENTERPRISE/code-security/configurations/$CFG_ID/defaults" \
  -d '{"default_for_new_repos":"all"}'

echo "==> Baseline ruleset"
curl -sS -X POST "${H[@]}" "$API/enterprises/$ENTERPRISE/rulesets" -d @configs/ruleset-baseline.json

echo "==> Actions allowlist"
curl -sS -X PUT  "${H[@]}" "$API/enterprises/$ENTERPRISE/actions/permissions"           -d @configs/actions-perms.json
curl -sS -X PUT  "${H[@]}" "$API/enterprises/$ENTERPRISE/actions/permissions/selected-actions" -d @configs/actions-allowlist.json

echo "==> PAT policy"
curl -sS -X PUT  "${H[@]}" "$API/enterprises/$ENTERPRISE/settings/personal-access-token-approval-required" -d '{"value":"all"}'
curl -sS -X PUT  "${H[@]}" "$API/enterprises/$ENTERPRISE/settings/classic-personal-access-tokens-allowed"  -d '{"value":"false"}'

echo "==> Audit log stream"
curl -sS -X POST "${H[@]}" "$API/enterprises/$ENTERPRISE/audit-log/streams" -d @configs/audit-stream.json

echo "Bootstrap completed for ${ENTERPRISE} (${SUBDOMAIN}.ghe.com)"
```

> Prefer **Terraform** (`integrations/terraform-provider-github` with `base_url = "https://SUBDOMAIN.ghe.com/api/v3/"`) for production. The script above is for prototyping / break-glass.

---

# 6. Compliance mapping (cheat sheet)

| Control family | SOC2 | ISO27001 | DORA / NIS2 | PCI DSS 4.0 |
|---|---|---|---|---|
| SSO + MFA (EMU) | CC6.1 | A.5.16, A.8.5 | Art. 9 | 8.3 |
| Audit log streaming | CC7.2 | A.8.15 | Art. 10 | 10.x |
| Branch protection / rulesets | CC8.1 | A.8.32 | Art. 8 | 6.4 |
| Secret scanning | CC6.7 | A.8.24 | Art. 9 | 3.x, 6.3 |
| Code scanning / SAST | CC8.1 | A.8.28 | Art. 9 | 6.2 |
| Dependency / SCA | CC7.1 | A.8.8 | Art. 8 | 6.3 |
| PAT restrictions | CC6.1 | A.5.16 | Art. 9 | 8.6 |
| Data residency region pin | CC1.4 | A.5.34 | Art. 28 | A1 |

---

# 7. Ongoing operations (recurring controls)

- **Weekly** — review the *Security Overview* dashboard at enterprise level; triage open Dependabot/CodeQL/secret alerts.
- **Monthly** — review the audit log for `repo.access`, `org.update_member`, `oauth_authorization.create`, `protected_branch.policy_override`.
- **Quarterly** — recertify org owners and bypass actors of every ruleset; rotate any non-IdP-managed PAT/secret; review GitHub Apps & OAuth apps.
- **Yearly** — disaster-recovery drill: log in with recovery codes, validate SSO failover path, validate audit log SIEM retention.

---

# 8. References

1. GitHub Docs — *Establishing a governance framework for your enterprise* — https://docs.github.com/en/enterprise-cloud@latest/admin/overview/establishing-a-governance-framework-for-your-enterprise
2. GitHub Docs — *Enforcing policies for your enterprise* — https://docs.github.com/en/enterprise-cloud@latest/admin/enforcing-policies/enforcing-policies-for-your-enterprise
3. GitHub Docs — *About GitHub Enterprise Cloud with data residency* — https://docs.github.com/en/enterprise-cloud@latest/admin/data-residency/about-github-enterprise-cloud-with-data-residency
4. GitHub Docs — *Configuring authentication for Enterprise Managed Users* — https://docs.github.com/en/enterprise-cloud@latest/admin/managing-iam/configuring-authentication-for-enterprise-managed-users
5. GitHub REST API — *Enterprise admin* — https://docs.github.com/en/enterprise-cloud@latest/rest/enterprise-admin
6. GitHub REST API — *Enterprise rulesets* — https://docs.github.com/en/enterprise-cloud@latest/rest/enterprise-admin/rules
7. GitHub REST API — *Code security configurations* — https://docs.github.com/en/enterprise-cloud@latest/rest/code-security/configurations
8. GitHub REST API — *Enterprise audit log* — https://docs.github.com/en/enterprise-cloud@latest/rest/enterprise-admin/audit-log
9. Blink Ops — *10 Best Practices for Enforcing SaaS Security on GitHub for Enterprises* — https://www.blinkops.com/blog/10-best-practices-for-enforcing-saas-security-on-github-for-enterprises
10. CIS — *GitHub Benchmark* — https://www.cisecurity.org/benchmark/github
11. OWASP — *Software Component Verification Standard (SCVS)* — https://owasp.org/www-project-software-component-verification-standard/
