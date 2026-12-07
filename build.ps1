param(
    [string]$Target = "23120308"
)

$ErrorActionPreference = "Stop"

Write-Host "=== BIEN DICH BAO CAO (LUOT 1) ==="
xelatex -interaction=nonstopmode -enable-installer "$Target.tex" | Out-Null
if ($LASTEXITCODE -ne 0) { throw "XeLaTeX pass 1 failed. Check $Target.log" }

Write-Host "=== BIEN DICH BAO CAO (LUOT 2) ==="
xelatex -interaction=nonstopmode -enable-installer "$Target.tex" | Out-Null
if ($LASTEXITCODE -ne 0) { throw "XeLaTeX pass 2 failed. Check $Target.log" }

Write-Host "=== KIEM TRA CANH BAO OVERFULL ==="
$overfull = Select-String -Path "$Target.log" -Pattern "Overfull"
if ($overfull) {
    $overfull | ForEach-Object { Write-Host $_.Line }
} else {
    Write-Host "Khong co Overfull hbox."
}

Write-Host "=== DON DEP FILE TAM ==="
Remove-Item -Force "$Target.aux", "$Target.log", "$Target.out", "$Target.toc", "$Target.fls", "$Target.fdb_latexmk", "$Target.synctex.gz", "$Target.xdv" -ErrorAction SilentlyContinue

Get-Item "$Target.pdf" | Select-Object Name, Length
