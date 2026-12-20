$BASE_URL = "http://localhost:8000"
$API_KEY = "exam-secret-key-2027"

function Show-Header($title) {
    Write-Host "`n============================================================" -ForegroundColor Cyan
    Write-Host " $title" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan
}

while ($true) {
    Write-Host "`n--- SPACE DEBRIS API GATEWAY : DEMO INTERATTIVA ---" -ForegroundColor Yellow
    Write-Host " [1] Avvio pulito dell'infrastruttura (6 container)"
    Write-Host " [2] Sicurezza perimetrale: test API Key mancante/errata (401)(Security)"
    Write-Host " [3] Lettura e Load Balancing Round-Robin (3 repliche reader)(Load Balancing)"
    Write-Host " [4] Scrittura su writer-service e persistenza PostgreSQL"
    Write-Host " [5] Fault Tolerance & Self-Healing (simulazione /api/crash)"
    Write-Host " [6] Rate Limiting: raffica di richieste oltre la soglia (429)"
    Write-Host " [7] Test isolamento rete (prova a saltare Kong)"
    Write-Host " [8] Mostra stato attuale dei container (docker compose ps)"
    Write-Host " [0] Esci"

    $raw = Read-Host "`nSeleziona uno scenario (0-8)"
    if ($null -eq $raw) { exit 0 }
    $choice = $raw.Trim()

    if ($choice -eq "0") {
        Write-Host "Chiusura della demo..." -ForegroundColor Cyan
        exit 0
    }

    switch ($choice) {
        "1" {
            Show-Header "1. AVVIO PULITO DELLO STACK (DOCKER COMPOSE)"
            docker compose down -v
            docker compose up -d --wait
            docker compose ps
        }
        "2" {
            Show-Header "2. TEST AUTENTICAZIONE SU KONG (KEY-AUTH -> 401)"
            Write-Host "-> Richiesta SENZA header apikey:" -ForegroundColor Yellow
            curl.exe -i -s "$BASE_URL/api/sightings"
            Write-Host "`n`n-> Richiesta CON apikey errata:" -ForegroundColor Yellow
            curl.exe -i -s -H "apikey: chiave-errata" "$BASE_URL/api/sightings"
            Write-Host ""
        }
        "3" {
            Show-Header "3. LOAD BALANCING ROUND-ROBIN (6x GET /api/sightings)"
            for ($i = 1; $i -le 6; $i++) {
                $resp = curl.exe -s -H "apikey: $API_KEY" "$BASE_URL/api/sightings"
                try {
                    $data = $resp | ConvertFrom-Json
                    if ($data.served_by) {
                        Write-Host "-> Chiamata #$i | served_by: $($data.served_by) | count: $($data.count)" -ForegroundColor Green
                    } else {
                        Write-Host "-> Chiamata #$i | Risposta: $resp" -ForegroundColor Red
                    }
                } catch {
                    Write-Host "-> Chiamata #$i | Risposta: $resp" -ForegroundColor Red
                }
            }
        }
        "4" {
            Show-Header "4. SCRITTURA (POST) E PERSISTENZA SU POSTGRESQL"
            Write-Host "-> Inserimento nuovo oggetto ISS-ZARYA tramite writer-service:" -ForegroundColor Green
            $payload = '{"object_code":"ISS-ZARYA","orbit_sector":"LEO-408km","risk_level":"MEDIUM"}'
            $postResp = $payload | curl.exe -s -X POST "$BASE_URL/api/sightings" -H "apikey: $API_KEY" -H "Content-Type: application/json" --data-binary "@-"
            try { ($postResp | ConvertFrom-Json) | ConvertTo-Json -Depth 4 } catch { Write-Host $postResp }

            Write-Host "`n-> Riavvio del solo container db (senza toccare il volume pgdata)..." -ForegroundColor Yellow
            docker compose restart db
            Start-Sleep -Seconds 4

            Write-Host "`n-> Rilettura catalogo dopo il riavvio del db:" -ForegroundColor Green
            $getResp = curl.exe -s -H "apikey: $API_KEY" "$BASE_URL/api/sightings"
            try { ($getResp | ConvertFrom-Json) | ConvertTo-Json -Depth 4 } catch { Write-Host $getResp }
        }
        "5" {
            Show-Header "5. FAULT TOLERANCE & SELF-HEALING (/api/crash)"
            Write-Host "-> Invio comando di crash a una replica reader-service:" -ForegroundColor Yellow
            $crashResp = curl.exe -s -X POST -H "apikey: $API_KEY" "$BASE_URL/api/crash"
            Write-Host $crashResp

            Write-Host "`n-> Verifica continuita' di servizio (6 GET di fila):" -ForegroundColor Green
            for ($i = 1; $i -le 6; $i++) {
                $raw = curl.exe -s -w "`n%{http_code}" -H "apikey: $API_KEY" "$BASE_URL/api/sightings"
                $code = ($raw | Select-Object -Last 1).Trim()
                $body = ($raw | Select-Object -SkipLast 1) -join "`n"
                try {
                    $data = $body | ConvertFrom-Json
                    if ($code -eq "200" -and $data.served_by) {
                        Write-Host "   GET #$i -> HTTP $code | served_by: $($data.served_by)" -ForegroundColor Green
                    } else {
                        Write-Host "   GET #$i -> HTTP $code | $body" -ForegroundColor Red
                    }
                } catch {
                    Write-Host "   GET #$i -> HTTP $code | $body" -ForegroundColor Red
                }
                Start-Sleep -Milliseconds 300
            }

            Write-Host "`n-> Verifica ripristino container:" -ForegroundColor Yellow
            Start-Sleep -Seconds 2
            docker compose ps
        }
        "6" {
            Show-Header "6. RATE LIMITING (MAX 20 RICHIESTE/MINUTO -> 429)"
            Write-Host "Invio 25 richieste consecutive in raffica (codici HTTP):" -ForegroundColor Yellow
            1..25 | ForEach-Object {
                $code = curl.exe -s -o NUL -w "%{http_code}" -H "apikey: $API_KEY" "$BASE_URL/api/sightings"
                if ($code -eq "200") { Write-Host "$code " -NoNewline -ForegroundColor Green }
                else { Write-Host "$code " -NoNewline -ForegroundColor Red }
            }
            Write-Host "`n(Nota: attendi 60 secondi prima di ripetere chiamate autenticate)" -ForegroundColor DarkGray
        }
        "7" {
            Show-Header "7. TEST ISOLAMENTO RETE (TENTATIVO DI SALTARE KONG)"
            $target = "api-gateway-buonsante-project-reader-service-1"

            Write-Host "-> Porte esposte verso il PC da reader-service-1 (deve essere vuoto):" -ForegroundColor Yellow
            $ports = docker port $target
            if (-not $ports) {
                Write-Host "   [OK] Nessuna porta esposta verso l'esterno." -ForegroundColor Green
            } else {
                Write-Host "   $ports" -ForegroundColor Red
            }

            $readerIp = ([string](docker inspect -f "{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}" $target)).Trim()
            if (-not $readerIp) {
                Write-Host "`n-> Impossibile leggere l'IP di $target (controlla che il container sia acceso)." -ForegroundColor Red
            } else {
                Write-Host "`n-> Tentativo chiamata diretta a http://${readerIp}:8000/api/sightings (senza Kong, senza apikey):" -ForegroundColor Yellow
                $direct = curl.exe -s --max-time 2 -w "`n%{http_code}" "http://${readerIp}:8000/api/sightings"
                $code = ([string]($direct | Select-Object -Last 1)).Trim()
                if ($code -eq "000" -or -not $code) {
                    Write-Host "   [OK] Connessione rifiutata o scaduta: impossibile saltare Kong." -ForegroundColor Green
                } else {
                    Write-Host "   HTTP $code -> $direct" -ForegroundColor Red
                }
            }
        }
        "8" {
            Show-Header "8. STATO CONTAINER ATTIVI (DOCKER COMPOSE PS)"
            docker compose ps
        }
        default {
            Write-Host "Scelta non valida. Inserisci un numero da 0 a 8." -ForegroundColor Red
        }
    }
}