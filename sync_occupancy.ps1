$ErrorActionPreference = "Stop"

$orgAlias   = "my-org"
$webAppUrl  = $env:GSHEET_WEBAPP_URL
$blankZeros = $true

if ([string]::IsNullOrWhiteSpace($webAppUrl)) {
  throw "GSHEET_WEBAPP_URL secret is missing."
}

# Compute Cairo time: 1st of Yesterday's month 00:00:00 up to Today 00:00:00 (exclusive = end of yesterday)
$cairoTz   = [System.TimeZoneInfo]::FindSystemTimeZoneById("Africa/Cairo")
$cairoNow  = [System.TimeZoneInfo]::ConvertTimeFromUtc([DateTime]::UtcNow, $cairoTz)

$endDt     = $cairoNow.Date
$yesterday = $endDt.AddDays(-1)
$startDt   = Get-Date -Year $yesterday.Year -Month $yesterday.Month -Day 1 -Hour 0 -Minute 0 -Second 0

$startOff  = $cairoTz.GetUtcOffset($startDt)
$endOff    = $cairoTz.GetUtcOffset($endDt)
$startSign = if ($startOff -lt [TimeSpan]::Zero) { "-" } else { "+" }
$endSign   = if ($endOff -lt [TimeSpan]::Zero) { "-" } else { "+" }

$startIso  = $startDt.ToString("yyyy-MM-ddTHH:mm:ss") + ("{0}{1:hh\:mm}" -f $startSign, $startOff)
$endIso    = $endDt.ToString("yyyy-MM-ddTHH:mm:ss") + ("{0}{1:hh\:mm}" -f $endSign, $endOff)
Write-Host "Sync window (Cairo): $startIso <= CreatedDate < $endIso (through $($yesterday.ToString('yyyy-MM-dd')))"

$env:SF_ORG_MAX_QUERY_LIMIT = 500000

# 1. Your 4 Managers only
$managers = @(
  "Mostafa Hamed",
  "Nada Metwaly",
  "Rania Mohamed",
  "Abdelrahman Mohamed"
)

