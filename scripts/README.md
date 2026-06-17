# `scripts/` — Sync-CopilotIULB.ps1

Script PowerShell per sincronizzare in modo **idempotente** gli **Individual User‑Level Budget (IULB)** Copilot di un'Enterprise GitHub usando gli **Enterprise Teams** come fonte di verità.

> ⚠️ **Private Preview**. Lo script usa il contratto API del programma **User‑Level Budgets — Private Preview** (vedi `docs/user-level-budgets-guide 4.pdf`). Le API pubbliche su `docs.github.com` descrivono un contratto diverso (`ai_credits` / `ProductPricing` / `budget_entity_name`) che **non funziona** sulle enterprise non ancora migrate alla GA. Differenze chiave rispetto alla doc pubblica:
>
> | Campo | Doc pubblica (GA) | Private Preview (lo script usa questo) |
> |---|---|---|
> | `X-GitHub-Api-Version` | `2026-03-10` | `2022-11-28` |
> | `budget_type` | `ProductPricing` | `BundlePricing` |
> | `budget_product_sku` | `ai_credits` | `premium_requests` |
> | Universal scope | `enterprise` | `multi_user_customer` |
> | User login (POST) | `budget_entity_name` | `user` |
> | Filtro GET per utente | `?scope=user` | `?user=<login>&budgetTarget=premium_requests` |
>
> Se la tua enterprise NON è nel Private Preview, riceverai `404 Not Found` sulle POST. In tal caso devi essere abilitato al programma — chiedere al tuo GitHub account team.

> Per il contesto strategico completo (perché ULB / Cost Center / Enterprise Budget, sizing, troubleshooting) leggere prima [`../GHE-Copilot-UserLevelBudget-Management.md`](../GHE-Copilot-UserLevelBudget-Management.md).

---

## 1. Cosa fa lo script

Per ogni riga del CSV in input (`enterprise_team_name, amount`):

1. **Risolve lo slug** dell'enterprise team (lookup per nome, accetta anche lo slug `ent:…`).
2. **Elenca i membri** del team via REST API.
3. Costruisce la mappa `desired: user → (team, amount)`.
4. Per ogni utente desiderato:
   - **CREATE** IULB user‑scope `premium_requests` se non esiste (`POST /enterprises/{ent}/settings/billing/budgets` con `budget_scope: user`, `user: <login>`, `budget_type: BundlePricing`, `budget_product_sku: premium_requests`).
   - **UPDATE** se l'amount è diverso (default ON; disabilitabile con `-NoUpdate`).
   - **SKIP** se l'amount è già allineato.
5. **DELETE** ogni IULB esistente di un utente che **non è in nessun team** presente nel CSV (default ON; disabilitabile con `-NoDelete`).
6. **Esporta** lo stato finale dei budget in CSV con colonne:
   `username, enterprise_team_name, amount`.

> ℹ️ I budget IULB sono **anonimi**: l'API GitHub non ha un campo "nome" e nella UI vengono mostrati come `User <login>` (una riga per utente). Il **team** è invece l'identificatore logico che lega un gruppo di utenti allo stesso amount.

---

## 2. Prerequisiti

| Requisito | Dettaglio |
|---|---|
| **Enterprise nel Private Preview** | L'enterprise deve essere stata abilitata al programma "User‑Level Budgets — Private Preview". Senza questo, le POST restituiscono `404`. |
| **AI Controls — Premium request paid overages: ON** | Enterprise → Settings → AI Controls → Copilot → *Premium request paid overages*. Senza questo, gli IULB non hanno effetto. |
| **Nessun budget enterprise `premium_requests = $0`** | Un budget enterprise a $0 sui premium_requests blocca tutto, indipendentemente dagli IULB. Va rimosso o portato a un valore positivo. |
| PowerShell | **7+** (`pwsh`). Funziona su Windows / macOS / Linux. |
| Token | **Classic PAT** (fine‑grained PAT **non** supportato). |
| Scope del PAT | `manage_billing:enterprise` **+** `read:enterprise`. |
| Ruolo dell'utente del PAT | **Enterprise Owner** o **Billing Manager**. |
| Connettività | Verso `api.github.com` (GHE.com: `api.<SUBDOMAIN>.ghe.com`). |
| Enterprise Teams pre‑esistenti | Lo script **non li crea**. Vanno creati prima dalla UI (Enterprise → People → Enterprise teams) o via REST `POST /enterprises/{ent}/teams`. |

