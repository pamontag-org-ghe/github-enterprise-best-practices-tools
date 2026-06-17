<#
.SYNOPSIS
  Sincronizza gli Individual User-Level Budget (IULB) Copilot di un'Enterprise
  GitHub usando gli ENTERPRISE TEAMS come fonte di verita'.

.DESCRIPTION
  Il CSV in input descrive, per ogni enterprise team, il budget logico da
  applicare a TUTTI i suoi membri (stesso amount per tutti).

  CSV columns:
    enterprise_team_name, amount

  Per ogni riga del CSV:
    1. Risolve lo slug dell'enterprise team (lookup per nome)
    2. Elenca i membri del team via REST API
    3. Per ogni membro:
         - CREATE  se l'utente non ha IULB user-scope premium_requests
         - SKIP    se l'utente ha gia' lo stesso amount
         - UPDATE  se l'utente ha un amount diverso (default ON, disabilita con -NoUpdate)
    4. DELETE per ogni IULB user-scope premium_requests di un utente che non
       appartiene a NESSUN team presente nel CSV

  Se un utente compare in piu' team del CSV viene emesso un warning e
  vince l'ULTIMA riga del CSV.

  Al termine viene esportato lo stato finale dei budget in
  -OutputCsvPath con colonne: username, enterprise_team_name, amount

.PARAMETER CsvPath
  Percorso al CSV di input (colonne: enterprise_team_name, amount).

.PARAMETER OutputCsvPath
  Percorso del CSV di output con lo stato finale.
  Default: budget-state-yyyyMMdd-HHmm.csv nella stessa cartella del CSV input.

.PARAMETER Enterprise
  Slug dell'Enterprise GitHub. Default: $env:GH_ENTERPRISE.

.PARAMETER ApiBase
  Base URL API. Default: $env:GH_API_BASE oppure https://api.github.com.
  Su GHE.com: https://api.SUBDOMAIN.ghe.com

.PARAMETER NoUpdate
  Se presente, NON aggiorna i budget esistenti che hanno un amount diverso
  (default: aggiorna).

.PARAMETER NoDelete
  Se presente, NON rimuove i budget di utenti che non sono piu' in alcun team
  (default: rimuove).

.PARAMETER WhatIf
  Mostra cosa farebbe lo script senza eseguire le chiamate di mutazione.

.EXAMPLE
  $env:GH_ENTERPRISE_TOKEN = '<classic-pat>'
  $env:GH_ENTERPRISE       = 'acme-corp'
  ./Sync-CopilotIULB.ps1 -CsvPath ./teams-budgets.csv -WhatIf