# 2. Queue -> Column Bucket Mapping
$queueMap = @{
  # --- 1G SCH ---
  "FFT ALM - Galileo Sch Change"                = "1G SCH"

  # --- Auto ---
  "FFT ALM - Auto Confirmed"                    = "Auto"

  # --- Check In ---
  "FFT ALM - Online - Check In"                 = "Check In"

  # --- DMC ---
  "FFT-TJW - BLU Loyalty"                       = "DMC"
  "DMC - DS - Ctrip"                            = "DMC"
  "FFT - DMC - Moonline Travel"                 = "DMC"
  "FFT - Safarni"                               = "DMC"
  "FFT - Tahadi"                                = "DMC"
  "FFT - Air DMC Clients"                       = "DMC"
  "FFT Air - DMC - FITs"                        = "DMC"
  "FFT B2B - Cancellation"                      = "DMC"
  "FFT B2B - Amend"                             = "DMC"
  "DMC - DS - Sales"                            = "DMC"
  "DMC - DS - MICE"                             = "DMC"
  "DMC Tours"                                   = "DMC"
  "FFT Air - DMC Quotation Requests"            = "DMC"
  "FFT DMC - Non Air QM - General"              = "DMC"

  # --- Expired Payment ---
  "ALM - Online Flights - Expired Payments"     = "Expired Payment"
  "FFT ALMB CC Expired Payment"                 = "Expired Payment"

  # --- Failed ---
  "FFT ALM - GDS Failed (<48 Hours) - W PNR"    = "Failed"
  "FFT ALM -GDS Failed(<48 Hours)- W/O PNR"     = "Failed"
  "FFT ALM - TF Failed (<48 Hours) - W PNR"     = "Failed"
  "FFT ALM -F3- Failed (<48 Hours) - W PNR"     = "Failed"
  "FFT ALM -TF- Failed (>48 Hours) - W PNR"     = "Failed"
  "FFT ALM -TF- Failed (>48 Hours)- W/O PNR"    = "Failed"
  "FFT ALM -F3- Failed (>48 Hours) - W PNR"     = "Failed"
  "FFT ALM -GDS- Failed (>48 Hours) - W PNR"    = "Failed"
  "FFT ALM -GDS-Failed (>48 Hours)- W/O PNR"    = "Failed"
  "FFT ALM - RTL - Failed"                      = "Failed"
  "FFT ALM - RTL - Failed - TF"                 = "Failed"
  "FFT ALMB - Failed GDS"                       = "Failed"
  "FFT ALMB - Failed LCC"                       = "Failed"
  "FFT Air - Touchless – Airline Deals"         = "Failed"
  "FFT - CCGR Failed"                           = "Failed"
  "FFT ALM - Fraud Check Completed"             = "Failed"
  "FFT ALM -TF Failed (<48 Hours)- W/O PNR"     = "Failed"
  "FFT NUSUK Umrah - Failed"                    = "Failed"
  "FFT ODIS Webook - Failed"                    = "Failed"

  # --- Manual ---
  "FFT ALM -F3-Manual Confirm (Commercial)"     = "Manual"
  "FFT ALM -F3-Manual Confirm (Fraud)"          = "Manual"
  "FFT ALM - RTL - Manual Queue"                = "Manual"
  "FFT ALM - Manual Confirm (Fraud)"            = "Manual"

  # --- Refund Other ---
  # Note: "FFT ALM - Air Online - Refund(Others)" with Case.Origin = "Email"
  # is also routed to "Refund Other" in the counting loop below.
  "FFT ALM - Touchless Void"                    = "Refund Other"

  # --- Reissue/Refund ---
  "FFT ALM - Air Online-Reissue (<48 Hours)"    = "Reissue/Refund"
  "FFT ALM - Air Online-Reissue (>48 Hours)"    = "Reissue/Refund"
  "FFT ALM - Air Online - Refund(Others)"       = "Reissue/Refund"
  "FFT ALM - Air Online - Refund(SV)"           = "Reissue/Refund"
  "FFT ALM - Authorized RA"                     = "Reissue/Refund"
  "FFT Air - Riyadh - BSP Requests - KSA"       = "Reissue/Refund"
  "FFT Air - Riyadh - BSP Requests"             = "Reissue/Refund"
  "FFT Air - Riyadh - Touchless Reissue"        = "Reissue/Refund"
  "FFT ALM - RTL Sales Re-issuance"             = "Reissue/Refund"
  "FFT ALM - RTL - Amendment"                   = "Reissue/Refund"
  "FFT ALM - RTL - Refund"                      = "Reissue/Refund"
  "FFT ALM - RTL - Elaa Refunds"                = "Reissue/Refund"
  "FFT Air - Dubai - Touchless Reissue"         = "Reissue/Refund"
  "FFT Air - Kuwait – Touchless Reissue"        = "Reissue/Refund"
  "FFT Air - CT Retail - Touchless"             = "Reissue/Refund"
  "FFT ALM - ELAA - GOV CallCenter Reissue"     = "Reissue/Refund"
  "FFT ALM - ELAA - GOV Implant Reissue"        = "Reissue/Refund"
  "FFT ALM - Online Refund - Inquiry"           = "Reissue/Refund"
  "FFT Online Flight Voice Queue"               = "Reissue/Refund"
  "FFT- VIP Bookings - Cancellation"            = "Reissue/Refund"
  "FFT- VIP Bookings - Amendment"               = "Reissue/Refund"
  "FFT ALM - RTL - Elaa Reissue Corp&GOV"       = "Reissue/Refund"
  "FFT Nusuk Umrah - Refund"                    = "Reissue/Refund"
  "FFT Nusuk Umrah - Amend"                     = "Reissue/Refund"
  "FFT ODIS Webook - Amendment"                 = "Reissue/Refund"
  "FFT ODIS Webook - Cancellation"              = "Reissue/Refund"
  "FFT - LCC Refund"                            = "Reissue/Refund"
  "FFT - Chargeback Requests"                   = "Reissue/Refund"
  "FFT Air - Critical Amends"                   = "Reissue/Refund"
  "FFT Air - Critical Refunds"                  = "Reissue/Refund"
  "FFT - SOTO Refund"                           = "Reissue/Refund"
  "FFT ALM - Air Offline - Refund"              = "Reissue/Refund"

  # --- SCH ---
  "FFT ALM - Schedule change - Minor Queue"     = "SCH"
  "FFT Nusuk Umrah - SKD change"                = "SCH"
  "FFT ODIS Webook - Schedule Change"           = "SCH"

  # --- WA SCH ---
  "FFT - Manual Order Request"                  = "WA SCH"
}

$buckets = @("1G SCH", "Auto", "Check In", "DMC", "Expired Payment", "Failed", "Manual", "Refund Other", "Reissue/Refund", "SCH", "WA SCH")