---

## 3. Variabili d'ambiente

| Variabile | Obbligatoria | Esempio | Note |
|---|---|---|---|
| `GH_ENTERPRISE_TOKEN` | ✅ | `ghp_xxxxxxxx…` | Classic PAT |
| `GH_ENTERPRISE` | ✅ (o `-Enterprise`) | `acme-corp` | Slug dell'enterprise (visibile nell'URL `github.com/enterprises/<slug>`) |
| `GH_API_BASE` | Solo su GHE.com | `https://api.acme.ghe.com` | Default: `https://api.github.com` |

---

## 4. Formato CSV di input

File esempio: [`teams-budgets.csv`](./teams-budgets.csv)

```csv
enterprise_team_name,amount
budget_100_enterprise_team,100
budget_300_enterprise_team,300
budget_500_enterprise_team,500
```

Regole:

- `enterprise_team_name` — nome **visualizzato** del team (case‑insensitive). Accetta anche lo slug `ent:…`.
- `amount` — intero in **dollari interi**, applicato uguale a **tutti** i membri del team.
- Se un utente appartiene a **più team** presenti nel CSV ⇒ warning a console + vince l'**ultima riga** del CSV.

---

## 5. CSV di output

A fine esecuzione viene scritto un file con lo **stato finale** dei budget di tutti gli utenti gestiti.

- Path default: `budget-state-yyyyMMdd-HHmm.csv` nella stessa cartella del CSV input (timestamp con precisione al minuto).
- Override con `-OutputCsvPath ./percorso/file.csv`.
- Colonne: `username, enterprise_team_name, amount`.
- Encoding: **UTF‑8** (con BOM, default di `Export-Csv` su PowerShell 7).

Esempio:

```csv
"username","enterprise_team_name","amount"
"alice","budget_300_enterprise_team","300"
"bob","budget_500_enterprise_team","500"
"carla","budget_300_enterprise_team","300"
```

> Se viene usato `-NoDelete`, eventuali IULB "orfani" (utenti non più in alcun team del CSV) compaiono nel report con `enterprise_team_name` **vuoto**, in modo da poterli identificare ed eventualmente rimuovere a mano.

---

## 6. Parametri dello script

| Parametro | Tipo | Default | Descrizione |
|---|---|---|---|
| `-CsvPath` | string | — *(obbligatorio)* | Path al CSV di input |
| `-OutputCsvPath` | string | `budget-state-<yyyyMMdd-HHmm>.csv` | Path al CSV di output |
| `-Enterprise` | string | `$env:GH_ENTERPRISE` | Slug enterprise |
| `-ApiBase` | string | `$env:GH_API_BASE` o `https://api.github.com` | Base URL API (GHE.com: `https://api.<SUBDOMAIN>.ghe.com`) |
| `-NoUpdate` | switch | off | Non aggiorna i budget esistenti con amount diverso |
| `-NoDelete` | switch | off | Non rimuove i budget orfani (utenti fuori CSV) |
| `-WhatIf` | switch | off | Dry‑run: stampa cosa farebbe, non chiama API mutanti |
| `-Verbose` | switch | off | Output più verboso (eredita da `CmdletBinding`) |

---

## 7. Esempi di uso

### 7.1 Dry‑run (consigliato come primo passo)

```powershell
$env:GH_ENTERPRISE_TOKEN = '<classic-pat>'
$env:GH_ENTERPRISE       = 'pamontag-ghe-emu'
$env:GH_API_BASE         = 'https://api.pamontag-ghe-emu.ghe.com'   # solo per GHE.com

./Sync-CopilotIULB.ps1 -CsvPath ./teams-budgets.csv -WhatIf
```

Output tipico:

```
==> Leggo CSV: ./teams-budgets.csv
==> Recupero elenco enterprise teams da GitHub
    3 enterprise teams trovati
==> Team 'budget_100_enterprise_team' (slug=ent:budget_100_enterprise_team) -> $100 per membro
    2 membri
What if: CREATE IULB user=alice amount=$100
What if: CREATE IULB user=bob   amount=$100
==> Team 'budget_300_enterprise_team' (slug=ent:budget_300_enterprise_team) -> $300 per membro
    1 membri
What if: CREATE IULB user=carla amount=$300
…
Riepilogo: created=3 updated=0 skipped=0 deleted=0
Stato finale esportato in: ./budget-state-20260609-1010.csv
```

