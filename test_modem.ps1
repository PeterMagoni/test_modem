# Test modem Lovato/Avior EXCGSM01 via porta seriale
param(
    [string]$PortName = "COM8",
    [int]$BaudRate = 115200,
    [string]$Password = "0000"
)

$port = New-Object System.IO.Ports.SerialPort($PortName, $BaudRate, "None", 8, "One")
$port.ReadTimeout = 1000
$port.WriteTimeout = 1000
$port.DtrEnable = $true
$port.RtsEnable = $true

function Send-Command {
    param(
        [Parameter(Mandatory = $true)][string]$Cmd,
        [int]$DelayMs = 400
    )

    Write-Host "`n[TX] $Cmd" -ForegroundColor Cyan
    $port.DiscardInBuffer()
    $port.Write($Cmd + "`r")
    Start-Sleep -Milliseconds $DelayMs

    if ($port.BytesToRead -gt 0) {
        $res = $port.ReadExisting()
        Write-Host "[RX] $res" -ForegroundColor Green
        return $res
    }

    Write-Host "[RX] <nessuna risposta>" -ForegroundColor DarkYellow
    return ""
}

try {
    $global:ErrorCode = 0
    Write-Host "--- Diagnostica seriale EXCGSM01 / Avior ---" -ForegroundColor White -BackgroundColor DarkBlue
    Write-Host "Porta: $PortName  Baud: $BaudRate" -ForegroundColor Gray

    $port.Open()
    Start-Sleep -Milliseconds 500

    # === PULIZIA BUFFER INIZIALE ===
    Start-Sleep -Milliseconds 300
    if ($port.BytesToRead -gt 0) {
        $residual = $port.ReadExisting()
        Write-Host "[FLUSH] Dati residui rimossi ($($residual.Length) bytes)" -ForegroundColor DarkGray
    }
    $port.DiscardInBuffer()

    # === FASE 1: WAKE-UP con "at" ===
    # Il modem ha bisogno di un bare "at" per svegliarsi sulla seriale.
    # Se e' in stato pulito risponde "OK". Se e' in stato sporco (sessione
    # precedente chiusa male), puo' rispondere con banner+ERROR: in quel
    # caso svuotiamo e riproviamo.
    $wakeOk = $false
    for ($retry = 1; $retry -le 5; $retry++) {
        Write-Host "`n--- Wake-up tentativo $retry/5 ---" -ForegroundColor Yellow
        $port.DiscardInBuffer()
        $port.Write("at`r")
        Start-Sleep -Milliseconds 500

        $wakeResp = ""
        if ($port.BytesToRead -gt 0) {
            $wakeResp = $port.ReadExisting()
            Write-Host "[RX] $wakeResp" -ForegroundColor Green
        } else {
            Write-Host "[RX] <nessuna risposta>" -ForegroundColor DarkYellow
        }

        if ($wakeResp -match "OK") {
            $wakeOk = $true
            break
        }

        # Banner o ERROR: il modem ha scaricato dati residui, svuota e riprova
        if ($wakeResp.Length -gt 0) {
            Write-Host "[FLUSH] Risposta non valida, svuoto buffer..." -ForegroundColor DarkGray
            $port.DiscardInBuffer()
        }
        Start-Sleep -Milliseconds 500
    }
    if (-not $wakeOk) {
        throw "Modem non risponde al wake-up dopo 5 tentativi. Verificare cavo/porta/alimentazione."
    }

    # === FASE 2: LOGIN ===
    $login = Send-Command -Cmd "at#login=$Password" -DelayMs 800
    if ($login -notmatch "OK") {
        throw "Login fallito. Verificare password D07."
    }

    Write-Host "`n*** LOGIN OK ***" -ForegroundColor White -BackgroundColor DarkGreen

    Send-Command -Cmd "at#tron"

    Write-Host "`n--- Identificazione dispositivo ---" -ForegroundColor Yellow
    Send-Command -Cmd "at#rm=D00"
    Send-Command -Cmd "at#rm=D02"
    Send-Command -Cmd "at#rm=D10"

    Write-Host "`n--- Letture diagnostiche ---" -ForegroundColor Yellow
    Send-Command -Cmd "at#rm=A52"
    Send-Command -Cmd "at#rm=A63"

    Write-Host "`n--- Test I/O rapido ---" -ForegroundColor Yellow
    Send-Command -Cmd "out1=1"
    Start-Sleep -Milliseconds 200
    Send-Command -Cmd "out1=0"

    Write-Host "`n--- Dump mappa completa (può essere lungo) ---" -ForegroundColor Yellow
    Send-Command -Cmd "at#rm" -DelayMs 1000 | Out-Null

    Write-Host "`nDiagnostica completata." -ForegroundColor White -BackgroundColor DarkGreen
}
catch {
    Write-Host "`nERRORE: $($_.Exception.Message)" -ForegroundColor Red
    $global:ErrorCode = 1
}
finally {
    # === CHIUSURA CORRETTA SESSIONE ===
    # Senza questa sequenza il modem resta bloccato in stato trace/login
    if ($port -and $port.IsOpen) {
        try {
            Write-Host "`n--- Chiusura sessione ---" -ForegroundColor Yellow

            # 1) Disattiva trace mode e aspetta conferma
            $port.DiscardInBuffer()
            $port.Write("at#troff`r")
            Start-Sleep -Milliseconds 400
            if ($port.BytesToRead -gt 0) {
                $troffResp = $port.ReadExisting()
                Write-Host "[RX] $troffResp" -ForegroundColor Green
            }

            # 2) Logout esplicito: chiude la sessione di login sul modem
            $port.DiscardInBuffer()
            $port.Write("at#logout`r")
            Start-Sleep -Milliseconds 800
            if ($port.BytesToRead -gt 0) {
                $logoutResp = $port.ReadExisting()
                Write-Host "[RX logout] $logoutResp" -ForegroundColor Green
            }

            # 3) Svuota buffer e aspetta che il modem torni idle
            $port.DiscardInBuffer()
            $port.DiscardOutBuffer()
            Start-Sleep -Milliseconds 800

            # 4) Chiudi porta
            $port.Close()
            Write-Host "Porta chiusa correttamente." -ForegroundColor Green
        }
        catch {
            Write-Host "Errore durante chiusura: $_" -ForegroundColor Yellow
            try { $port.Dispose() } catch { }
        }
    }
    # 4) Rilascio definitivo risorse .NET
    if ($port) {
        try { $port.Dispose() } catch { }
    }
    Write-Host "Connessione terminata." -ForegroundColor Gray
}

exit $global:ErrorCode
