# ScreenRemind 群组后端一键部署（Windows PowerShell）
# 前提：安装了 PSCP 和 PLINK（PuTTY 工具链）
# 如果没有：choco install putty

$Server = "43.156.153.167"
$User = "root"
$Pass = "Tencent@123456"
$Port = 8002
$RemoteDir = "/root/screenremind-server"
$LocalDir = "F:\AI-chuhai\screenremind-app\screenremind\server"
$Pm2Name = "screenremind-server"

Write-Host "=== ScreenRemind Server Deploy (port $Port) ===" -ForegroundColor Cyan

# Build tar
Write-Host "[1/3] Packing server..." -ForegroundColor Yellow
Push-Location $LocalDir
$tarPath = "$env:TEMP\screenremind-server.tar.gz"
# Use 7-Zip if available, otherwise tar
if (Get-Command "tar.exe" -ErrorAction SilentlyContinue) {
    tar -czf $tarPath --exclude="node_modules" --exclude="data" .
} else {
    Write-Error "tar not found. Install Git Bash or WSL."
    Pop-Location; exit 1
}
$size = (Get-Item $tarPath).Length / 1KB
Write-Host "    Done: $([math]::Round($size))KB"
Pop-Location

# Upload
Write-Host "[2/3] Uploading..." -ForegroundColor Yellow
& "C:\Program Files (x86)\PuTTY\pscp.exe" -P 22 -pw $Pass -o "StrictHostKeyChecking=no" `
    $tarPath "${User}@${Server}:/tmp/screenremind-server-deploy.tar.gz" 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Error "Upload failed. Install PuTTY: choco install putty"
    exit 1
}
Write-Host "    Upload done"

# Remote deploy
Write-Host "[3/3] Remote deploy..." -ForegroundColor Yellow
$commands = @"
set -e
echo "--- Extracting ---"
rm -rf $RemoteDir
mkdir -p $RemoteDir
tar -xzf /tmp/screenremind-server-deploy.tar.gz -C $RemoteDir
mkdir -p $RemoteDir/data

echo "--- Installing dependencies ---"
cd $RemoteDir
if [ ! -d node_modules ]; then
  npm install --production
fi

echo "--- Opening firewall $Port ---"
command -v ufw &>/dev/null && ufw allow $Port/tcp 2>/dev/null || true

echo "--- Starting PM2 ---"
command -v pm2 &>/dev/null || npm install -g pm2
pm2 delete $Pm2Name 2>/dev/null || true
sleep 1
pm2 start index.js --name $Pm2Name --cwd $RemoteDir
pm2 save

sleep 2
echo "--- Health check ---"
curl -s http://localhost:$Port/health || echo "Warn: health check failed"
"@

& "C:\Program Files (x86)\PuTTY\plink.exe" -P 22 -pw $Pass -no-antispoof `
    "${User}@${Server}" "$commands" 2>&1

Remove-Item $tarPath -ErrorAction SilentlyContinue
Write-Host ""
Write-Host "=== Deploy complete ===" -ForegroundColor Green
Write-Host "    Server: http://${Server}:${Port}"
Write-Host "    Health: http://${Server}:${Port}/health"