### 7.2 Apply reale

```powershell
./Sync-CopilotIULB.ps1 -CsvPath ./teams-budgets.csv `
                       -OutputCsvPath ./budgets-state.csv
```

### 7.3 Solo create + skip (non tocco budget esistenti)

```powershell
./Sync-CopilotIULB.ps1 -CsvPath ./teams-budgets.csv -NoUpdate -NoDelete
```

### 7.4 In CI (GitHub Actions, runner self‑hosted dentro la rete corporate)

```yaml
name: Sync Copilot IULB
on:
  push:
    paths: [ scripts/teams-budgets.csv ]
  workflow_dispatch:

jobs:
  sync:
    runs-on: [self-hosted, ghe-admin]
    steps:
      - uses: actions/checkout@v4
      - name: Sync IULB
        shell: pwsh
        env:
          GH_ENTERPRISE_TOKEN: ${{ secrets.GH_ENTERPRISE_BILLING_PAT }}
          GH_ENTERPRISE:       ${{ vars.GH_ENTERPRISE_SLUG }}
          GH_API_BASE:         ${{ vars.GH_API_BASE }}
        run: |
          ./scripts/Sync-CopilotIULB.ps1 `
            -CsvPath ./scripts/teams-budgets.csv `
            -OutputCsvPath ./reports/budgets-state.csv
      - uses: actions/upload-artifact@v4
        with:
          name: budgets-state
          path: ./reports/budgets-state.csv