.EXAMPLE
  $env:GH_API_BASE = 'https://api.acme.ghe.com'
  ./Sync-CopilotIULB.ps1 -CsvPath ./teams-budgets.csv `
                         -OutputCsvPath ./budgets-state.csv

.NOTES
  Auth: classic PAT con scope manage_billing:enterprise + read:enterprise
        (read:enterprise serve per leggere teams e memberships).
        Fine-grained PAT NON e' supportato dagli endpoint usati.
  Doc:  https://docs.github.com/en/enterprise-cloud@latest/rest/billing/budgets
        https://docs.github.com/en/enterprise-cloud@latest/rest/enterprise-teams/enterprise-teams
        https://docs.github.com/en/enterprise-cloud@latest/rest/enterprise-teams/enterprise-team-members
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory = $true)]
    [string] $CsvPath,

    [string] $OutputCsvPath,

    [string] $Enterprise = $env:GH_ENTERPRISE,

    [string] $ApiBase = $(if ($env:GH_API_BASE) { $env:GH_API_BASE } else { 'https://api.github.com' }),

    [switch] $NoUpdate,

    [switch] $NoDelete
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

if (-not $env:GH_ENTERPRISE_TOKEN) {
    throw "Variabile d'ambiente GH_ENTERPRISE_TOKEN mancante (serve classic PAT con manage_billing:enterprise + read:enterprise)."
}
if (-not $Enterprise) {
    throw "Parametro -Enterprise non valorizzato (o GH_ENTERPRISE non impostata)."
}
if (-not (Test-Path $CsvPath)) {
    throw "CSV non trovato: $CsvPath"
}
if (-not $OutputCsvPath) {
    $dir = [System.IO.Path]::GetDirectoryName((Resolve-Path $CsvPath))
    $OutputCsvPath = Join-Path $dir ("budget-state-{0}.csv" -f (Get-Date -Format 'yyyyMMdd-HHmm'))
}

$Headers = @{
    'Accept'                 = 'application/vnd.github+json'
    'Authorization'          = "Bearer $env:GH_ENTERPRISE_TOKEN"
    'X-GitHub-Api-Version'   = '2022-11-28'
    'User-Agent'             = 'Sync-CopilotIULB/2.1'
}

# --- Helpers --------------------------------------------------------------

function Get-MemberValue {
    # Accesso sicuro a una property: ritorna $null se non esiste (compatibile con Set-StrictMode)
    param(
        [Parameter(Mandatory)] $InputObject,
        [Parameter(Mandatory)] [string] $Name
    )
    if ($null -eq $InputObject) { return $null }
    $prop = $InputObject.PSObject.Properties.Match($Name)
    if ($prop.Count -gt 0) { return $InputObject.$Name }
    return $null
}

function Invoke-GhApi {
    param(
        [Parameter(Mandatory)] [string] $Method,
        [Parameter(Mandatory)] [string] $Path,
        [object] $Body
    )
    $uri = "$ApiBase$Path"
    $params = @{
        Method                  = $Method
        Uri                     = $uri
        Headers                 = $Headers
        SkipHttpErrorCheck      = $true
        StatusCodeVariable      = 'sc'
        ErrorAction             = 'Stop'
    }
    if ($null -ne $Body) {
        $params.Body        = ($Body | ConvertTo-Json -Depth 6 -Compress)
        $params.ContentType = 'application/json'
    }
    $sc = 0
    try {
        $result = Invoke-RestMethod @params
    }
    catch {
        # Errori di trasporto/SSL: rilanciamo cosi' come arrivano
        throw "GitHub API $Method $Path failed (transport): $($_.Exception.Message)"
    }
    if ($sc -ge 200 -and $sc -lt 300) {
        return $result
    }
    # Errore HTTP: includiamo lo status code e l'eventuale body nell'eccezione
    $bodyText = if ($null -ne $result) { ($result | ConvertTo-Json -Depth 6 -Compress) } else { '' }
    $err = [System.Exception]::new("GitHub API $Method $Path failed: HTTP $sc $bodyText")
    $err.Data['StatusCode'] = $sc
    throw $err
}

function Get-AllEnterpriseTeams {
    $perPage = 100
    $page    = 1
    $all     = @()
    while ($true) {
        $resp = Invoke-GhApi -Method GET -Path "/enterprises/$Enterprise/teams?per_page=$perPage&page=$page"
        if (-not $resp -or $resp.Count -eq 0) { break }
        $all += $resp
        if ($resp.Count -lt $perPage) { break }
        $page++
    }
    return $all
}

function Resolve-TeamSlug {
    param(
        [Parameter(Mandatory)] [string] $TeamName,
        [Parameter(Mandatory)] [hashtable] $TeamIndex
    )
    $key = $TeamName.ToLowerInvariant()
    if ($TeamIndex.ContainsKey($key)) { return $TeamIndex[$key] }
    # Accetta anche se l'utente ha passato direttamente lo slug (es: 'ent:budget_100_enterprise_team')
    foreach ($t in $TeamIndex.Values) {
        if ($t.slug -and $t.slug.ToLowerInvariant() -eq $key) { return $t }
    }
    throw "Enterprise team non trovato: '$TeamName'. Verifica il nome (case-insensitive) o passa lo slug."
}

function Get-TeamMembers {
    param([Parameter(Mandatory)] [string] $TeamSlug)
    $perPage = 100
    $page    = 1
    $all     = @()
    while ($true) {
        $resp = Invoke-GhApi -Method GET `
            -Path "/enterprises/$Enterprise/teams/$TeamSlug/memberships?per_page=$perPage&page=$page"
        if (-not $resp -or $resp.Count -eq 0) { break }
        $all += $resp
        if ($resp.Count -lt $perPage) { break }
        $page++
    }
    return $all
}

