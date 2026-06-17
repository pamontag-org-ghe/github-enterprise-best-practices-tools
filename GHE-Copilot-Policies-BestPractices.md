# GitHub Copilot — Mandatory Policies & Best-Practice Configuration Checklist (Enterprise & Organization)

> Scope: This document targets **enterprise owners**, **AI managers**, and **organization owners** who are rolling out **GitHub Copilot (Business or Enterprise)** and need to configure the **AI Controls / Copilot policies** correctly the first time. It lists the governance, security, privacy, and compliance policies to set at the **Enterprise**, **Organization**, and **Repository** level, ordered by priority, and gives concrete implementation steps via the **GitHub UI** and (where available) the **REST API**.
>
> It is a companion to [`GHE-DataResidency-Mandatory-Policies.md`](./GHE-DataResidency-Mandatory-Policies.md) and follows the same priority model. Where the data-residency guide governs the *platform*, this guide governs *Copilot*.
>
> Sources of inspiration (read & verified):
> - GitHub Docs — [GitHub Copilot policies for enterprises and organizations](https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/policies)
> - GitHub Docs — [Managing policies and features for Copilot in your enterprise](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-enterprise/manage-enterprise-policies)
> - GitHub Docs — [Managing policies and features for Copilot in your organization](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-organization/manage-policies)
> - GitHub Docs — [Governing Copilot to support developer productivity](https://docs.github.com/en/enterprise-cloud@latest/copilot/tutorials/roll-out-at-scale/govern-at-scale/govern-for-adoption)
> - GitHub Docs — [Establishing AI managers in your enterprise](https://docs.github.com/en/enterprise-cloud@latest/copilot/tutorials/roll-out-at-scale/govern-at-scale/establish-ai-managers)
> - GitHub Docs — [Excluding content from GitHub Copilot](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/configure-content-exclusion/exclude-content-from-copilot)
> - GitHub Docs — [Supported surfaces for GitHub Copilot policies](https://docs.github.com/en/enterprise-cloud@latest/copilot/reference/supported-surfaces-for-policies)
> - GitHub Docs — [Feature availability when Copilot policies conflict in organizations](https://docs.github.com/en/enterprise-cloud@latest/copilot/reference/policy-conflicts)
> - GitHub Docs — [Using your LLM provider API keys with Copilot](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-enterprise/use-your-own-api-keys)
> - GitHub Trust Center — [How GitHub Copilot handles data](https://copilot.github.trust.page/) · Microsoft Learn — [Admin controls for GitHub Copilot](https://learn.microsoft.com/visualstudio/ide/visual-studio-github-copilot-admin)

---

## 🚀 Quick Start — Day-0 Copilot Governance Checklist

Do these **in this order** the first time you turn on Copilot for the enterprise. They establish *who* can change policy, *what* is exposed to the model, and *where* Copilot can run — before any developer is given a seat.

| # | Action | Why it must be first | Where | Docs |
|---|--------|---------------------|-------|------|
| 1 | **Decide your governance posture**: *enable-by-default* (recommended for productivity) vs *deny-by-default* (only for strict-compliance orgs). | Every policy below is interpreted against this baseline. GitHub vets all features/models before release, so blanket-disabling pushes devs to ungoverned third-party tools. | n/a (decision) | [Govern for adoption](https://docs.github.com/en/enterprise-cloud@latest/copilot/tutorials/roll-out-at-scale/govern-at-scale/govern-for-adoption) |
| 2 | **Create an "AI managers" enterprise team + custom role** (`Manage enterprise AI controls`, `Read enterprise audit logs`, `View Enterprise Copilot Metrics`). | Delegates policy ownership to SMEs without handing out enterprise ownership; prevents policy drift. | Enterprise → People → Enterprise roles | [Establishing AI managers](https://docs.github.com/en/enterprise-cloud@latest/copilot/tutorials/roll-out-at-scale/govern-at-scale/establish-ai-managers) |
| 3 | **Set "Suggestions matching public code" to `Blocked`** at the enterprise. | This is the #1 IP/copyright control. It is a *most-restrictive* policy, so set it high. | Enterprise → Settings → AI controls → Copilot | [Manage enterprise policies](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-enterprise/manage-enterprise-policies) |
| 4 | **Configure Content Exclusions** for secrets/regulated paths (`.env`, `**/secrets/**`, `**/*.pem`, `infra/`). | Stops Copilot completions/chat from ever reading those files. Best set centrally before seats go live. | Org → Settings → Copilot → Content exclusion | [Excluding content](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/configure-content-exclusion/exclude-content-from-copilot) |
| 5 | **Set the "Policies for enterprise-assigned users" default** (enabled/disabled) for any seats assigned directly by the enterprise. | "Let organizations decide" does **not** cover enterprise-assigned users; this setting is their default. | Enterprise → Settings → AI controls | [Copilot policies concepts](https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/policies) |
| 6 | **Decide the Copilot cloud agent (coding agent) scope** — pick exactly which orgs get it. | The cloud agent can push branches and open PRs; treat it as a privileged identity. It is the one policy where the enterprise selects specific orgs. | Enterprise → Settings → AI controls → Agents | [Copilot policies concepts](https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/policies) |
| 7 | **Set the MCP policy** (Model Context Protocol) — allowlist only vetted MCP servers. | MCP servers extend Copilot with external tools/data; an unvetted server is a data-exfiltration path. | Enterprise → Settings → AI controls → MCP | [Manage enterprise policies](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-enterprise/manage-enterprise-policies) |
| 8 | **Enable audit-log reading for AI events** and stream Copilot events to your SIEM. | Required to monitor agentic activity, seat changes, and policy overrides for SOC2/ISO/DORA. | Enterprise → Settings → Audit log | [Establishing AI managers](https://docs.github.com/en/enterprise-cloud@latest/copilot/tutorials/roll-out-at-scale/govern-at-scale/establish-ai-managers) |
| 9 | **Assign seats deliberately** (license assignment = the real access gate; a policy only shapes *how* a licensed user can use Copilot). | No policy matters until a seat is granted; least-privilege starts here. | Org → Settings → Copilot → Access | [Manage access](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-organization) |
| 10 | **(Optional) Bring-your-own LLM keys** if you already have a vetted provider. | Reuse an already-approved model/contract instead of a fresh approval cycle. | Enterprise → Settings → AI controls | [Use your own API keys](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-enterprise/use-your-own-api-keys) |

> 💡 **Tip with Copilot CLI**: from your terminal you can run `gh copilot suggest "use gh api to list Copilot seats and last-activity for org acme-prod"` to scaffold seat-audit calls.

---

## How to read the priority table

- **P0 = Mandatory before any seat is assigned.** Blocks IP/copyright leakage, secret exposure, or ungoverned agent access.
- **P1 = Mandatory before production / regulated teams use Copilot.** Required for SOC2 / ISO 27001 / DORA / NIS2 evidence.
- **P2 = Strongly recommended within 30 days.** Hardening, observability, developer experience.
- **P3 = Continuous improvement.** Optimization, adoption, cost alignment.

---

# 0. Key concepts — read this before setting any Copilot policy

Most confusion when configuring Copilot governance comes from five concepts. Pin these down first.

### 0.1 Two licensing tiers — Business vs Enterprise

| Tier | Who it's for | Governance features unlocked |
|---|---|---|
| **Copilot Business** | Any organization | Policy management, **Content Exclusions**, "block suggestions matching public code", seat management, audit log, no training on your code/prompts. |
| **Copilot Enterprise** | Enterprise accounts | Everything in Business **plus** Copilot knowledge bases, PR summaries, fine-grained enterprise-level policy, Copilot in GitHub.com Chat across the platform. |

> Content exclusion and "matching public code" controls require **Business or Enterprise** — they are *not* available on Copilot Free/Pro. ([Admin controls](https://learn.microsoft.com/visualstudio/ide/visual-studio-github-copilot-admin))

### 0.2 Where the policies live — the **AI Controls** tab

In the current UI, enterprise Copilot governance lives at **Enterprise → Settings → AI controls**, which is split into three sub-pages:

| Sub-page | Governs |
|---|---|
| **Copilot** | Chat surfaces, completions, public-code matching, web search, commit messages, models, GitHub.com Copilot, feedback opt-in. |
| **Agents** | Copilot cloud agent (coding agent), Copilot code review, third-party agents, Spark. |
| **MCP** | Where Model Context Protocol server support is generally available for Copilot. |

At the **organization** level the equivalent page is **Organization → Settings → Copilot → Policies** (a.k.a. the org "AI controls").

### 0.3 Enterprise sets first, org may inherit — "Let organizations decide"

For most policies the enterprise can: **Enabled** (enforce on), **Disabled** (enforce off), or **No policy / Let organizations decide** (delegate to org owners). If the enterprise enforces a value, the org **cannot** override it.

- **Exception — Copilot cloud agent**: the enterprise selects *exactly which organizations* receive access (not a simple on/off/delegate).
- **Exception — enterprise-assigned users**: "Let organizations decide" does not cover users licensed directly by the enterprise; a separate **Policies for enterprise-assigned users** default applies to them.

### 0.4 How conflicts resolve — least vs most restrictive

A user can hold Copilot licenses from several orgs (or even several enterprises). When policies disagree:

| Direction | Rule | Examples |
|---|---|---|
| **Most restrictive wins** (sensitive controls) | If **any** org/enterprise disables it, it's off for the user everywhere. | **Suggestions matching public code**, Copilot **Metrics API**, semantic indexing of non-GitHub repos, "members without a license can use code review". |
| **Least restrictive wins** (productivity features) | If **any** org enables it, it's on for the user. | Copilot Chat in IDE / agent mode, Copilot CLI, code review, cloud agent, web search, Mobile chat, commit messages, GitHub Models, MCP, Spark, editor preview. |
| **Across multiple enterprises** | **Most restrictive** almost always wins (exceptions: AI-credit paid usage, Spark). | If any enterprise disables Chat in GitHub, it's off for that user. |

> 📚 [Feature availability when Copilot policies conflict](https://docs.github.com/en/enterprise-cloud@latest/copilot/reference/policy-conflicts) · [Supported surfaces for policies](https://docs.github.com/en/enterprise-cloud@latest/copilot/reference/supported-surfaces-for-policies)

**Design takeaway:** set your *non-negotiables* (public-code matching = blocked, sensitive-org restrictions) at the **enterprise** level so a permissive org cannot relax them. Leave *productivity* features delegated so teams can move fast.

### 0.5 Content Exclusions ≠ everything

Content exclusions stop Copilot **completions and Chat (in IDEs/GitHub)** from using the listed files. They do **not** apply to: **Copilot CLI**, **Copilot cloud agent**, or **Agent mode in Copilot Chat in IDEs**. For those agentic surfaces, control exposure with repository access, seat scoping, and the agent policies instead.

> 📚 [Excluding content from GitHub Copilot — note on unsupported surfaces](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/configure-content-exclusion/exclude-content-from-copilot)

---

# 1. Enterprise-level Copilot policies

Configured once at **Enterprise → Settings → AI controls**. Set non-negotiables here.

| Priority | Policy | Recommended setting | UI path | Notes / conflict behavior | Docs |
|---|---|---|---|---|---|
| **P0** | **Suggestions matching public code** (duplication detection) | **Blocked** | AI controls → Copilot | IP/copyright protection. *Most-restrictive* policy — enforce at enterprise so no org can relax it. | [Code suggestions](https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/completions/code-suggestions) · [Manage policies](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-enterprise/manage-enterprise-policies) |
| **P0** | **Policies for enterprise-assigned users** | Set explicit default (recommend **Disabled** for "Let organizations decide" items unless reviewed) | AI controls → Copilot | Governs seats assigned directly by the enterprise, which delegation does not cover. | [Policies concepts](https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/policies) |
| **P0** | **Copilot cloud agent** (coding agent) | Enable for **selected orgs only**; deny on sensitive/regulated orgs | AI controls → Agents | Agent pushes branches & opens PRs — treat as privileged. Enterprise picks the orgs. *Least-restrictive* across orgs. | [Policies concepts](https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/policies) |
| **P0** | **MCP servers in Copilot** | **Allowlist** vetted servers only | AI controls → MCP | Unvetted MCP servers are an exfiltration vector. This policy covers GA MCP support; the GitHub MCP server in *third-party hosts* (Cursor/Claude) is governed separately. | [Manage policies](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-enterprise/manage-enterprise-policies) · [MCP policies & governance](https://github.com/github/github-mcp-server/blob/main/docs/policies-and-governance.md) |
| **P0** | **Third-party agents** | Disabled unless a specific vetted integration is required | AI controls → Agents | Third-party agents act with the user's permissions; vet before enabling. | [Policies concepts](https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/policies) |
| **P1** | **Copilot in GitHub.com** | Enabled (Enterprise tier) | AI controls → Copilot | Also gates the optional **feedback collection** opt-in. | [Manage policies](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-enterprise/manage-enterprise-policies) |
| **P1** | **Copilot Chat in the IDE** & **agent mode in the IDE** | Enabled | AI controls → Copilot | Core productivity. *Least-restrictive* across orgs. | [Supported surfaces](https://docs.github.com/en/enterprise-cloud@latest/copilot/reference/supported-surfaces-for-policies) |
| **P1** | **Copilot CLI** | Enabled for engineering orgs; review for regulated orgs | AI controls → Copilot | ⚠️ CLI does **not** honor Content Exclusions — rely on repo access scoping. | [About Copilot CLI](https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/agents/about-copilot-cli) |
| **P1** | **Copilot code review** | Enabled | AI controls → Agents | Consider whether **members without a Copilot license** may use it (this sub-policy is *most-restrictive*). | [Code review responsible use](https://docs.github.com/en/enterprise-cloud@latest/copilot/responsible-use/code-review) |
| **P1** | **GitHub Models** (one policy per model) | Allowlist approved models; disable preview/unreviewed models for regulated orgs | AI controls → Copilot | Lets you pin which LLMs are usable. *Least-restrictive* per model. | [Manage models at scale](https://docs.github.com/en/enterprise-cloud@latest/github-models/github-models-at-scale/manage-models-at-scale) |
| **P1** | **Copilot can search the web** | Enabled for general orgs; **Disabled** for air-gapped/regulated data orgs | AI controls → Copilot | Sends query context to a web search provider. *Least-restrictive*. | [Chat web search](https://docs.github.com/en/enterprise-cloud@latest/copilot/responsible-use/chat-in-github) |
| **P1** | **Copilot Metrics API** | Enabled (for adoption dashboards) | AI controls → Copilot | *Most-restrictive* policy — any org disabling it removes the user from metrics. | [Copilot usage metrics API](https://docs.github.com/en/enterprise-cloud@latest/rest/copilot/copilot-usage-metrics) |
| **P2** | **Bring-your-own LLM provider keys** | Use existing vetted provider where you have one | AI controls → Copilot | Reuses approved model/contract; centralizes cost & visibility. | [Use your own API keys](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-enterprise/use-your-own-api-keys) |
| **P2** | **Copilot-generated commit messages** | Enabled (developer convenience) | AI controls → Copilot | Low risk. *Least-restrictive*. | [Commit message generation](https://docs.github.com/en/enterprise-cloud@latest/copilot/responsible-use/copilot-commit-message-generation) |
| **P2** | **Copilot Chat in GitHub Mobile** & **GitHub Desktop** | Per policy / device posture | AI controls → Copilot | Align with your mobile/endpoint policy. | [Supported surfaces](https://docs.github.com/en/enterprise-cloud@latest/copilot/reference/supported-surfaces-for-policies) |
| **P2** | **Semantic indexing for non-GitHub repositories** | Disabled unless explicitly needed | AI controls → Copilot | *Most-restrictive*; only on when **all** orgs explicitly enable. | [Repository indexing](https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/context/repository-indexing) |
| **P3** | **Spark** | Per policy | AI controls → Agents | Prototyping app builder. Evaluate before enabling broadly. | [Spark responsible use](https://docs.github.com/en/enterprise-cloud@latest/copilot/responsible-use/spark) |
| **P3** | **Editor preview features** | Enabled for early-adopter orgs; off for regulated | AI controls → Copilot | Governed by GitHub Pre-release License Terms. | [Pre-release terms](https://docs.github.com/en/site-policy/github-terms/github-pre-release-license-terms) |

---

# 2. Organization-level Copilot policies

Apply to **every** org that holds Copilot seats. Where the enterprise enforced a value above, the org inherits it and cannot weaken it.

| Priority | Policy / control | Recommended setting | UI path | Docs |
|---|---|---|---|---|
| **P0** | **Seat assignment scope** | Assign to specific teams via IdP groups; avoid "all members" | Org → Settings → Copilot → Access | [Manage for organization](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-organization) |
| **P0** | **Content exclusions (org-wide)** | Exclude secrets/regulated paths centrally (see §3) | Org → Settings → Copilot → Content exclusion | [Excluding content](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/configure-content-exclusion/exclude-content-from-copilot) |
| **P0** | **Suggestions matching public code** | Blocked (inherit enterprise) | Org → Settings → Copilot → Policies | [Code suggestions](https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/completions/code-suggestions) |
| **P1** | **Feature toggles** (Chat, CLI, code review, cloud agent, MCP) | Set deliberately per org's risk profile within enterprise bounds | Org → Settings → Copilot → Policies | [Manage org policies](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-organization/manage-policies) |
| **P1** | **Copilot knowledge bases** (Enterprise tier) | Curate from trusted internal docs only | Org → Settings → Copilot | [Manage org policies](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-organization/manage-policies) |
| **P2** | **Custom instructions / repository instructions** | Standardize `.github/copilot-instructions.md` for secure-by-default guidance | Repo (`.github/`) | [About repository custom instructions](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/configure-custom-instructions/add-repository-instructions) |
| **P2** | **Unlicensed-user code review** | Disabled unless needed (most-restrictive) | Org → Settings → Copilot → Policies | [Policy conflicts](https://docs.github.com/en/enterprise-cloud@latest/copilot/reference/policy-conflicts) |
| **P2** | **Review seat activity** | Reclaim seats with no activity in 30 days | Org → Settings → Copilot → Access | [Manage for organization](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-organization) |

---

# 3. Repository-level controls — Content Exclusions deep dive

Content exclusions are the most important *repository-data* control. They prevent completions and Chat from reading sensitive files. Configure them at the **repository** (repo owner) or **organization** (org-wide patterns) level.

### 3.1 What it protects (and what it doesn't)

| Surface | Honors content exclusion? |
|---|---|
| Code completions (IDE) | ✅ Yes |
| Copilot Chat (IDE non-agent, GitHub) | ✅ Yes |
| **Copilot CLI** | ❌ No |
| **Copilot cloud agent** (coding agent) | ❌ No |
| **Agent mode** in Copilot Chat in IDEs | ❌ No |

> For the ❌ surfaces, restrict by **repository access** and **seat scope** instead. Excluding content is *defense in depth*, not a hard boundary.

### 3.2 Path syntax (fnmatch-style, configured as YAML)

```yaml
# Repository setting: Settings → Copilot → Content exclusion
# (Org-wide: Org Settings → Copilot → Content exclusion, keyed by repo)
"*":
  # Ignore a specific file in a specific directory of THIS repo.
  - "/src/some-dir/kernel.rs"
  # Ignore files called secrets.json anywhere in this repo.
  - "secrets.json"
  # Ignore all files whose names begin with "secret".
  - "secret*"
  # Ignore files whose names end with .cfg.
  - "*.cfg"
  # Ignore everything in or below /scripts.
  - "/scripts/**"
```

### 3.3 Recommended baseline exclusion set

```yaml
"*":
  - ".env"
  - ".env.*"
  - "**/.env"
  - "**/secrets/**"
  - "**/*secret*"
  - "*.pem"
  - "*.pfx"
  - "*.p12"
  - "*.key"
  - "id_rsa*"
  - "**/credentials*"
  - "**/*.tfvars"          # Terraform variable files often hold creds
  - "/infra/**"            # IaC with embedded config
  - "**/appsettings*.json" # may contain connection strings
```

> ⚠️ Limitations to communicate to teams: some IDEs (e.g. Visual Studio 2022 17.11+) apply rules only in the **root repository** where the solution lives and **not** to git submodules or files outside a git repo. Validate exclusions per IDE.

> 📚 [Excluding content from GitHub Copilot](https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/configure-content-exclusion/exclude-content-from-copilot) · [Admin controls (Visual Studio)](https://learn.microsoft.com/visualstudio/ide/visual-studio-github-copilot-admin)

---

# 4. Governance best practices (the "how", not just the "what")

From GitHub's own *Govern for adoption* guidance:

1. **Delegate to people with AI context.** Use the AI-managers custom role (§Quick Start #2) so policy is set by SMEs, not bottlenecked on enterprise owners.
2. **Enable vetted capabilities promptly.** GitHub vets every feature/model before GA. Default-disabling everything pushes developers to *ungoverned* third-party AI tools — a worse risk than the feature you blocked. Only hard-disable non-negotiables.
3. **Scope restrictions to sensitive orgs, not the whole enterprise.** Disable a feature only in the orgs with stricter compliance needs; let the rest move fast.
4. **Align budgets with policy.** If you enable advanced models/agents but set tight spend caps, developers hit limits mid-task. See the companion [`GHE-Copilot-UserLevelBudget-Management.md`](./GHE-Copilot-UserLevelBudget-Management.md).
5. **Use pre-vetted LLM providers** where you already have one (governance, cost, existing contracts).
6. **Prevent policy drift.** Periodically review who can edit AI controls (enterprise owners + `Manage enterprise AI controls` role holders; org owners + granular permissions) and monitor changes via the audit log.

---

# 5. Implementation examples

> Most Copilot **policy** toggles are configured in the **UI** (AI Controls). The REST API mainly covers **seat management**, **metrics**, and **audit log**. Examples below assume GitHub Enterprise Cloud; for GHE.com (data residency) use base URL `https://api.SUBDOMAIN.ghe.com`.

### 5.1 List Copilot seats and last activity (seat hygiene)

```bash
gh api -H "Accept: application/vnd.github+json" \
  /orgs/ACME/copilot/billing/seats \
  --jq '.seats[] | {login: .assignee.login, last_activity: .last_activity_at, editor: .last_activity_editor}'
```

### 5.2 Find idle seats to reclaim (no activity in 30 days)

```bash
CUTOFF=$(date -u -d '30 days ago' +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -v-30d +%Y-%m-%dT%H:%M:%SZ)
gh api /orgs/ACME/copilot/billing/seats --paginate \
  --jq ".seats[] | select(.last_activity_at == null or .last_activity_at < \"$CUTOFF\") | .assignee.login"
```

### 5.3 Remove (reclaim) seats for a list of users

```bash
gh api -X DELETE /orgs/ACME/copilot/billing/selected_users \
  -f "selected_usernames[]=alice" -f "selected_usernames[]=bob"
```

### 5.4 Pull Copilot usage metrics for adoption reporting

```bash
gh api /enterprises/ACME-CORP/copilot/metrics \
  --jq '.[] | {date: .date, active: .total_active_users, engaged: .total_engaged_users}'
```

### 5.5 Audit Copilot governance events from the audit log

```bash
# Requires the "Read enterprise audit logs" permission (AI-manager role)
gh api '/enterprises/ACME-CORP/audit-log?phrase=action:copilot' \
  --jq '.[] | {action, actor, created_at}'
```

> 💡 With Copilot CLI: `gh copilot suggest "use gh api to list MCP server policy changes from the enterprise audit log"`.

---

# 6. Compliance mapping (cheat sheet)

| Copilot control | SOC 2 | ISO 27001 | DORA / NIS2 | EU AI Act posture |
|---|---|---|---|---|
| Block suggestions matching public code | CC8.1 | A.8.28 | Art. 8 | IP/licensing risk control |
| Content exclusions (secrets/regulated paths) | CC6.1, CC6.7 | A.8.24 | Art. 9 | Data-minimization |
| Seat scoping & least-privilege access | CC6.3 | A.5.15, A.5.18 | Art. 9 | Access governance |
| Cloud-agent org scoping | CC6.1 | A.8.2 | Art. 8 | Privileged-identity control |
| MCP allowlist | CC6.1 | A.5.23 | Art. 6 | Third-party/tooling risk |
| Audit-log streaming of AI events | CC7.2 | A.8.15 | Art. 10 | Traceability |
| AI-manager custom role (segregation of duties) | CC1.3 | A.5.3 | Art. 5 | Accountability |
| Model allowlist (GitHub Models / BYO keys) | CC8.1 | A.8.28 | Art. 8 | Model governance |

---

# 7. Ongoing operations (recurring controls)

- **Weekly** — review Copilot adoption/usage metrics; confirm no unexpected feature was enabled by an org owner.
- **Monthly** — reclaim idle seats (§5.2); review audit log for `copilot.*`, MCP policy changes, cloud-agent runs, and policy overrides.
- **Quarterly** — recertify AI-manager role holders and the orgs allowed to use the cloud agent; re-validate content-exclusion patterns against new secret formats; review the allowlisted MCP servers and GitHub Models.
- **Yearly** — review governance posture vs developer feedback; confirm BYO-LLM contracts/keys; DR check that audit events still reach the SIEM.

---

# 8. Printable checklist

> Tick each box. P0 items gate seat assignment.

**Enterprise (AI Controls)**
- [ ] **P0** AI-managers enterprise team + custom role created (`Manage enterprise AI controls`, `Read enterprise audit logs`, `View Enterprise Copilot Metrics`)
- [ ] **P0** Suggestions matching public code = **Blocked**
- [ ] **P0** "Policies for enterprise-assigned users" default set explicitly
- [ ] **P0** Copilot cloud agent scoped to **selected orgs only**
- [ ] **P0** MCP servers policy = **allowlist** vetted servers
- [ ] **P0** Third-party agents = Disabled (unless vetted)
- [ ] **P1** Chat (IDE), agent mode, CLI, code review set per posture
- [ ] **P1** GitHub Models allowlist defined; preview models gated for regulated orgs
- [ ] **P1** Web search set (off for air-gapped/regulated orgs)
- [ ] **P1** Copilot Metrics API enabled for adoption dashboards
- [ ] **P2** BYO LLM keys configured (if applicable)
- [ ] **P2** Audit log streaming includes Copilot/AI events

**Organization**
- [ ] **P0** Seats scoped to teams via IdP groups (not "all members")
- [ ] **P0** Org-wide content exclusions applied
- [ ] **P0** Public-code matching inherited = Blocked
- [ ] **P1** Feature toggles set within enterprise bounds
- [ ] **P1** Knowledge bases curated from trusted docs (Enterprise tier)
- [ ] **P2** `.github/copilot-instructions.md` standardized
- [ ] **P2** Idle-seat review scheduled (30-day reclaim)

**Repository / Data**
- [ ] **P0** Content exclusions cover `.env`, secrets, keys, IaC, connection strings
- [ ] **P0** Teams briefed that CLI / cloud agent / agent-mode do **not** honor exclusions → rely on repo access scoping
- [ ] **P1** Sensitive repos kept private with least-privilege access

---

# 9. References

1. GitHub Docs — *GitHub Copilot policies for enterprises and organizations* — https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/policies
2. GitHub Docs — *Managing policies and features for Copilot in your enterprise* — https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-enterprise/manage-enterprise-policies
3. GitHub Docs — *Managing policies and features for Copilot in your organization* — https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-organization/manage-policies
4. GitHub Docs — *Governing Copilot to support developer productivity* — https://docs.github.com/en/enterprise-cloud@latest/copilot/tutorials/roll-out-at-scale/govern-at-scale/govern-for-adoption
5. GitHub Docs — *Establishing AI managers in your enterprise* — https://docs.github.com/en/enterprise-cloud@latest/copilot/tutorials/roll-out-at-scale/govern-at-scale/establish-ai-managers
6. GitHub Docs — *Excluding content from GitHub Copilot* — https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/configure-content-exclusion/exclude-content-from-copilot
7. GitHub Docs — *Supported surfaces for GitHub Copilot policies* — https://docs.github.com/en/enterprise-cloud@latest/copilot/reference/supported-surfaces-for-policies
8. GitHub Docs — *Feature availability when Copilot policies conflict* — https://docs.github.com/en/enterprise-cloud@latest/copilot/reference/policy-conflicts
9. GitHub Docs — *Using your LLM provider API keys with Copilot* — https://docs.github.com/en/enterprise-cloud@latest/copilot/how-tos/administer-copilot/manage-for-enterprise/use-your-own-api-keys
10. GitHub REST API — *Copilot usage metrics* — https://docs.github.com/en/enterprise-cloud@latest/rest/copilot/copilot-usage-metrics
11. GitHub MCP Server — *Policies and Governance* — https://github.com/github/github-mcp-server/blob/main/docs/policies-and-governance.md
12. Microsoft Learn — *Admin controls for GitHub Copilot (Visual Studio)* — https://learn.microsoft.com/visualstudio/ide/visual-studio-github-copilot-admin
