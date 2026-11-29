param(
    [string]$Python = (Join-Path $PSScriptRoot '.venv\Scripts\python.exe'),
    [string]$Versao,
    [string]$Destino = (Join-Path $PSScriptRoot 'dist'),
    [string]$Trabalho = (Join-Path $PSScriptRoot 'build')
)
$ErrorActionPreference = 'Stop'
$identificador = Join-Path $PSScriptRoot 'versao_entrega.py'
$identificacao = & $Python -B $identificador
if ($LASTEXITCODE -ne 0) { throw 'Falha ao identificar a origem do Cofre.' }
$dadosEntrega = $identificacao | ConvertFrom-Json
if (!$PSBoundParameters.ContainsKey('Versao')) {
    $Versao = if ($dadosEntrega.versao) { $dadosEntrega.versao } else { 'local-' + (Get-Date -Format 'yyyyMMdd-HHmmss') }
}
if ($Versao -notmatch '^[a-zA-Z0-9][a-zA-Z0-9._-]{0,79}$') { throw 'Versão inválida.' }
if (!$dadosEntrega.commit) { throw 'Não foi possível identificar a revisão de origem.' }
if ($Versao -cmatch '^v[0-9]+\.[0-9]+\.[0-9]+$' -and $Versao -cne $dadosEntrega.versao) {
    throw 'A versão de lançamento precisa coincidir com a tag do checkout limpo.'
}
$pastaMetadadosCofre = Join-Path $PSScriptRoot ('.local\builds\' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $pastaMetadadosCofre | Out-Null
$arquivoMetadadosCofre = Join-Path $pastaMetadadosCofre 'cofre-versao.json'
@{ versao = $Versao; commit = $dadosEntrega.commit; checkout_modificado = $dadosEntrega.checkout_modificado } |
    ConvertTo-Json | Set-Content -LiteralPath $arquivoMetadadosCofre -Encoding utf8
$buildAnteriorCofre = $env:NUNES_COFRE_BUILD
try {
    $env:NUNES_COFRE_BUILD = $arquivoMetadadosCofre
    & $Python -m PyInstaller --noconfirm --clean --distpath $Destino --workpath $Trabalho "$PSScriptRoot\Cofre Desktop.spec"
} finally {
    $env:NUNES_COFRE_BUILD = $buildAnteriorCofre
}
if ($LASTEXITCODE -ne 0) { throw 'O build desktop da Cofre falhou.' }
$compiladorCofre = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
& $compiladorCofre /nologo /target:exe /platform:anycpu /optimize+ "/out:$(Join-Path $Destino 'Cofre NFe\Preparar Cofre NFe.exe')" (Join-Path $PSScriptRoot 'src\PrepararCofre.cs')
if ($LASTEXITCODE -ne 0) { throw 'O build do preparador da Cofre falhou.' }
foreach ($arquivoPreparacaoCofre in @('Preparar Cofre NFe.cmd', 'LEIA-ME.txt')) {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $arquivoPreparacaoCofre) -Destination (Join-Path $Destino 'Cofre NFe')
}
$identificacao | & $Python -B $identificador --conferir --destino (Join-Path $Destino 'Cofre NFe\versao-entrega.json')
if ($LASTEXITCODE -ne 0) { throw 'Falha ao gravar a identificação da entrega.' }
Write-Output "Build $Versao em $Destino\Cofre NFe. Pacote assinado é uma etapa separada."