function Get-AllUserBudgets {
    # Private Preview: l'endpoint accetta scope=user come query param,
    # ma per sicurezza filtriamo anche client-side. La response puo'
    # esporre il SKU come 'budget_product_sku' (string) o 'budget_product_skus'
    # (array), e il nome SKU effettivo varia (ai_credits, premium_requests,
    # oppure rappresentato come "All AI Credit SKUs" nella UI).
    # Filtriamo solo per budget_scope = 'user': un utente ha al massimo un IULB Copilot.
    $perPage = 10            # documentato max=10
    $page    = 1
    $all     = @()
    do {
        $resp = Invoke-GhApi -Method GET `
            -Path "/enterprises/$Enterprise/settings/billing/budgets?per_page=$perPage&page=$page"
        if ($resp.budgets) { $all += $resp.budgets }
        $hasNext = [bool]$resp.has_next_page
        $page++
    } while ($hasNext)
    return $all | Where-Object { $_.budget_scope -eq 'user' }
}

function Get-UserBudgetByLogin {
    # Cerca un IULB user-scope per uno specifico login (per recupero post-409).
    param([Parameter(Mandatory)] [string] $UserLogin)
    $resp = Invoke-GhApi -Method GET `
        -Path "/enterprises/$Enterprise/settings/billing/budgets?user=$UserLogin&budgetTarget=premium_requests"
    if (-not $resp) { return $null }
    $items = Get-MemberValue $resp 'budgets'
    if ($null -eq $items) { $items = @($resp) }
    return $items | Where-Object { $_.budget_scope -eq 'user' } | Select-Object -First 1
}

function New-UserBudget {
    param(
        [Parameter(Mandatory)] [string] $UserLogin,
        [Parameter(Mandatory)] [int]    $Amount
    )
    # Contratto Private Preview (vedi docs/user-level-budgets-guide.pdf, pagina 2):
    #   budget_scope         = 'user'
    #   user                 = '<github-login>'
    #   budget_type          = 'BundlePricing'
    #   budget_product_sku   = 'premium_requests'
    #   prevent_further_usage = true (hard stop, obbligatorio per scope=user)
    $body = @{
        budget_scope            = 'user'
        user                    = $UserLogin
        budget_type             = 'BundlePricing'
        budget_product_sku      = 'premium_requests'
        budget_amount           = $Amount
        prevent_further_usage   = $true
        budget_alerting         = @{
            will_alert       = $false
            alert_recipients = @()
        }
    }
    if ($PSCmdlet.ShouldProcess("user=$UserLogin amount=`$$Amount", 'CREATE IULB')) {
        try {
            Invoke-GhApi -Method POST -Path "/enterprises/$Enterprise/settings/billing/budgets" -Body $body | Out-Null
            return $true   # creato
        }
        catch {
            $sc = $_.Exception.Data['StatusCode']
            if ($sc -eq 409) {
                # Budget gia' esistente (non emerso nella LIST). Lo recuperiamo
                # e facciamo PATCH per allinearne l'amount.
                Write-Warning ("[409] {0}: budget gia' esistente, tento PATCH" -f $UserLogin)
                $existing = Get-UserBudgetByLogin -UserLogin $UserLogin
                if ($null -ne $existing -and $existing.id) {
                    Update-UserBudget -BudgetId $existing.id -UserLogin $UserLogin -Amount $Amount
                    return $false   # gestito come update
                }
            }
            throw
        }
    }
    return $true
}

function Update-UserBudget {
    param(
        [Parameter(Mandatory)] [string] $BudgetId,
        [Parameter(Mandatory)] [string] $UserLogin,
        [Parameter(Mandatory)] [int]    $Amount
    )
    # Solo budget_amount: il PATCH del Private Preview non richiede altri campi
    # (vedi PDF pagina 3 - Step 5).
    $body = @{ budget_amount = $Amount }
    if ($PSCmdlet.ShouldProcess("user=$UserLogin amount=`$$Amount id=$BudgetId", 'UPDATE IULB')) {
        Invoke-GhApi -Method PATCH -Path "/enterprises/$Enterprise/settings/billing/budgets/$BudgetId" -Body $body | Out-Null
    }
}

function Remove-UserBudget {
    param(
        [Parameter(Mandatory)] [string] $BudgetId,
        [Parameter(Mandatory)] [string] $UserLogin
    )
    if ($PSCmdlet.ShouldProcess("user=$UserLogin id=$BudgetId", 'DELETE IULB')) {
        Invoke-GhApi -Method DELETE -Path "/enterprises/$Enterprise/settings/billing/budgets/$BudgetId" | Out-Null
    }
}

# --- Main -----------------------------------------------------------------

Write-Host "==> Leggo CSV: $CsvPath"
$csv = Import-Csv -Path $CsvPath
if (-not $csv -or $csv.Count -eq 0) { throw "CSV vuoto o non valido." }

foreach ($row in $csv) {
    if (-not $row.enterprise_team_name) { throw "CSV: riga senza enterprise_team_name" }
    if (-not $row.amount)               { throw "CSV: riga senza amount per team $($row.enterprise_team_name)" }
}

Write-Host "==> Recupero elenco enterprise teams da GitHub"
$teams = Get-AllEnterpriseTeams
$teamIndex = @{}
foreach ($t in $teams) {
    if ($t.name) { $teamIndex[$t.name.ToLowerInvariant()] = $t }
}
Write-Host ("    {0} enterprise teams trovati" -f $teams.Count)

# desired: user_login (lower) -> @{ login; enterprise_team_name; enterprise_team_slug; amount }
$desired = @{}
foreach ($row in $csv) {
    $team    = Resolve-TeamSlug -TeamName $row.enterprise_team_name -TeamIndex $teamIndex
    $amount  = [int]$row.amount
    Write-Host ("==> Team '{0}' (slug={1}) -> `${2} per membro" -f $team.name, $team.slug, $amount)
    $members = Get-TeamMembers -TeamSlug $team.slug
    Write-Host ("    {0} membri" -f $members.Count)
    foreach ($m in $members) {
        $login = $m.login
        if (-not $login) { continue }
        $key = $login.ToLowerInvariant()
        if ($desired.ContainsKey($key)) {
            $prev = $desired[$key]
            Write-Warning ("Utente '{0}' presente in piu' team: '{1}' (`${2}) sovrascrive '{3}' (`${4})." `
                -f $login, $team.name, $amount, $prev.enterprise_team_name, $prev.amount)
        }
        $desired[$key] = [pscustomobject]@{
            login                  = $login
            enterprise_team_name   = $team.name
            enterprise_team_slug   = $team.slug
            amount                 = $amount
        }
    }
}

Write-Host "==> Recupero IULB Copilot (user-scope premium_requests) esistenti"
$existing    = Get-AllUserBudgets
$existingMap = @{}
foreach ($b in $existing) {
    # Private Preview: il login utente arriva nel campo 'user' (non 'budget_entity_name')
    $login = Get-MemberValue $b 'user'
    if (-not $login) { $login = Get-MemberValue $b 'budget_entity_name' }
    if ($login) { $existingMap[$login.ToLowerInvariant()] = $b }
}
Write-Host ("    {0} IULB esistenti" -f $existingMap.Count)

$created = 0; $updated = 0; $skipped = 0; $deleted = 0
$finalState = New-Object System.Collections.Generic.List[object]

# 1. CREATE / UPDATE / SKIP per gli utenti desiderati
foreach ($key in $desired.Keys) {
    $d = $desired[$key]
    if ($existingMap.ContainsKey($key)) {
        $cur = $existingMap[$key]
        if ([int]$cur.budget_amount -eq $d.amount) {
            Write-Host ("[SKIP]   {0}  =`${1} ({2})" -f $d.login, $d.amount, $d.enterprise_team_name)
            $skipped++
        }
        elseif ($NoUpdate) {
            Write-Warning ("[KEEP]   {0}  esiste con `${1}, CSV chiede `${2} (NoUpdate impostato)" `
                -f $d.login, $cur.budget_amount, $d.amount)
            $skipped++
            # Per l'export usiamo l'amount reale del budget esistente
            $d = $d.PSObject.Copy()
            $d.amount = [int]$cur.budget_amount
        }
        else {
            Write-Host ("[UPDATE] {0}  `${1} -> `${2} ({3})" -f $d.login, $cur.budget_amount, $d.amount, $d.enterprise_team_name)
            Update-UserBudget -BudgetId $cur.id -UserLogin $d.login -Amount $d.amount
            $updated++
        }
    }
    else {
        Write-Host ("[CREATE] {0}  =`${1} ({2})" -f $d.login, $d.amount, $d.enterprise_team_name)
        $wasCreated = New-UserBudget -UserLogin $d.login -Amount $d.amount
        if ($wasCreated) { $created++ } else { $updated++ }
    }
    $finalState.Add([pscustomobject]@{
        username             = $d.login
        enterprise_team_name = $d.enterprise_team_name
        amount               = $d.amount
    }) | Out-Null
}

# 2. DELETE per gli IULB di utenti non in alcun team del CSV
foreach ($key in $existingMap.Keys) {
    if (-not $desired.ContainsKey($key)) {
        $b = $existingMap[$key]
        $login = Get-MemberValue $b 'user'
        if (-not $login) { $login = Get-MemberValue $b 'budget_entity_name' }
        if ($NoDelete) {
            Write-Warning ("[KEEP-ORPHAN] {0}  IULB id={1} non e' in alcun team del CSV (NoDelete impostato)" `
                -f $login, $b.id)
            # Lo includiamo comunque nell'export con team vuoto
            $finalState.Add([pscustomobject]@{
                username             = $login
                enterprise_team_name = ''
                amount               = [int]$b.budget_amount
            }) | Out-Null
        }
        else {
            Write-Host ("[DELETE] {0}  IULB id={1} (utente non in alcun team del CSV)" -f $login, $b.id)
            Remove-UserBudget -BudgetId $b.id -UserLogin $login
            $deleted++
        }
    }
}

# 3. Export stato finale
$finalState | Sort-Object enterprise_team_name, username |
    Export-Csv -Path $OutputCsvPath -NoTypeInformation -Encoding UTF8

Write-Host ""
Write-Host ("Riepilogo: created={0} updated={1} skipped={2} deleted={3}" -f $created, $updated, $skipped, $deleted)
Write-Host ("Stato finale esportato in: {0}" -f $OutputCsvPath)