```

> Il PAT deve risiedere in **GitHub secret di Enterprise** (Enterprise → Settings → Secrets) o in Azure Key Vault recuperato tramite OIDC federation. **Non** committarlo nel repo.

---

## 8. Matrice di decisione delle azioni

| Utente è in un team del CSV? | IULB esistente? | Amount uguale? | `-NoUpdate` | Azione |
|---|---|---|---|---|
| ✅ Sì | ❌ No | — | — | **CREATE** |
| ✅ Sì | ✅ Sì | ✅ Sì | — | **SKIP** |
| ✅ Sì | ✅ Sì | ❌ No | off (default) | **UPDATE** |
| ✅ Sì | ✅ Sì | ❌ No | on | **KEEP** (warning) |
| ❌ No | ✅ Sì | — | `-NoDelete` off (default) | **DELETE** |
| ❌ No | ✅ Sì | — | `-NoDelete` on | **KEEP-ORPHAN** (warning + appare nel CSV di output con team vuoto) |

---

## 9. Endpoint REST GitHub usati

> Tutti gli endpoint sono nella forma `POST/GET/PATCH/DELETE /enterprises/{ent}/settings/billing/budgets[/{id}]`.
> Header obbligatori: `Authorization: Bearer <classic PAT>`, `Accept: application/vnd.github+json`, `X-GitHub-Api-Version: 2022-11-28`.

| Operazione | Endpoint | Note |
|---|---|---|
| Lista enterprise teams | `GET /enterprises/{ent}/teams` | Doc pubblica · classic PAT con `read:enterprise` |
| Membri di un enterprise team | `GET /enterprises/{ent}/teams/{slug}/memberships` | Doc pubblica · classic PAT con `read:enterprise` |
| Lista tutti i budget | `GET /enterprises/{ent}/settings/billing/budgets` | Private Preview · lo script filtra `budget_scope=user` + `budget_product_sku=premium_requests` |
| Crea IULB | `POST /enterprises/{ent}/settings/billing/budgets` | Private Preview · payload: `{ budget_scope: "user", user: "<login>", budget_type: "BundlePricing", budget_product_sku: "premium_requests", budget_amount: N, prevent_further_usage: true, budget_alerting: { will_alert: false, alert_recipients: [] } }` |
| Aggiorna IULB | `PATCH /enterprises/{ent}/settings/billing/budgets/{id}` | Private Preview · payload minimale: `{ budget_amount: N }` |
| Elimina IULB | `DELETE /enterprises/{ent}/settings/billing/budgets/{id}` | Private Preview · l'utente torna alla universal |
| Crea universal budget (riferimento, non usato dallo script) | `POST .../budgets` con `budget_scope: "multi_user_customer"` | Private Preview · vedi `docs/user-level-budgets-guide 4.pdf` p.2 |

Riferimento autoritativo dei payload del Private Preview: **`../docs/user-level-budgets-guide 4.pdf`**.

---

## 10. Troubleshooting

| Sintomo | Probabile causa | Rimedio |
|---|---|---|
| `POST .../budgets failed: 404 (Not Found)` | L'enterprise **non è abilitata al Private Preview** OPPURE l'API version / payload non sono quelli del Preview | 1) Chiedi al GitHub account team di essere inseriti nel Private Preview "User‑Level Budgets". 2) Verifica che lo script stia inviando `budget_type: BundlePricing`, `budget_product_sku: premium_requests`, `user: <login>` (non `budget_entity_name`) con header `X-GitHub-Api-Version: 2022-11-28`. |
| Budget creato ma l'utente è comunque bloccato | "Premium request paid overages" disabilitato in AI Controls **oppure** esiste un budget enterprise `premium_requests = $0` che blocca tutto | Enterprise → Settings → AI Controls → Copilot → abilita *Premium request paid overages*; cerca e rimuovi/aumenta eventuali budget enterprise a `$0`. Vedi PDF p.6. |
| `409 Conflict` creando un universal budget | Esiste già un `multi_user_customer` budget (solo uno per enterprise) | Usa PATCH sull'ID esistente invece di POST. |
| `GitHub API GET /enterprises/.../teams failed: 404` | `GH_ENTERPRISE` errato oppure utente non è enterprise admin | Verifica lo slug nell'URL `github.com/enterprises/<slug>` |
| `GitHub API ... failed: 403` | Token non è classic PAT, scope mancante, o utente non admin/billing manager | Genera classic PAT con `manage_billing:enterprise` + `read:enterprise` |
| `Enterprise team non trovato: '<nome>'` | Nome del team errato nel CSV (case‑insensitive ma il nome deve esistere) | Apri UI Enterprise → People → Enterprise teams; copia il nome esatto, oppure usa lo slug `ent:…` |
| Lista membri vuota anche se il team ne ha | Token senza `read:enterprise` o team SCIM/IdP non ancora sincronizzato | Aggiungi scope; aspetta sync IdP |
| Voglio cancellare un budget orfano ma `-NoDelete` è abilitato | (volutamente) | Rimuovere `-NoDelete` o cancellarlo manualmente via UI / API |
| Vedo doppi warning di "Utente presente in più team" | Lo stesso utente è membro di team diversi citati nel CSV | Riorganizza la gerarchia dei team o togli un team dal CSV |

---

## 11. Limiti noti

- **Private Preview**: il contratto API può cambiare (la GA pubblica usa già `ai_credits` / `ProductPricing` / `budget_entity_name`). Rivedere lo script quando la feature passa in GA e l'enterprise viene migrata.
- Una sola **universal budget** (`multi_user_customer`) per enterprise. Lo script gestisce solo gli IULB user‑scope, non l'universal.
- **Non gestisce** il **Cost Center** (`cc-power-users`). Se nello scenario serve la **Cost Center Exclusion**, popolarlo separatamente.
- **Non crea** Enterprise Teams: devono esistere prima (idealmente popolati via SCIM dall'IdP).
- I budget IULB **non hanno un nome** lato GitHub (l'API non lo accetta e la UI li mostra come `User <login>`). L'identificatore logico del gruppo è l'enterprise team.
- Il `per_page` massimo dell'endpoint `GET budgets` è **10** (documentato): la paginazione è obbligatoria; lo script la implementa già.
- `prevent_further_usage` per scope `user` è **forzato a `true`** (gli ULB sono sempre hard‑stop).
- Se uno stesso utente è membro di **più team** citati nel CSV, lo script emette un warning e vince l'ultima riga del CSV.

---

## 12. File correlati

| File | Scopo |
|---|---|
| [`Sync-CopilotIULB.ps1`](./Sync-CopilotIULB.ps1) | Script principale |
| [`teams-budgets.csv`](./teams-budgets.csv) | CSV di esempio (input) |
| [`power-users.csv`](./power-users.csv) | **Legacy** — vecchio formato `user_login, budget_amount` (non più usato dallo script) |
| [`../GHE-Copilot-UserLevelBudget-Management.md`](../GHE-Copilot-UserLevelBudget-Management.md) | Documentazione strategica completa (UULB / IULB / Cost Center / Enterprise Budget) |