# 3. Fetch Users
Write-Host "Fetching agents for $($managers.Count) managers..."
$mgrIn = ($managers | ForEach-Object { "'$_'" }) -join ","
$usersRaw = sf data query --target-org $orgAlias --json --query "SELECT Id, Name, Manager.Name, Manager_Name__c FROM User WHERE Manager.Name IN ($mgrIn) OR Manager_Name__c IN ($mgrIn)"
if ($LASTEXITCODE -ne 0) { throw "Failed to query Users from Salesforce." }
$users = ($usersRaw | ConvertFrom-Json).result.records

$userMap = @{}
foreach ($u in $users) {
  $mgr = if ($u.Manager -and $u.Manager.Name) { $u.Manager.Name } else { $u.Manager_Name__c }
  $userMap[$u.Id] = @{ Agent = $u.Name; Manager = $mgr }
}
Write-Host "Found $($userMap.Count) agents."

# 4. Query CaseHistory in batches of 25 users
$allIds = @($userMap.Keys)
$batchSize = 25
$agentStats = @{}

for ($i = 0; $i -lt $allIds.Count; $i += $batchSize) {
  $endIdx = [Math]::Min($i + $batchSize - 1, $allIds.Count - 1)
  $batch = $allIds[$i..$endIdx]
  $idIn = ($batch | ForEach-Object { "'$_'" }) -join ","
  $soql = "SELECT CreatedById, Case.ATG_Current_Queue_Name__c, Case.Origin, NewValue FROM CaseHistory WHERE Field = 'Status' AND CreatedDate >= $startIso AND CreatedDate < $endIso AND CreatedById IN ($idIn)"

  $tempCsv = Join-Path ([System.IO.Path]::GetTempPath()) "sf_batch_$i.csv"
  Write-Host "Querying batch $([int]($i/$batchSize) + 1) of $([Math]::Ceiling($allIds.Count / $batchSize))..."

  sf data query --target-org $orgAlias --result-format csv --output-file $tempCsv --query $soql | Out-Null
  if (-not (Test-Path $tempCsv)) {
    Start-Sleep -Seconds 3
    sf data query --target-org $orgAlias --result-format csv --output-file $tempCsv --query $soql | Out-Null
  }
  if (-not (Test-Path $tempCsv)) { throw "Batch $i failed to write CSV." }

  $rows = Import-Csv $tempCsv
  foreach ($r in $rows) {
    if ($r.NewValue -ne "Resolved") { continue }
    $qName = ($r."Case.ATG_Current_Queue_Name__c").Trim()
    if ([string]::IsNullOrWhiteSpace($qName) -or -not $queueMap.ContainsKey($qName)) { continue }

    $bucket = $queueMap[$qName]
    $origin = ($r."Case.Origin" ?? "").Trim()
    if ($qName -eq "FFT ALM - Air Online - Refund(Others)" -and $origin -eq "Email") {
      $bucket = "Refund Other"
    }

    $uid = $r.CreatedById
    if (-not $agentStats.ContainsKey($uid)) {
      $agentStats[$uid] = @{}
      foreach ($b in $buckets) { $agentStats[$uid][$b] = 0 }
    }
    $agentStats[$uid][$bucket] += 1
  }
  Remove-Item $tempCsv -Force -ErrorAction SilentlyContinue
}

# 5. Build table (sorted by Manager Name asc, Grand Total desc)
$output = foreach ($uid in $agentStats.Keys) {
  $info = $userMap[$uid]
  $counts = $agentStats[$uid]
  $total = 0
  foreach ($b in $buckets) { $total += $counts[$b] }
  if ($total -eq 0) { continue }

  $obj = [ordered]@{
    "Manager Name" = $info.Manager
    "Agent Name"   = $info.Agent
  }
  foreach ($b in $buckets) {
    $val = $counts[$b]
    $obj[$b] = if ($blankZeros -and $val -eq 0) { "" } else { $val }
  }
  $obj["Grand Total"] = $total
  [PSCustomObject]$obj
}

$sorted = $output | Sort-Object @{Expression = "Manager Name"; Ascending = $true}, @{Expression = "Grand Total"; Descending = $true}

$outCsv = Join-Path ([System.IO.Path]::GetTempPath()) "OccupancyperAgent.csv"
$sorted | Export-Csv $outCsv -NoTypeInformation -Encoding UTF8
Write-Host "Prepared $($sorted.Count) agent rows."

# 6. Push to Google Sheets
$csvText = [System.IO.File]::ReadAllText($outCsv)
$bytes = [System.Text.Encoding]::UTF8.GetBytes($csvText)
$res = Invoke-RestMethod -Uri $webAppUrl -Method Post -Body $bytes -ContentType "text/plain; charset=utf-8"
Write-Host "Google Sheet updated -> $res"
