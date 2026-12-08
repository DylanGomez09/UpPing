# Diagnóstico SSH EC2
Write-Host "=== Diagnóstico SSH a EC2 ===" -ForegroundColor Cyan

# 1. Obtener IP pública actual
Write-Host "`n[1] Obteniendo IP pública actual..." -ForegroundColor Yellow
try {
    $myIp = (Invoke-RestMethod -Uri "https://api.ipify.org" -TimeoutSec 10).Trim()
    Write-Host "   Mi IP pública: $myIp" -ForegroundColor Green
} catch {
    try {
        $myIp = (Invoke-RestMethod -Uri "https://ifconfig.me" -TimeoutSec 10).Trim()
        Write-Host "   Mi IP pública: $myIp" -ForegroundColor Green
    } catch {
        $myIp = "DESCONOCIDA"
        Write-Host "   ERROR: No se pudo obtener IP pública" -ForegroundColor Red
    }
}

# 2. Verificar Test-NetConnection al puerto 22
Write-Host "`n[2] Probando conexión al puerto 22 (54.86.36.98:22)..." -ForegroundColor Yellow
$test = Test-NetConnection -ComputerName 54.86.36.98 -Port 22 -InformationLevel Detailed
Write-Host "   ComputerName: $($test.ComputerName)" -ForegroundColor Gray
Write-Host "   RemoteAddress: $($test.RemoteAddress)" -ForegroundColor Gray
Write-Host "   TcpTestSucceeded: $($test.TcpTestSucceeded)" -ForegroundColor $(if($test.TcpTestSucceeded){"Green"}else{"Red"})

# 3. Verificar otros puertos para confirmar alcance
Write-Host "`n[3] Probando otros puertos..." -ForegroundColor Yellow
$test80 = Test-NetConnection -ComputerName 54.86.36.98 -Port 80 -InformationLevel Quiet
$test443 = Test-NetConnection -ComputerName 54.86.36.98 -Port 443 -InformationLevel Quiet
Write-Host "   Puerto 80: $(if($test80){'ABIERTO'}else{'CERRADO/NO RESPONDE'})" -ForegroundColor $(if($test80){"Green"}else{"Red"})
Write-Host "   Puerto 443: $(if($test443){'ABIERTO'}else{'CERRADO/NO RESPONDE'})" -ForegroundColor $(if($test443){"Green"}else{"Red"})

# 4. Recomendaciones
Write-Host "`n=== RECOMENDACIONES ===" -ForegroundColor Cyan
if ($test.TcpTestSucceeded) {
    Write-Host "   Puerto 22 responde. Si el SSH falla con clave, revisar permisos de la clave." -ForegroundColor Green
} else {
    Write-Host "   Puerto 22 NO responde. Razones posibles:" -ForegroundColor Red
    Write-Host "   - Tu IP pública ($myIp) no está autorizada en el Security Group sg-08fc11c9304c745eb (puerto 22)" -ForegroundColor Yellow
    Write-Host "   - La instancia está en una subnet pública con route table correcta, pero SG bloquea" -ForegroundColor Yellow
    Write-Host "   - VPN/Red corporativa bloquea puerto 22" -ForegroundColor Yellow
    Write-Host "`n   Para autorizar tu IP actual:" -ForegroundColor Cyan
    Write-Host "   aws ec2 authorize-security-group-ingress --region us-east-1 --group-id sg-08fc11c9304c745eb --protocol tcp --port 22 --cidr $myIp/32" -ForegroundColor White
}
Write-Host "`n=== FIN ===" -ForegroundColor Cyan
