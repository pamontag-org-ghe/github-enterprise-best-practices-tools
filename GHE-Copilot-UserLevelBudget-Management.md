# Gestire i Budget Copilot a livello Enterprise (UULB, IULB, Cost Center) — Guida operativa

> Scope: questa guida descrive come configurare e gestire i **budget Copilot Usage‑Based Billing (UBB)** in un'Enterprise GitHub, in particolare:
> - **Universal User‑Level Budget (UULB)** — il default applicato a tutti gli utenti con licenza.
> - **Individual User‑Level Budget (IULB)** — l'override per i singoli utenti "power user" che possono attingere di più dal pool condiviso.
> - **Enterprise Budget** — il backstop di sicurezza per le spese metered.
> - **Cost Center Budget + Cost Center Exclusion** — l'unico meccanismo che permette ad un gruppo selezionato di utenti di **sforare il pool** in modalità metered quando l'enterprise budget è a zero.
>
> Riferimenti principali (letti e verificati):
> - GitHub Blog — [GitHub Copilot is moving to usage-based billing](https://github.blog/news-insights/company-news/github-copilot-is-moving-to-usage-based-billing/)
> - GitHub Docs — [Budgets for usage-based billing](https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/billing/budgets-for-usage-based-billing)
> - GitHub Docs — [Getting started with budget controls](https://docs.github.com/en/enterprise-cloud@latest/copilot/tutorials/budgets/getting-started-with-budget-controls)
> - GitHub Docs — [Optimizing your budget configuration](https://docs.github.com/en/enterprise-cloud@latest/copilot/tutorials/budgets/optimizing-your-budget-configuration)
> - GitHub Docs — [REST API · Budgets](https://docs.github.com/en/enterprise-cloud@latest/rest/billing/budgets?apiVersion=2026-03-10)
> - Sam Q Bush — [Managing Copilot usage-based billing (Copilot Adoption)](https://samqbush.github.io/copilot-adoption/cost-management/)
> - Microsoft Asia Developer GBB — [UBB v2 Scenarios · Budget Pipeline (diagramma)](https://white-cliff-095e8700f.7.azurestaticapps.net/ubb-scenarios-v2-diagram.html)
> - GitHub WAF — [Managing AI credits and operating model](https://wellarchitected.github.com/library/governance/recommendations/managing-ai-credits/)

---

## 0. Riepilogo dello scenario da implementare

| # | Requisito | Strumento GitHub che lo realizza |
|---|---|---|
| 1 | Ho `X` utenti con licenza **Copilot Business** ⇒ pool condiviso `= X × $30` (promo Jun–Aug 2026; dopo: `X × $19`) | Pool automatico (entitlement per‑licenza) |
| 2 | Voglio impostare un **UULB di default a $30** per tutti gli utenti | **Universal user‑level budget** sull'Enterprise |
| 3 | Voglio assegnare un **IULB > $30** ad un sotto‑insieme di utenti (power user) che possono attingere di più dal pool | **Individual user‑level budget** (1 per utente), gestito via API/script |
| 4 | Voglio impedire che l'enterprise globale paghi metered una volta esaurito il pool | **Enterprise budget = $0** con `prevent_further_usage = true` |
| 5 | Voglio consentire ad un gruppo specifico di utenti di sforare in metered anche dopo che il pool è vuoto | **Cost Center** con i power user + **Cost Center Exclusion** + Cost Center budget proprio |

**Nota sull'ipotesi UULB = $30**: nella documentazione ufficiale GitHub si raccomanda di impostare la UULB **sopra** il valore di licenza ($19/$30 promo) per permettere al pooling di funzionare. Impostarla a esattamente $30 limita ogni utente al proprio entitlement e neutralizza il pooling: i power user verranno bloccati prima ancora che il pool sia esaurito, mentre i light user lasceranno crediti inutilizzati. È una scelta legittima se l'obiettivo è "ognuno spende solo ciò che paga", ma va fatta consapevolmente. Vedi §3.3.

---

## 1. Concetti fondamentali (leggere prima di toccare la UI)

### 1.1 I quattro controlli di budget

Tabella sintetica (fonte: [Budgets for usage-based billing — How the controls compare](https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/billing/budgets-for-usage-based-billing#how-the-controls-compare)):

| Controllo | Cosa limita | Quando è attivo | Scope | Hard stop? |
|---|---|---|---|---|
| **Universal User‑Level Budget (UULB)** | Consumo totale di AI Credits per ogni singolo utente | **Sempre** (pool + metered) | Per‑utente, default per tutti | **Sempre** (no toggle) |
| **Individual User‑Level Budget (IULB)** | Consumo totale di uno specifico utente (sovrascrive la UULB) | **Sempre** (pool + metered) | Per‑utente nominale | **Sempre** (no toggle) |
| **Cost Center budget** | Spese metered di un gruppo di utenti/org | **Solo dopo** esaurimento pool | Per‑cost‑center | Solo se `prevent_further_usage = true` ("Stop usage when budget limit is reached") |
| **Enterprise budget** | Spese metered totali enterprise | **Solo dopo** esaurimento pool | Enterprise‑wide | Solo se `prevent_further_usage = true` |

Punti chiave da memorizzare:

- **Le ULB sono *sempre* hard stop**: un IULB di `$0` blocca immediatamente l'utente.
- **Enterprise budget e Cost Center budget sono "alert‑only" di default**; bisogna esplicitamente attivare `prevent_further_usage = true` (o "Stop usage when budget limit is reached" nella UI). Senza questo flag continuano ad accumulare addebiti oltre la soglia.
- L'Enterprise budget **non** è il tetto della bolletta mensile: è solo il tetto del **metered overage** *oltre* il costo delle licenze. Costo licenze + Enterprise budget = tetto massimo reale della bolletta.

### 1.2 Flusso di valutazione di una richiesta (riepilogo)

Quando un utente effettua una chiamata Copilot che consuma AI Credits, GitHub valuta in quest'ordine (riferimento: [diagramma UBB v2](https://white-cliff-095e8700f.7.azurestaticapps.net/ubb-scenarios-v2-diagram.html) e [How billing flows through budgets](https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/billing/budgets-for-usage-based-billing#how-billing-flows-through-budgets)):

```mermaid
flowchart TD
    A[Richiesta AI Credit-consuming] --> B{ULB esaurita?<br/>(IULB se presente,<br/>altrimenti UULB)}
    B -- Sì --> X[🚫 USER BLOCKED]
    B -- No --> C{Pool condiviso<br/>ha crediti?}
    C -- Sì --> S[✅ Servita dal pool<br/>costo $0]
    C -- No --> D{Utente in<br/>Cost Center?}
    D -- Sì --> E{Cost Center<br/>budget OK?}
    E -- Sì --> M1[💲 Metered<br/>via Cost Center]
    E -- No, stop_usage=on --> X
    E -- No, stop_usage=off --> M1
    D -- No --> F{Enterprise<br/>budget OK?}
    F -- Sì --> M2[💲 Metered<br/>via Enterprise]
    F -- No, stop_usage=on --> X
    F -- No, stop_usage=off --> M2
```

**Conseguenze pratiche per il nostro scenario:**

- Bloccare l'enterprise dal metered = mettere **Enterprise budget = $0 con `prevent_further_usage = true`**. Senza Cost Center, *qualsiasi* utente viene bloccato appena il pool finisce.
- Per permettere a un sottoinsieme di utenti di continuare in metered, **devono appartenere a un Cost Center con esclusione attiva** (Cost Center Exclusion). In tal modo la loro spesa metered non viene conteggiata contro l'Enterprise budget e l'utente non viene bloccato dal cap enterprise.

### 1.3 Avvertenza importante sulla "lowest remaining headroom wins"

Da [How user-level budgets and spending limits interact](https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/billing/budgets-for-usage-based-billing#how-user-level-budgets-and-spending-limits-interact):

> Whichever budget has the least capacity remaining blocks the user first, regardless of what other budgets still have available.

Quindi:
- Se un utente ha IULB `$300` ma Enterprise budget residuo è `$10`, l'utente viene bloccato a `$10` (a meno che non sia in un Cost Center *escluso*).
- È **il Cost Center Exclusion** che taglia fuori l'Enterprise budget dal calcolo per quel gruppo.

---

## 2. Architettura consigliata per lo scenario richiesto

### 2.1 Schema logico

```mermaid
flowchart LR
    subgraph ENT[Enterprise Copilot Business · X utenti]
        UULB[Universal ULB = $30<br/>hard stop, applica a tutti]
        EB[Enterprise Budget = $0<br/>prevent_further_usage = true<br/>blocca metered globalmente]
    end

    subgraph CCP[Cost Center 'cc-power-users']
        direction TB
        CCB[CC Budget = $N<br/>prevent_further_usage = true<br/>EXCLUDE from Enterprise budget]
        U1[power-user-1<br/>IULB = $300]
        U2[power-user-2<br/>IULB = $500]
        U3[power-user-3<br/>IULB = $300]
    end

    subgraph REST[Resto degli utenti]
        N1[normal-user-1<br/>solo UULB $30]
        N2[normal-user-2<br/>solo UULB $30]
    end

    UULB -.applica a.-> U1
    UULB -.applica a.-> U2
    UULB -.applica a.-> U3
    UULB -.applica a.-> N1
    UULB -.applica a.-> N2
    U1 -.IULB override.-> U1
    U2 -.IULB override.-> U2
    U3 -.IULB override.-> U3
    EB -.cap metered.-> N1
    EB -.cap metered.-> N2
    CCB -.cap metered.-> U1
    CCB -.cap metered.-> U2
    CCB -.cap metered.-> U3
```

### 2.2 Comportamento risultante

| Utente | Pool attivo | Pool esaurito |
|---|---|---|
| `normal-user-*` (solo UULB $30) | Pesca dal pool fino a $30 personali. | UULB li lascerebbe andare in metered, ma l'**Enterprise budget = $0 con stop usage** li blocca subito. |
| `power-user-*` (IULB + Cost Center escluso) | Pesca dal pool fino al proprio IULB ($300, $500…). | Continua in metered fino al Cost Center budget; **l'Enterprise budget non li ferma** perché il Cost Center è in **Cost Center Exclusion**. |

### 2.3 "Posso usare gli Enterprise Team per assegnare budget?"

**No.** I budget Copilot hanno solo questi `budget_scope` (vedi [REST API · Budgets](https://docs.github.com/en/enterprise-cloud@latest/rest/billing/budgets?apiVersion=2026-03-10#create-a-budget)):

```
enterprise · organization · repository · cost_center · multi_user_customer · user
```

Non esiste `team` né `enterprise_team`. La granularità "gruppo di utenti" si ottiene **solo con un Cost Center** (o creando N IULB individuali).

### 2.4 Strategia consigliata per "censire" il gruppo dei power user

Le opzioni realistiche sono tre. Quella consigliata è la **C**.

| Opzione | Pro | Contro |
|---|---|---|
| **A. Gestione manuale via UI** (un IULB alla volta, cost center popolato a mano) | Zero codice | Non scala oltre poche decine di utenti, errore umano, nessun audit trail riproducibile |
| **B. Solo file CSV con elenco utenti** (`user_login, budget_amount`) | Estremamente semplice | Doppia fonte di verità: l'elenco "chi è power user" vive in due posti (IdP/team + CSV); il CSV va manutenuto manualmente ogni volta che cambia un membro |
| **C. ✅ CSV "team → budget" + Enterprise Teams come fonte di verità degli utenti** | I membri li gestisce l'IdP via SCIM → Enterprise Team; il CSV diventa un piccolo file di **policy** ("a questo team applico X $"); auto‑allineamento agli ingressi/uscite | Servono Enterprise Teams creati e popolati dall'IdP |

**Schema operativo opzione C:**

1. Si creano uno o più **Enterprise Team** (Enterprise → People → Enterprise teams), idealmente sincronizzati da un gruppo IdP (Entra ID / Okta) tramite SCIM. Esempi di naming:
   - `budget_100_enterprise_team` — utenti che ricevono $100 al mese
   - `budget_300_enterprise_team` — power user $300
   - `budget_500_enterprise_team` — power user top $500
2. Un file `scripts/teams-budgets.csv` in repo, formato:
   ```csv
   enterprise_team_name,amount
   budget_100_enterprise_team,100
   budget_300_enterprise_team,300
   budget_500_enterprise_team,500
   ```
   - `enterprise_team_name` è il nome del team su GitHub.
   - `amount` è applicato uguale a **tutti** i membri di quel team.
   - I budget IULB **non hanno un nome** lato GitHub (l'API non lo accetta e la UI li mostra come `User <login>`). L'identificatore logico del gruppo è l'enterprise team stesso.
3. PR per ogni modifica al CSV (revisione + audit).
4. Workflow (o esecuzione manuale) che invoca lo script `Sync-CopilotIULB.ps1` (vedi §5): per ogni team del CSV legge l'elenco dei membri da GitHub e applica le operazioni CRUD sugli IULB.
5. Lo stesso script aggiorna la membership del Cost Center `cc-power-users` (opzionale — vedi §5.6).

> 💡 Il CSV non contiene più nomi di persone: è un piccolo file di **policy** stabile. Quando entra/esce un utente da un team (ad es. via Entra ID), lo script lo recepisce automaticamente alla prossima esecuzione, creando o rimuovendo l'IULB senza modifiche al CSV.

---

## 3. Setup passo‑passo

### 3.1 Step 1 — Universal User‑Level Budget (UULB)

**UI** — Enterprise → Settings → Billing → Budgets and alerts → **New budget**

| Campo | Valore |
|---|---|
| Budget type | Per‑user spending limit (Universal) |
| Product | **GitHub Copilot — AI Credits** |
| Amount | `$30` (o ≥ entitlement per‑licenza; vedi 3.3) |
| Stop usage when budget limit is reached | **(forzato a ON per gli ULB; non disattivabile)** |
| Alert thresholds | 75% / 90% |

Doc: [Step 1 — Set a universal user‑level budget](https://docs.github.com/en/enterprise-cloud@latest/copilot/tutorials/budgets/getting-started-with-budget-controls#step-1-set-a-universal-user-level-budget).

**REST API** (`X-GitHub-Api-Version: 2026-03-10`):

```bash
curl -L -X POST \
  -H "Accept: application/vnd.github+json" \
  -H "Authorization: Bearer $TOKEN" \
  -H "X-GitHub-Api-Version: 2026-03-10" \
  https://api.github.com/enterprises/$ENTERPRISE/settings/billing/budgets \
  -d '{
    "budget_scope": "enterprise",
    "budget_entity_name": "",
    "budget_type": "ProductPricing",
    "budget_product_sku": "ai_credits",
    "budget_amount": 30,
    "prevent_further_usage": true,
    "budget_alerting": {
      "will_alert": true,
      "alert_recipients": ["enterprise-admin", "billing-manager"]
    }
  }'
```

> **Su GHE.com (data residency)**: sostituisci `api.github.com` con `api.SUBDOMAIN.ghe.com` (es. `api.acme.ghe.com`).

### 3.2 Step 2 — Enterprise Budget = $0 con Stop usage (blocca metered globale)

Questo è il "backstop a zero" che impedisce qualunque spesa metered a tutti gli utenti **che non appartengono a un Cost Center escluso**.

**UI** — Enterprise → Settings → Billing → Spending limits → **GitHub Copilot — AI Credits**

| Campo | Valore |
|---|---|
| Spending limit | `$0` |
| Stop usage when budget limit is reached | **ON** (obbligatorio) |

Doc: [Step 3 — Set an enterprise spending limit](https://docs.github.com/en/enterprise-cloud@latest/copilot/tutorials/budgets/getting-started-with-budget-controls#step-3-set-an-enterprise-spending-limit) · [Step 4 — Enable "Stop usage when budget limit is reached"](https://docs.github.com/en/enterprise-cloud@latest/copilot/tutorials/budgets/getting-started-with-budget-controls#step-4-enable-stop-usage-when-budget-limit-is-reached-on-every-spending-limit).

**REST API**:

```bash
curl -L -X POST \
  -H "Accept: application/vnd.github+json" \
  -H "Authorization: Bearer $TOKEN" \
  -H "X-GitHub-Api-Version: 2026-03-10" \
  https://api.github.com/enterprises/$ENTERPRISE/settings/billing/budgets \
  -d '{
    "budget_scope": "enterprise",
    "budget_entity_name": "",
    "budget_type": "ProductPricing",
    "budget_product_sku": "ai_credits",
    "budget_amount": 0,
    "prevent_further_usage": true,
    "budget_alerting": {
      "will_alert": true,
      "alert_recipients": ["enterprise-admin", "billing-manager"]
    }
  }'
```

> ⚠️ **Importante**: la policy "**AI credit paid usage**" (Enterprise → Policies → Copilot) deve restare **abilitata**, altrimenti nemmeno i Cost Center esclusi potranno andare in metered. Il blocco globale lo facciamo via Enterprise budget = $0, non disattivando la policy. Vedi nota nel paragrafo "How billing flows through budgets" della doc ufficiale.

### 3.3 Sizing della UULB — perché $30 è una scelta "stretta"

Riprendendo l'analisi della [Path B — Low UULB, proactive overrides](https://samqbush.github.io/copilot-adoption/cost-management/#path-b-low-uulb-proactive-overrides):

> Capping at exactly 1× the per-license value defeats the purpose of pooling. Heavy users get blocked while light users waste credits. 1.5–2× is the sweet spot.

Esempio con 100 utenti Business durante la promo:

| Configurazione | UULB | Pool | Tetto teorico autorizzato | Realtà tipica |
|---|---|---|---|---|
| 1× entitlement | $30 | $3.000 | $3.000 | Power user bloccati a $30, ~30% pool inutilizzato |
| **2× entitlement (consigliato)** | $60 | $3.000 | $6.000 | I light user finanziano i power user; overage massimo = $3.000, coperto dal CC budget |
| Alto + override reattivi (Path A) | $500 | $3.000 | $50.000 | IULB rari, ma serve enterprise backstop molto rigido |

**Raccomandazione**: se il vincolo organizzativo è davvero "nessuno spende più della sua licenza", allora UULB = $30 va bene **e** gli IULB diventano il meccanismo per allargare la spesa SOLO ai power user identificati. Se invece l'obiettivo è massimizzare l'utilizzo del pool, alza la UULB a $45–$60 e tieni gli IULB per gli outlier.

### 3.4 Step 3 — Cost Center per i power user con Exclusion

#### 3.4.1 Creare il Cost Center

**UI** — Enterprise → Settings → Billing → Cost centers → **New cost center**

| Campo | Valore |
|---|---|
| Name | `cc-power-users` |
| Resources (users) | gli utenti elencati nel CSV |

Doc: [About cost centers](https://docs.github.com/en/enterprise-cloud@latest/billing/concepts/cost-centers) · [Managing cost centers](https://docs.github.com/en/enterprise-cloud@latest/billing/how-tos/cost-centers/manage-cost-centers).

**REST API** (Cost Centers — endpoint `/enterprises/{enterprise}/settings/billing/cost-centers`):

```bash
# 1. crea il cost center
curl -L -X POST \
  -H "Authorization: Bearer $TOKEN" \
  -H "X-GitHub-Api-Version: 2026-03-10" \
  https://api.github.com/enterprises/$ENTERPRISE/settings/billing/cost-centers \
  -d '{"name":"cc-power-users"}'

# 2. aggiungi un utente al cost center
curl -L -X POST \
  -H "Authorization: Bearer $TOKEN" \
  -H "X-GitHub-Api-Version: 2026-03-10" \
  https://api.github.com/enterprises/$ENTERPRISE/settings/billing/cost-centers/$CC_ID/resource \
  -d '{"users":["alice","bob","carla"]}'
```

#### 3.4.2 Attivare Cost Center Exclusion

**UI** — Enterprise → Settings → Billing → Spending limits → modifica l'Enterprise spending limit → spunta `Exclude this cost center from the enterprise budget` per `cc-power-users`.

Doc di riferimento: [Cost center exclusion](https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/billing/budgets-for-usage-based-billing#cost-center-exclusion).

> A oggi (giugno 2026) l'Exclusion non è esposta in modo pulito via REST: va impostata dalla UI. Lascia un commento nel runbook operativo per ricordartelo.

#### 3.4.3 Cost Center budget (cap di sicurezza per il gruppo)

Anche il Cost Center deve avere il suo `prevent_further_usage = true`, altrimenti — pur essendo escluso — accumula addebiti senza limite.

```bash
curl -L -X POST \
  -H "Authorization: Bearer $TOKEN" \
  -H "X-GitHub-Api-Version: 2026-03-10" \
  https://api.github.com/enterprises/$ENTERPRISE/settings/billing/budgets \
  -d '{
    "budget_scope": "cost_center",
    "budget_entity_name": "cc-power-users",
    "budget_type": "ProductPricing",
    "budget_product_sku": "ai_credits",
    "budget_amount": 2000,
    "prevent_further_usage": true,
    "budget_alerting": {
      "will_alert": true,
      "alert_recipients": ["enterprise-admin"]
    }
  }'
```

### 3.5 Step 4 — Individual User‑Level Budgets per i power user

Una IULB per ciascun utente del CSV. L'API è la stessa di prima con `budget_scope: "user"`:

```bash
curl -L -X POST \
  -H "Authorization: Bearer $TOKEN" \
  -H "X-GitHub-Api-Version: 2026-03-10" \
  https://api.github.com/enterprises/$ENTERPRISE/settings/billing/budgets \
  -d '{
    "budget_scope": "user",
    "budget_entity_name": "alice",
    "budget_type": "ProductPricing",
    "budget_product_sku": "ai_credits",
    "budget_amount": 300,
    "prevent_further_usage": true,
    "budget_alerting": {
      "will_alert": true,
      "alert_recipients": ["enterprise-admin"]
    }
  }'
```

**Vincoli da ricordare** (fonte: [REST API · Create a budget](https://docs.github.com/en/enterprise-cloud@latest/rest/billing/budgets?apiVersion=2026-03-10#create-a-budget)):

- `budget_scope = user` ⇒ `budget_product_sku` **deve** essere `ai_credits` o `premium_requests`.
- `budget_scope = user` ⇒ `prevent_further_usage` **deve** essere `true` (gli ULB sono sempre hard stop).
- L'endpoint **non funziona** con fine‑grained PAT, GitHub App installation token, GitHub App user token. Serve un **classic PAT** (con scope `manage_billing:enterprise`) o un OAuth user token equivalente. Authenticated user deve essere **enterprise admin** o **billing manager**.

---

## 4. Riepilogo configurazione "to‑be" per lo scenario richiesto

| Layer | Tipo budget | Amount | Stop usage | Note |
|---|---|---|---|---|
| Enterprise | `enterprise` AI Credits | **$0** | ✅ ON | Blocca il metered per tutti i NON power user |
| Cost Center `cc-power-users` | `cost_center` AI Credits | $X (es. $2000) | ✅ ON | + flag **Exclude from enterprise budget** |
| Universal | `enterprise` user‑spending (UULB) AI Credits | $30 | ✅ ON (forzato) | Default per tutti gli utenti licenziati |
| Per power user | `user` AI Credits (IULB) | $300 / $500 / ... | ✅ ON (forzato) | Override della UULB; importi e team gestiti via `scripts/teams-budgets.csv` (§5) |

---

## 5. Script PowerShell — Sync idempotente IULB dagli Enterprise Teams

> Riferimento operativo completo: **[`scripts/README.md`](./scripts/README.md)**.
>
> ⚠️ **Private Preview**. Lo script implementa il contratto API del programma **User‑Level Budgets — Private Preview** (vedi [`docs/user-level-budgets-guide 4.pdf`](./docs/user-level-budgets-guide%204.pdf)). Differisce dalle API GA pubblicate su `docs.github.com` in 4 punti chiave: `X-GitHub-Api-Version: 2022-11-28`, `budget_type: BundlePricing`, `budget_product_sku: premium_requests`, login utente nel campo `user` (non `budget_entity_name`). Se l'enterprise non è abilitata al Private Preview le POST restituiscono `404` — chiedere al GitHub account team di essere abilitati.

### 5.1 File di input — `scripts/teams-budgets.csv`

```csv
enterprise_team_name,amount
budget_100_enterprise_team,100
budget_300_enterprise_team,300
budget_500_enterprise_team,500
```

- `enterprise_team_name` — nome (visualizzato) di un Enterprise Team già esistente.
- `amount` — intero in dollari, applicato a **tutti** i membri del team.

### 5.2 Comportamento dello script

Per ogni team del CSV lo script:
1. Risolve lo slug del team (`GET /enterprises/{ent}/teams`).
2. Legge i membri (`GET /enterprises/{ent}/teams/{slug}/memberships`).
3. Aggrega tutti gli utenti dei team in una mappa `desired: user → (team, amount)`. Se un utente compare in più team ⇒ warning + vince l'ultima riga.
4. Confronta con gli IULB esistenti (`GET /enterprises/{ent}/settings/billing/budgets?scope=user`) e applica:

| Stato utente in GitHub (IULB ai_credits) | Utente in qualche team del CSV? | Azione |
|---|---|---|
| **assente** | ✅ Sì | **CREATE** IULB con l'amount del team |
| **presente**, stesso amount | ✅ Sì | **SKIP** (idempotente) |
| **presente**, amount diverso | ✅ Sì | **UPDATE** (default) · **KEEP** se `-NoUpdate` |
| **presente** | ❌ No | **DELETE** (default) · **KEEP-ORPHAN** se `-NoDelete` |

A fine esecuzione esporta lo stato finale in CSV con colonne `username, enterprise_team_name, amount` (path default: `budget-state-yyyyMMdd-HHmm.csv`, override con `-OutputCsvPath`).

### 5.3 Prerequisiti

- **PowerShell 7+** (`pwsh`).
- **Classic PAT** con scope `manage_billing:enterprise` **+** `read:enterprise` (read:enterprise serve per leggere teams e memberships). Fine‑grained PAT **non** supportato.
- L'utente del PAT deve essere **enterprise admin** o **billing manager**.
- Variabili d'ambiente:
  - `GH_ENTERPRISE_TOKEN` — il PAT.
  - `GH_ENTERPRISE` — slug dell'enterprise (es. `acme-corp`).
  - `GH_API_BASE` — opzionale, default `https://api.github.com`; su **GHE.com** impostarla a `https://api.SUBDOMAIN.ghe.com`.
- Gli **Enterprise Teams** del CSV devono esistere (l'idea è che siano popolati via SCIM dall'IdP). Lo script **non li crea**.

### 5.4 Script — `scripts/Sync-CopilotIULB.ps1`

Lo script è versionato in **[`scripts/Sync-CopilotIULB.ps1`](./scripts/Sync-CopilotIULB.ps1)**. Per evitare doppia‑manutenzione del codice qui non lo replichiamo: per i dettagli operativi (parametri, esempi CI, troubleshooting) vedi **[`scripts/README.md`](./scripts/README.md)**.

Struttura interna (riassunto):

- `Invoke-GhApi` — wrapper unico per le chiamate REST con retry/error‑surfacing.
- `Get-AllEnterpriseTeams` — paginazione su `GET /enterprises/{ent}/teams`.
- `Resolve-TeamSlug` — lookup case‑insensitive per nome, fallback su slug `ent:…`.
- `Get-TeamMembers` — paginazione su `GET /enterprises/{ent}/teams/{slug}/memberships`.
- `Get-AllUserBudgets` — paginazione su `GET .../budgets?scope=user` filtrata su `ai_credits`.
- `New-UserBudget` / `Update-UserBudget` / `Remove-UserBudget` — wrappers `POST` / `PATCH` / `DELETE`.
- `Main` — costruisce la mappa `desired` aggregando i membri di tutti i team, riconcilia con i budget esistenti, esporta lo stato finale in CSV.

### 5.5 Uso tipico

```powershell
# Variabili d'ambiente (in ~/.profile / pipeline secret)
$env:GH_ENTERPRISE_TOKEN = '<classic PAT manage_billing:enterprise + read:enterprise>'
$env:GH_ENTERPRISE       = 'acme-corp'
# Solo per GHE.com data residency:
$env:GH_API_BASE         = 'https://api.acme.ghe.com'

# Dry run
./scripts/Sync-CopilotIULB.ps1 -CsvPath ./scripts/teams-budgets.csv -WhatIf

# Apply (default: aggiorna budget con amount diverso, cancella orfani)
./scripts/Sync-CopilotIULB.ps1 -CsvPath ./scripts/teams-budgets.csv `
                               -OutputCsvPath ./reports/budgets-state.csv

# Apply conservativo (non aggiorna budget esistenti, non cancella orfani)
./scripts/Sync-CopilotIULB.ps1 -CsvPath ./scripts/teams-budgets.csv -NoUpdate -NoDelete
```

### 5.6 Limiti noti dello script

- **Non gestisce** la membership del Cost Center (l'esempio assume che `cc-power-users` sia popolato a parte, via UI o via uno script gemello che chiama `/enterprises/{enterprise}/settings/billing/cost-centers/{id}/resource`).
- **Non crea** Enterprise Teams: devono esistere prima (idealmente popolati via SCIM dall'IdP).
- I budget IULB **non hanno un nome** lato GitHub: l'API non espone un campo `name` e la UI li mostra come `User <login>` (uno per utente). L'identificatore logico del gruppo è l'enterprise team stesso.
- Il `per_page` massimo dell'endpoint `GET budgets` è **10** (documentato): la paginazione è obbligatoria per enterprise di taglia media; lo script la implementa già.
- L'endpoint `GET budgets` **non** ritorna utenti con licenza Copilot che non hanno mai consumato AI Credit nel ciclo corrente — vedi nota in [When users appear in a universal user-level budget](https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/billing/budgets-for-usage-based-billing#when-users-appear-in-a-universal-user-level-budget). Non è bloccante perché lo script scopre i candidati a IULB dalla **team membership**, non dai budget esistenti.
- Se uno stesso utente è membro di **più team** citati nel CSV, lo script emette un warning e vince l'ultima riga del CSV.

### 5.7 Alternativa: `gh-ulb` CLI extension

Se preferisci non scrivere PowerShell, esiste un'estensione `gh` di terze parti che wrappa lo stesso endpoint: [colinbeales/gh-ulb](https://github.com/colinbeales/gh-ulb). È citata anche dalla guida samqbush in [Managing Individual User Budgets at scale](https://samqbush.github.io/copilot-adoption/cost-management/#managing-individual-user-budgets-at-scale). Vale come "build vs buy"; per audit/compliance preferisci uno script tuo versionato — e l'estensione non gestisce la lettura della membership da Enterprise Teams né l'export di stato.

---

## 6. Operazioni ricorrenti

| Cadenza | Attività |
|---|---|
| Continuo (event‑driven via IdP) | Provisioning/deprovisioning dei membri degli Enterprise Teams `budget_*_enterprise_team` avviene automaticamente via SCIM dal gruppo IdP. Nessuna PR richiesta per aggiungere/togliere persone. |
| Settimanale | Controllare la dashboard **AI usage** (Enterprise → Insights → Copilot → AI usage); identificare nuovi power user che hanno raggiunto la UULB. |
| Settimanale (o on‑change) | Esecuzione di `Sync-CopilotIULB.ps1` (manuale o via GitHub Actions con trigger `schedule` + `workflow_dispatch`) — riallinea IULB e produce l'export di stato. |
| Mensile | PR su `scripts/teams-budgets.csv` **solo** se cambia la **policy di budget** (es. nuovo tier, importo modificato, nuovo team). |
| Mensile | Verificare la spesa del Cost Center `cc-power-users` vs. il suo budget; alzare/abbassare se necessario. |
| Mensile | Pubblicare un report interno "Pool depleted at X%, N users blocked" + estratto del CSV di stato — pratica raccomandata da [Share pool depletion metrics monthly](https://samqbush.github.io/copilot-adoption/cost-management/#6-share-pool-depletion-metrics-monthly). |
| Trimestrale | Rivedere il sizing della UULB sulla base dei consumi reali del trimestre. |
| Pre‑1‑sett‑2026 | Riconfigurare i budget per il post‑promo: il pool scende da $30 → $19 per utente Business. |

---

## 7. Troubleshooting

| Sintomo | Probabile causa | Rimedio |
|---|---|---|
| Un utente non power user è bloccato dopo metà mese | Ha raggiunto la **UULB**. Era previsto. | Verificare se è candidato a IULB; in caso, aggiungerlo al team di budget corrispondente (es. `budget_300_enterprise_team`). |
| Un power user del team è comunque bloccato a $30 | L'IULB **non è stato creato** (es. script eseguito dopo il blocco; gli ULB tracciano dalla data di creazione — vedi [Budgets and alerts: your first billing cycle](https://docs.github.com/en/enterprise-cloud@latest/billing/concepts/budgets-and-alerts#your-first-billing-cycle-after-creating-a-budget)). | Eseguire `Sync-CopilotIULB.ps1`; pianificarlo ad inizio ciclo di fatturazione. |
| Un power user è bloccato anche se l'IULB è alto, ma il pool è finito | Manca il **Cost Center Exclusion** o l'utente non è nel Cost Center | Aggiungere utente a `cc-power-users` + verificare flag "Exclude from enterprise budget" |
| Nessuno spende metered nemmeno il gruppo escluso | Policy "**AI credit paid usage**" disabilitata a livello Enterprise/Org | Riattivarla (Enterprise → Policies → Copilot). Il blocco globale è dato dal budget=$0, non dalla policy. |
| Vedo nel mese una fattura > previsto | Probabile `prevent_further_usage = false` su Enterprise o Cost Center | `GET /enterprises/{enterprise}/settings/billing/budgets` e verificare il flag su ogni budget non‑user |
| `GET budgets` non ritorna utenti licenziati | Comportamento documentato — appaiono solo dopo il primo consumo del ciclo | Usare la pagina **AI usage** o **Licensing** per la lista completa |
| API risponde 403 | Token non è classic PAT o l'utente non è enterprise admin/billing manager | Generare un classic PAT con `manage_billing:enterprise`; fine‑grained PAT **non supportato** per `/billing/budgets` |

Checklist completa "user is blocked": [When developers are blocked](https://samqbush.github.io/copilot-adoption/cost-management/#when-developers-are-blocked).

---

## 8. Riferimenti

1. GitHub Blog — *Copilot is moving to usage‑based billing* — https://github.blog/news-insights/company-news/github-copilot-is-moving-to-usage-based-billing/
2. GitHub Docs — *Budgets for usage‑based billing* — https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/billing/budgets-for-usage-based-billing
3. GitHub Docs — *Usage‑based billing for organizations and enterprises* — https://docs.github.com/en/enterprise-cloud@latest/copilot/concepts/billing/usage-based-billing-for-organizations-and-enterprises
4. GitHub Docs — *Getting started with budget controls* — https://docs.github.com/en/enterprise-cloud@latest/copilot/tutorials/budgets/getting-started-with-budget-controls
5. GitHub Docs — *Optimizing your budget configuration* — https://docs.github.com/en/enterprise-cloud@latest/copilot/tutorials/budgets/optimizing-your-budget-configuration
6. GitHub Docs — *REST API · Budgets* (api version 2026‑03‑10) — https://docs.github.com/en/enterprise-cloud@latest/rest/billing/budgets?apiVersion=2026-03-10
7. GitHub Docs — *Cost centers* — https://docs.github.com/en/enterprise-cloud@latest/billing/concepts/cost-centers
8. GitHub Docs — *Budgets and alerts — first billing cycle* — https://docs.github.com/en/enterprise-cloud@latest/billing/concepts/budgets-and-alerts#your-first-billing-cycle-after-creating-a-budget
9. Sam Q Bush — *Managing Copilot usage‑based billing* — https://samqbush.github.io/copilot-adoption/cost-management/
10. Microsoft Asia Developer GBB — *UBB v2 Scenarios diagram* — https://white-cliff-095e8700f.7.azurestaticapps.net/ubb-scenarios-v2-diagram.html
11. GitHub Well‑Architected Framework — *Managing AI credits and operating model* — https://wellarchitected.github.com/library/governance/recommendations/managing-ai-credits/
12. GitHub Learn — *Usage‑Based Billing module* — https://learn.github.com/courses/gitHubusagebasedbillingmodule
13. `colinbeales/gh-ulb` — CLI extension per ULB API — https://github.com/colinbeales/gh-ulb
